#!/usr/bin/env python3
"""Bump tracked versions, build a release IPA, or publish verified assets from main."""
import argparse
import hashlib
import json
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
INFO = ROOT / "ios/app/Resources/Info.plist"
CONTROL = ROOT / "ios/app/control"
README = ROOT / "README.md"
OUT = ROOT / ".artifacts/releases"
NOTES = ROOT / "docs/releases"
REPO = "ozio/chatgpt-x"


def command(*args):
    return subprocess.check_output(args, text=True, cwd=ROOT).strip()


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def components(version):
    require(re.fullmatch(r"(0|[1-9][0-9]{0,3})(\.(0|[1-9][0-9]{0,3})){2}", version),
            "Expected a stable X.Y.Z version")
    return tuple(map(int, version.split(".")))


def metadata():
    info = plistlib.loads(INFO.read_bytes())
    version, build = info["CFBundleShortVersionString"], info["CFBundleVersion"]
    components(version)
    require(re.fullmatch("[1-9][0-9]{0,8}", build), "Invalid build number")
    require("Version: " + version in CONTROL.read_text().splitlines(), "control and Info.plist disagree")
    return version, build


def notes_path(version):
    return NOTES / f"{version}.md"


def shown(path):
    return path.relative_to(ROOT) if path.is_relative_to(ROOT) else path


def notes_template(old, version, build):
    return f"""ChatGPT X {version} (build {build}) TODO: one sentence on what this release brings.

- TODO: user-visible changes, one per line.

### Installing or upgrading

From 1.1.2 or later, open **Account → About → Check for updates**. You can also visit [revivr.sh](https://revivr.sh/chatgpt-x/) in Safari and tap **Install**. Save your drafts first and keep your existing copy installed.

Requires a jailbroken armv7 iPhone or iPad running iOS 6 or later with AppSync Unified.

[Manual installation](https://github.com/ozio/chatgpt-x/blob/v{version}/docs/updates.md#manual-installation) · [Full changelog](https://github.com/ozio/chatgpt-x/compare/v{old}...v{version})
"""


def check_notes(version, build):
    path = notes_path(version)
    require(path.is_file(), f"Write the release notes in {shown(path)} before publishing")
    text = path.read_text()
    require("TODO" not in text, f"Finish the release notes in {shown(path)}")
    require(text.startswith(f"ChatGPT X {version} (build {build})"),
            f"Release notes must start with \"ChatGPT X {version} (build {build})\"")
    return path


def bump(target=None):
    from phone import next_build
    old, number = metadata()
    major, minor, patch = components(old)
    version = target or f"{major}.{minor}.{patch + 1}"
    require(components(version) > components(old), "Version must increase")
    build = str(max(int(number) + 1, next_build()))
    require(len(build) <= 9, "Build number out of range")
    info = INFO.read_text()
    for key, before, after in (("CFBundleVersion", number, build),
                               ("CFBundleShortVersionString", old, version)):
        field = f"<key>{key}</key>\n\t<string>{before}</string>"
        require(info.count(field) == 1, f"Unexpected {key} format")
        info = info.replace(field, f"<key>{key}</key>\n\t<string>{after}</string>")
    notes = notes_path(version)
    require(not notes.exists(), f"{shown(notes)} already exists")
    readme = README.read_text()
    label = "&nbsp;·&nbsp; version " + old
    require(readme.count(label) == 1, "Check README version")
    README.write_text(readme.replace(label, "&nbsp;·&nbsp; version " + version))
    CONTROL.write_text(CONTROL.read_text().replace("Version: " + old, "Version: " + version))
    INFO.write_text(info)
    notes.parent.mkdir(parents=True, exist_ok=True)
    notes.write_text(notes_template(old, version, build))
    print(f"Prepared {version} ({build}). Fill in {shown(notes)}, then review and "
          "commit the version files and notes before publishing.")


def validate(ipa, version, build):
    with ZipFile(ipa) as z:
        info = plistlib.loads(z.read("Payload/ChatGPTX.app/Info.plist"))
        require(info["CFBundleIdentifier"] == "io.ozio.chatgptx" and
                info["CFBundleShortVersionString"] == version and info["CFBundleVersion"] == build
                and info["MinimumOSVersion"] == "6.0", "IPA does not match the release")
        require(not any(name.startswith(("Payload/ChatGPTX.app/OfflineSpeechModel/",
                                        "Payload/ChatGPTX.app/Rev5ASRModel/")) for name in z.namelist()),
                "Unexpected offline speech model in release")
        binary = z.read("Payload/ChatGPTX.app/ChatGPTX")
        require(b"CGXOfflineTranscriptionProvider" not in binary, "Unexpected offline recognizer")
        for marker in (b"ChatUIState.json", b"CGXChatAcceptanceStart", b"CGXPerfProbeStart",
                       b"codex-pair-debug.log", b"[CodexPair]"):
            require(marker not in binary, "Developer code in release")
    return hashlib.sha256(ipa.read_bytes()).hexdigest()


