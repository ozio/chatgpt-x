#!/usr/bin/env python3
"""Build the standalone Merman probe and compare its DrawList on Mac and iOS 6."""

import argparse
import json
import math
import os
from pathlib import Path
import re
import runpy
import struct
import subprocess
import sys


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MERMAN = ROOT / "third-party/merman"
_recipe = runpy.run_path(str(MERMAN / "build.py"))
NIGHTLY = _recipe["NIGHTLY"]
build_ios_archive = _recipe["build_archive"]
MISSING_ON_IOS6 = {
    "_CCRandomGenerateBytes", "___sincos_stret", "__tlv_atexit",
    "__tlv_bootstrap", "_clock_gettime",
    "___sincosf_stret", "___exp10", "_fstatat",
}
FIXTURES = {
    "decision": (
        "flowchart LR\n  A[Draft] -->|review| B{Approved}\n  B --> C((Done))\n  B --> A\n",
        ("Draft", "review", "Approved", "Done"), 0,
    ),
    "unicode": (
        'graph TD\n  A["東京"] -->|確認| B(["完了"])\n',
        ("東京", "確認", "完了"), 0,
    ),
    "large": (
        "flowchart LR\n" + "\n".join(f"  N{i}[Node {i}] --> N{i + 1}[Node {i + 1}]" for i in range(79))
        + "\n" + "\n".join(f"  N{i} --> N{i + 4}" for i in range(0, 76, 4)) + "\n",
        ("Node 0", "Node 40", "Node 79"), 0,
    ),
    "malformed": ("flowchart LR\n  A[unfinished\n", (), 2),
    "subgraph": ("flowchart TD\n  subgraph Group\n    A --> B\n  end\n", ("Group", "A", "B"), 0),
    "oversize": ("x" * (64 * 1024 + 1), (), 1),
}


def logged(command, log, env=None):
    with log.open("w") as output:
        result = subprocess.run(command, cwd=HERE, env=env, stdout=output, stderr=subprocess.STDOUT)
    if result.returncode:
        raise RuntimeError(f"{command[0]} failed, see {log}")


def build(output, offline):
    archive = build_ios_archive(output, offline)
    cargo_output = output / "cargo"
    env = dict(os.environ, CARGO_TARGET_DIR=str(cargo_output))
    cargo = ["cargo", NIGHTLY, "build", "--locked", "--release", "--manifest-path", str(MERMAN / "Cargo.toml")]
    if offline:
        cargo.append("--offline")
    logged(cargo, output / "build-host.log", env)

    clang = ["xcrun", "clang", "-O2", "-Wall", "-Wextra", "-Werror"]
    host = output / "merman-host"
    logged(clang + ["main.c", str(cargo_output / "release" / archive.name), "-o", str(host)], output / "link-host.log")

    theos = Path(os.environ.get("THEOS", Path.home() / "theos"))
    legacy = Path(os.environ.get("THEOS_LEGACY_PREFIX", theos / "toolchain" / "legacy"))
    ios = output / "merman-ios6"
    logged(clang + [
        "-target", "armv7-apple-ios6.0", "-isysroot", str(theos / "sdks" / "iPhoneOS6.1.sdk"),
        f"--ld-path={legacy / 'bin' / 'arm-apple-darwin11-ld'}", "-mlinker-version=450",
        "-Wl,-no_data_const", "-Wl,-no_fixup_chains", "-Wl,-sdk_version,6.1", "-Wl,-dead_strip",
        "-DCGX_MERMAN_IOS6", "-fno-builtin-sin", "-fno-builtin-cos", "-fno-builtin-sinf",
        "-fno-builtin-cosf", "-fno-builtin-pow", "main.c", str(MERMAN / "compat.c"),
        str(archive), "-framework", "Security", "-o", str(ios),
    ], output / "link-ios.log")
    architecture = subprocess.check_output(["file", str(ios)], text=True)
    header = subprocess.check_output(["otool", "-l", str(ios)], text=True)
    imports = subprocess.check_output(["nm", "-u", str(ios)], text=True)
    if "Mach-O executable arm_v7" not in architecture or not re.search(
        r"LC_VERSION_MIN_IPHONEOS\s+cmdsize \d+\s+version 6\.0\s+sdk 6\.1\b", header
    ):
        raise RuntimeError("Unexpected ARMv7 or iOS 6 executable header")
    if MISSING_ON_IOS6.intersection(imports.split()):
        raise RuntimeError("Executable still imports a known missing iOS 6 symbol")
    (output / "imports.txt").write_text(imports)
    return host, ios


