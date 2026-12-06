#!/usr/bin/env python3
"""Inventory an official iOS IPA and compare candidate renderer changes."""

import argparse
import hashlib
import json
import plistlib
import re
import struct
import subprocess
import sys
from collections import Counter
from pathlib import Path, PurePosixPath
from zipfile import BadZipFile, ZipFile


SCHEMA = 1
RENDERING_PATH = re.compile(
    r"markdown|katex|latex|mathml|mermaid|chatmessage|messagerow|conversation|"
    r"visualiz|chart|widget|skybridge|genui|codexremote|ecosystem|highlight|"
    r"imagegen|lightbox|panoram|assetpreview|tether", re.IGNORECASE
)
WEB_AND_FONT_SUFFIXES = {".html", ".js", ".css", ".otf", ".ttf", ".woff", ".woff2"}
VALDI_HEADER = b"\x33\xc6\x00\x01"
VALDI_SIZE_MASK = 0x7FFFFFFF
VALDI_EXPANDED_LIMIT = 64 * 1024 * 1024


def digest(stream):
    result = hashlib.sha256()
    for block in iter(lambda: stream.read(1024 * 1024), b""):
        result.update(block)
    return result.hexdigest()


def classify(name, executable):
    path = PurePosixPath(name)
    if name == "Info.plist":
        return "app-metadata"
    framework_binary = path.parent.suffix == ".framework" and path.name == path.parent.stem
    if name == executable or path.suffix == ".dylib" or framework_binary:
        return "native"
    if path.suffix.lower() == ".valdimodule":
        return "valdi-module"
    if RENDERING_PATH.search(name):
        return "renderer-path"
    if path.suffix.lower() in WEB_AND_FONT_SUFFIXES:
        return "web-or-font"
    return "other"


def valdi_members(frame):
    expanded = subprocess.run(["zstd", "-q", "-dc", "-M64MB"], input=frame, capture_output=True, check=True).stdout
    if len(expanded) > VALDI_EXPANDED_LIMIT:
        raise ValueError("Valdi module exceeds the expanded size limit")
    if len(expanded) < 8 or expanded[:4] != VALDI_HEADER:
        raise ValueError("Unsupported Valdi module header")
    if struct.unpack_from("<I", expanded, 4)[0] != len(expanded) - 8:
        raise ValueError("Unexpected Valdi module length")
    records = {}
    offset = 8
    while offset < len(expanded):
        name_word = struct.unpack_from("<I", expanded, offset)[0]
        name_end = offset + 4 + (name_word & VALDI_SIZE_MASK)
        size_offset = (name_end + 3) & ~3
        name = expanded[offset + 4:name_end].decode("utf-8")
        if not name or "\0" in name or name in records or size_offset + 4 > len(expanded):
            raise ValueError("Invalid Valdi member path or header")
        size_word = struct.unpack_from("<I", expanded, size_offset)[0]
        start = size_offset + 4
        size = size_word & VALDI_SIZE_MASK
        end = start + size
        offset = (end + 3) & ~3
        if offset > len(expanded):
            raise ValueError("Invalid Valdi member length")
        records[name] = {
            "category": "valdi-entry",
            "bytes": size,
            "sha256": hashlib.sha256(memoryview(expanded)[start:end]).hexdigest(),
            "offset": start,
            "flags": [name_word >> 31, size_word >> 31],
        }
    return records


def snapshot(ipa, include_valdi):
    with ipa.open("rb") as source:
        ipa_hash = digest(source)
        source.seek(0)
        with ZipFile(source) as package:
            entries = [member for member in package.infolist() if not member.is_dir()]
            main_plists = [member for member in entries if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", member.filename)]
            if len(main_plists) != 1:
                raise ValueError("Expected one main .app Info.plist in Payload")
            plist_member = main_plists[0]
            info = plistlib.loads(package.read(plist_member))
            root = plist_member.filename.removesuffix("Info.plist")
            executable = info["CFBundleExecutable"]
            members = {}
            for member in entries:
                if not member.filename.startswith(root):
                    continue
                name = member.filename[len(root):]
                if name in members:
                    raise ValueError(f"Duplicate IPA member: {name}")
                with package.open(member) as entry:
                    members[name] = {
                        "category": classify(name, executable),
                        "bytes": member.file_size,
                        "sha256": digest(entry),
                    }
                if include_valdi and members[name]["category"] == "valdi-module":
                    try:
                        entries_in_module = valdi_members(package.read(member))
                    except (ValueError, struct.error, subprocess.CalledProcessError) as error:
                        raise ValueError(f"Cannot inventory {name}: {error}") from None
                    for inner_name, inner in entries_in_module.items():
                        key = f"{name}!{inner_name}"
                        if key in members:
                            raise ValueError(f"Duplicate inventory path: {key}")
                        members[key] = inner
            if executable not in members:
                raise ValueError("Main executable is absent from the .app")
    return {
        "schema": SCHEMA,
        "includes_valdi_entries": include_valdi,
        "ipa_sha256": ipa_hash,
        "app": {
            "bundle_id": info["CFBundleIdentifier"],
            "version": info["CFBundleShortVersionString"],
            "build": info["CFBundleVersion"],
            "executable": executable,
        },
        "members": members,
    }


def load_snapshot(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    if data.get("schema") != SCHEMA or not isinstance(data.get("members"), dict):
        raise ValueError(f"Unsupported snapshot schema in {path}")
    return data


def compare(old, new, include_other):
    if old["app"]["bundle_id"] != new["app"]["bundle_id"]:
        raise ValueError("Snapshots belong to different app bundle IDs")
    if bool(old.get("includes_valdi_entries")) != bool(new.get("includes_valdi_entries")):
        raise ValueError("Snapshots use different Valdi inventory scopes")
    before, after = old["members"], new["members"]
    counts = Counter()
    changes = []
    for name in sorted(before.keys() | after.keys()):
        left, right = before.get(name), after.get(name)
        if left is None:
            event = "added"
        elif right is None:
            event = "removed"
        elif (left["sha256"], left.get("flags")) != (right["sha256"], right.get("flags")):
            event = "changed"
        else:
            continue
        category = (right or left)["category"]
        counts[event] += 1
        if include_other or category != "other":
            changes.append({"member": name, "change": event, "category": category, "before": left, "after": right})
    return {
        "schema": SCHEMA,
        "before": {"app": old["app"], "ipa_sha256": old["ipa_sha256"]},
        "after": {"app": new["app"], "ipa_sha256": new["ipa_sha256"]},
        "counts": {event: counts[event] for event in ("added", "removed", "changed")},
        "omitted_other_paths": sum(counts.values()) - len(changes),
        "changes": changes,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    record = commands.add_parser("snapshot", help="hash each member in the main .app")
    record.add_argument("ipa", type=Path)
    record.add_argument("--valdi", action="store_true", help="hash inner Valdi entries using zstd")
    diff = commands.add_parser("diff", help="compare two snapshot JSON files")
    diff.add_argument("before", type=Path)
    diff.add_argument("after", type=Path)
    diff.add_argument("--all", action="store_true", help="include uncategorized paths")
    args = parser.parse_args()
    try:
        if args.command == "snapshot":
            result = snapshot(args.ipa, args.valdi)
        else:
            result = compare(load_snapshot(args.before), load_snapshot(args.after), args.all)
    except (OSError, BadZipFile, plistlib.InvalidFileException, ValueError, KeyError, TypeError, RuntimeError) as error:
        parser.exit(2, f"{parser.prog}: {error}\n")
    json.dump(result, sys.stdout, indent=2, sort_keys=True)
    print()


if __name__ == "__main__":
    main()