def check_sources(commit):
    require(not command("git", "status", "--porcelain"), "Build releases only from a clean checkout")
    require(command("git", "rev-parse", "HEAD") == commit, "HEAD changed during the build")


def verify_inputs(commit, digest, receipt):
    require(receipt.get("commit") == commit and receipt.get("ipaSHA256") == digest,
            "IPA or commit changed since packaging")
    files = receipt.get("sources")
    require(isinstance(files, dict) and "ios/app/Resources/Info.plist" in files, "Missing build inputs")
    tracked = set(command("git", "ls-files", "-z").split("\0"))
    for path, expected in files.items():
        require(path in tracked and hashlib.sha256((ROOT / path).read_bytes()).hexdigest() == expected,
                f"Build input differs from checkout: {path}")


def build_ipa():
    commit = command("git", "rev-parse", "HEAD")
    check_sources(commit)
    version, build = metadata()
    OUT.mkdir(parents=True, exist_ok=True)
    dest = OUT / commit
    dest.mkdir(exist_ok=True)
    ipa = dest / f"ChatGPTX-{version}.ipa"
    with tempfile.TemporaryDirectory(dir=OUT) as tmp:
        package = Path(tmp) / "build"
        subprocess.run([sys.executable, "scripts/build-chat.py", "--release", "--output", package,
                        "--build-number", build], cwd=ROOT, check=True)
        source = package / "ChatGPTX.ipa"
        digest = validate(source, version, build)
        meta = json.loads((package / "build.json").read_bytes())
        require(digest == meta["ipaSHA256"], "Build hash mismatch")
        check_sources(commit)
        # Generated dependencies have their own pins. Only tracked sources can
        # be verified by the separate Linux publishing job.
        receipt = {"commit": commit, "ipaSHA256": digest,
                   "sources": {k: v for k, v in meta["sourceFiles"].items() if not k.startswith(".artifacts/")}}
        verify_inputs(commit, digest, receipt)
        source.replace(ipa)
        ipa.with_suffix(".inputs.json").write_text(json.dumps(receipt, sort_keys=True) + "\n")
    ipa.with_suffix(".ipa.sha256").write_text(f"{digest}  {ipa.name}\n")
    print(ipa)


def publish():
    version, build = metadata()
    commit = command("git", "rev-parse", "HEAD")
    tag = "v" + version
    ipa = OUT / commit / f"ChatGPTX-{version}.ipa"
    checksum = ipa.with_suffix(".ipa.sha256")
    digest = validate(ipa, version, build)
    require(checksum.read_text() == f"{digest}  {ipa.name}\n", "Checksum mismatch")
    check_sources(commit)
    notes = check_notes(version, build)
    inputs = ipa.with_suffix(".inputs.json")
    require(inputs.is_file(), "Missing packaging receipt. Rebuild the release.")
    verify_inputs(commit, digest, json.loads(inputs.read_bytes()))
    require(command("gh", "api", f"repos/{REPO}/commits/main", "--jq", ".sha") == commit,
            "Only the current main commit may ship")
    latest = command("gh", "release", "view", "--repo", REPO, "--json", "tagName", "--jq", ".tagName")
    require(latest.startswith("v") and components(version) > components(latest[1:]),
            "Already released or older. Run make bump before the next release.")
    # Check the build as well as the tag. The release service refuses both kinds of rollback.
    from urllib.request import Request, urlopen
    with urlopen(Request("https://revivr.sh/chatgpt-x/latest.json",
                         headers={"User-Agent": "ChatGPTX-Release/1.0"}), timeout=15) as response:
        feed = json.loads(response.read(4096))
    require(latest == "v" + feed["version"] and int(build) > int(feed["build"]),
            "Site is still syncing or the build number did not increase")
    refs = command("gh", "api", f"repos/{REPO}/git/matching-refs/tags/{tag}", "--jq", ".[].ref")
    require(f"refs/tags/{tag}" not in refs.splitlines(), "Release tag already exists")
    command("gh", "release", "create", tag, str(ipa), str(checksum), "--repo", REPO, "--draft",
            "--target", commit, "--title", f"ChatGPT X {version}", "--notes-file", str(notes))
    assets = json.loads(command("gh", "release", "view", tag, "--repo", REPO, "--json", "assets"))["assets"]
    require(any(a["name"] == ipa.name and a["digest"] == "sha256:" + digest and
                a["size"] == ipa.stat().st_size for a in assets), "Upload mismatch. Inspect the draft.")
    print(command("gh", "release", "edit", tag, "--repo", REPO, "--draft=false", "--latest"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("bump", "build", "publish"))
    parser.add_argument("--version")
    args = parser.parse_args()
    if args.action == "bump":
        bump(args.version)
    elif args.action == "build":
        build_ipa()
    else:
        publish()