def check(name, stdout, code, output, platform):
    _, labels, expected = FIXTURES[name]
    if code != expected:
        raise RuntimeError(f"{platform} {name}: exit {code}, expected {expected}")
    if expected != 0:
        if stdout.strip():
            raise RuntimeError(f"{platform} {name}: rejected input emitted data")
        return None
    doc = json.loads(stdout)
    if doc.get("schemaVersion") != 1 or doc.get("family") != "flowchart" or not doc.get("groups") or "edgeLayers" not in doc:
        raise RuntimeError(f"{platform} {name}: invalid DrawList")
    content = json.dumps(doc, ensure_ascii=False, indent=2, allow_nan=False)
    if any(label not in content for label in labels):
        raise RuntimeError(f"{platform} {name}: missing expected label")
    (output / f"{platform}-{name}.json").write_text(content + "\n", encoding="utf-8")
    return doc


def equal_geometry(left, right):
    if type(left) is not type(right):
        return False
    if isinstance(left, float):
        return math.isclose(left, right, rel_tol=1e-8, abs_tol=1e-8)
    if isinstance(left, list):
        return len(left) == len(right) and all(equal_geometry(a, b) for a, b in zip(left, right))
    if isinstance(left, dict):
        return left.keys() == right.keys() and all(equal_geometry(value, right[key]) for key, value in left.items())
    return left == right


def test_families(binary, font, output):
    cases = json.loads((HERE / "families.json").read_text())
    for name, source in cases.items():
        result = subprocess.run([binary, "--png", font], input=source.encode(), capture_output=True, timeout=8)
        png = result.stdout
        if result.returncode or not png.startswith(b"\x89PNG\r\n\x1a\n") or len(png) < 64:
            raise RuntimeError(f"{name}: native raster preview failed")
        width, height = struct.unpack(">II", png[16:24])
        if not 0 < width <= 1536 or not 0 < height <= 1536:
            raise RuntimeError(f"{name}: raster preview exceeds the bitmap limits")
        (output / f"{name}.png").write_bytes(png)
    print(f"Mac: {len(cases)} diagram families produced bounded PNG previews", flush=True)


def test_phone(binary, expected, output, args):
    sys.path.insert(0, str(ROOT / "scripts"))
    import phone

    args.profile = phone.resolve_profile(args)
    target = phone.Phone(args, output / "usb")
    logged(["ldid", "-S", "-Hsha1", str(binary)], output / "sign.log")
    with target.connection():
        stage = target.stage
        remote_binary = f"{stage}/merman"
        target.copy(binary, f"{target.profile['host']}:{remote_binary}")
        target.remote(["chmod", "700", remote_binary])
        for name, (source, _, _) in FIXTURES.items():
            fixture = output / f"{name}.mmd"
            fixture.write_text(source, encoding="utf-8")
            remote_fixture = f"{stage}/{name}.mmd"
            target.copy(fixture, f"{target.profile['host']}:{remote_fixture}")
            # Preserve the child exit status without treating expected negative fixtures as SSH errors.
            command = '"$1" < "$2"; rc=$?; printf "\\nCGX_MERMAN_RC=%s\\n" "$rc"'
            reply = target.remote(["sh", "-c", command, "probe", remote_binary, remote_fixture], timeout=25)
            stdout, separator, code = reply.rpartition("\nCGX_MERMAN_RC=")
            if not separator:
                raise RuntimeError(f"Device {name}: executable did not report a status")
            actual = check(name, stdout, int(code), output, "ios6")
            if not equal_geometry(expected[name], actual):
                raise RuntimeError(f"Device {name}: DrawList differs from the host reference, see {output}")
    print(f"iOS {target.identity['ProductVersion']} ({target.identity['ProductType']}): {len(expected)} fixtures matched Mac")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="new private build and results directory")
    parser.add_argument("--offline", action="store_true", help="use existing Cargo registry cache")
    parser.add_argument("--phone", action="store_true", help="run the signed probe through USB SSH")
    parser.add_argument("--device", help="optional phone.py profile name for --phone")
    parser.add_argument("--families", type=Path, metavar="FONT", help="exercise every raster fixture with a local TTF/TTC")
    args = parser.parse_args()
    args.profile = args.udid = None
    if args.device and not args.phone:
        parser.error("--device requires --phone")
    output = args.output.resolve()
    output.mkdir(parents=True, mode=0o700, exist_ok=False)
    host, ios = build(output, args.offline)
    expected = {}
    for name, (source, _, _) in FIXTURES.items():
        result = subprocess.run([host], input=source.encode(), capture_output=True, timeout=15)
        expected[name] = check(name, result.stdout.decode("utf-8"), result.returncode, output, "host")
    print(f"Mac: {len(expected)} fixtures passed. Linked ARMv7 executable: {ios.stat().st_size:,} bytes.", flush=True)
    if args.families:
        test_families(host, args.families, output)
    if args.phone:
        test_phone(ios, expected, output, args)


if __name__ == "__main__":
    main()
