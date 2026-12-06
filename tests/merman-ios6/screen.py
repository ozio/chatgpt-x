#!/usr/bin/env python3
"""Build and benchmark the standalone native DrawList viewer on iOS 6."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shlex
import shutil
import statistics
import subprocess
import sys
import time
import uuid
import zipfile

from run import FIXTURES, HERE, MERMAN, MISSING_ON_IOS6, ROOT, build_ios_archive, logged


NAME = "CGXDrawList"
BUNDLE = "io.ozio.chatgptx.drawlist"
CASES = ("decision", "unicode", "large")
SCREEN = HERE / "screen"


def build(output, offline):
    archive = build_ios_archive(output, offline)
    theos = Path(os.environ.get("THEOS", Path.home() / "theos"))
    legacy = Path(os.environ.get("THEOS_LEGACY_PREFIX", theos / "toolchain" / "legacy")) / "bin"
    sdk = theos / "sdks" / "iPhoneOS6.1.sdk"
    kit = ROOT / "ios/ui"
    compiler = ["xcrun", "clang", "-target", "armv7-apple-ios6.0", "-isysroot", str(sdk),
                "-Os", "-Wall", "-Werror", "-fno-objc-arc", "-fblocks", "-I", str(kit),
                "-fno-builtin-sin", "-fno-builtin-cos", "-fno-builtin-sinf", "-fno-builtin-cosf",
                "-fno-builtin-pow", f"-ffile-prefix-map={ROOT}=/build"]
    sources = [MERMAN / "compat.c", kit / "CGXFlowchart.m", SCREEN / "main.m"]
    sources += [kit / f"{name}.m" for name in ("CGXTheme", "CGXGlyph", "CGXHUD", "CGXButton", "CGXImageViewerController")]
    objects = []
    for source in sources:
        obj = output / f"{source.stem}.o"
        logged(compiler + ["-c", str(source), "-o", str(obj)], output / f"{source.stem}.log")
        objects.append(obj)

    app = output / "Payload" / f"{NAME}.app"
    app.mkdir(parents=True)
    binary = app / NAME
    command = compiler + [
        f"--ld-path={legacy / 'arm-apple-darwin11-ld'}", "-mlinker-version=450",
        "-Wl,-no_data_const", "-Wl,-no_fixup_chains", "-Wl,-sdk_version,6.1", "-Wl,-dead_strip",
        *map(str, objects), str(archive),
    ]
    for framework in ("UIKit", "Foundation", "CoreGraphics", "CoreText", "Security", "QuartzCore"):
        command.extend(("-framework", framework))
    logged(command + ["-o", str(binary)], output / "link.log")
    header = subprocess.check_output(["otool", "-l", str(binary)], text=True)
    minimum = " ".join(header.partition("LC_VERSION_MIN_IPHONEOS")[2].split()[:7])
    imports = subprocess.check_output(["nm", "-u", str(binary)], text=True)
    if "version 6.0 sdk 6.1" not in minimum or MISSING_ON_IOS6.intersection(imports.split()):
        raise RuntimeError("Unexpected iOS minimum or imports in the viewer")

    app_bits = ROOT / "ios/app/Resources"
    for icon in ("Icon.png", "Icon@2x.png"):
        shutil.copyfile(app_bits / icon, app / icon)
    shutil.copyfile(ROOT / "ios/chat/Resources/Default-568h@2x.png", app / "Default-568h@2x.png")
    localization = ROOT / "ios/localization/Resources"
    strings = {
        "Open diagrams": "Открыть диаграммы",
        "Branching flowchart": "Диаграмма с ветвлением",
        "Japanese labels": "Японские подписи",
        "80-node flowchart": "Диаграмма на 80 узлов",
    }
    for language in ("en", "ru"):
        folder = app / f"{language}.lproj"
        folder.mkdir()
        table = plistlib.loads((localization / f"{language}.lproj/Kit.strings").read_bytes())
        table.update({key: value if language == "ru" else key for key, value in strings.items()})
        (folder / "Kit.strings").write_bytes(plistlib.dumps(table))
    for case in CASES[:2]:
        (app / f"{case}.mmd").write_text(FIXTURES[case][0], encoding="utf-8")
    # Eight lanes keep 80 nodes navigable on the phone's portrait screen.
    lanes = [" --> ".join(f"N{lane}_{step}[{chr(65 + lane)}{step + 1}]" for step in range(10))
             for lane in range(8)]
    (app / "large.mmd").write_text("flowchart TD\n  " + "\n  ".join(lanes) + "\n", encoding="utf-8")
    info = {
        "CFBundleDevelopmentRegion": "en", "CFBundleExecutable": NAME, "CFBundleIdentifier": BUNDLE,
        "CFBundleName": NAME, "CFBundleDisplayName": "DrawList", "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": "1.0", "CFBundleVersion": "1", "MinimumOSVersion": "6.0",
        "CFBundleSupportedPlatforms": ["iPhoneOS"], "CFBundleIconFiles": ["Icon.png", "Icon@2x.png"],
        "CFBundleURLTypes": [{"CFBundleURLName": BUNDLE, "CFBundleURLSchemes": ["chatgptx-drawlist"]}],
        "LSRequiresIPhoneOS": True, "UIDeviceFamily": [1], "UIRequiredDeviceCapabilities": ["armv7"],
        "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"],
    }
    (app / "Info.plist").write_bytes(plistlib.dumps(info))
    ent = output / "entitlements.plist"
    ent.write_bytes(plistlib.dumps({"application-identifier": BUNDLE}))
    logged([legacy / "arm-apple-darwin11-strip", "-x", binary], output / "strip.log")
    logged(["ldid", "-S" + str(ent), "-Hsha1", binary], output / "sign.log",
           dict(os.environ, CODESIGN_ALLOCATE=str(legacy / "arm-apple-darwin11-codesign_allocate")))
    sys.path.insert(0, str(ROOT / "scripts"))
    from archive_utils import deterministic_zip

    files = [(path.relative_to(output).as_posix(), path.read_bytes(), 0o755 if path == binary else 0o644)
             for path in app.rglob("*") if path.is_file()]
    ipa = output / f"{NAME}.ipa"
    ipa.write_bytes(deterministic_zip(files, 1700000000))
    (output / "size-link-flags").write_text(
        shlex.join([str(objects[0]), str(objects[1]), str(archive),
                    "-Wl,-dead_strip", "-Wl,-u,_CGXFlowchartImage"]) + "\n")
    print(ipa, flush=True)


def receipt(target, cache, tag):
    path = f"{cache}/{tag}.json"
    for _ in range(16):
        status = target.remote(["sh", "-c", "if test -f \"$1\"; then cat \"$1\"; fi", "read", path])
        if status.strip():
            return json.loads(status)
        time.sleep(.25)
    raise RuntimeError(f"No frame receipt for {tag}")


def open_command(target, cache, command, tag):
    url = f"chatgptx-drawlist://bench/{command}?tag={tag}"
    target.remote(["su", "mobile", "-c", shlex.join(["/usr/bin/uiopen", url])])
    sample = receipt(target, cache, tag)
    target.remote(["rm", "-f", f"{cache}/{tag}.json"])
    return sample


def test_phone(ipa, output, args):
    sys.path.insert(0, str(ROOT / "scripts"))
    import phone

    args.profile = phone.resolve_profile(args)
    target = phone.Phone(args, output / "usb")
    samples = []
    tag_prefix = "drawlist-" + uuid.uuid4().hex[:6]
    with target.connection():
        if not args.skip_install:
            target.install_ipa(ipa)
        app = target.apps()[BUNDLE]
        app_dir = app["Path"]
        if not app_dir.endswith(f"/{NAME}.app"):
            raise RuntimeError("The benchmark bundle did not register")
        with zipfile.ZipFile(ipa) as package:
            executable = package.read(f"Payload/{NAME}.app/{NAME}")
        installed = target.helper("hash", f"{app_dir}/{NAME}")
        if installed["sha256"] != hashlib.sha256(executable).hexdigest():
            raise RuntimeError("The installed executable differs from the benchmark IPA")
        cache = app_dir.rsplit("/", 1)[0] + "/Library/Caches"
        for case in args.cases:
            for mode in ("cold", "warm"):
                for run in range(1, args.runs + 1):
                    if mode == "cold":
                        reset = f"{tag_prefix}-{case}-quit-{run}"
                        if not open_command(target, cache, "quit", reset).get("quitting"):
                            raise RuntimeError("The benchmark did not acknowledge its quit command")
                        time.sleep(.35)
                    tag = f"{tag_prefix}-{case}-{mode}-{run}"
                    sample = open_command(target, cache, case, tag)
                    expected_ordinal = 1 if mode == "cold" else run + 1
                    frame = sample.get("frame", {})
                    if (sample.get("case") != case or sample.get("ordinal") != expected_ordinal
                            or frame.get("rssBytes", 0) <= 0 or frame.get("peakRssBytes", 0) < frame["rssBytes"]
                            or not 0 < sample["bitmapReadyMs"] <= sample["imageAssignedMs"] < sample["firstFrameMs"]):
                        raise RuntimeError(f"Invalid {case} {mode} sample: {sample}")
                    sample.update({"mode": mode, "run": run})
                    samples.append(sample)
                    (output / "samples.json").write_text(json.dumps(samples, indent=2) + "\n")
                    if args.runs > 1:
                        time.sleep(.5)
                print(case, mode, f"{args.runs} samples", flush=True)
            if target.helper("state")["frontmostBundle"] != BUNDLE:
                raise RuntimeError("The benchmark is not the foreground application")
            shutil.copyfile(target.capture(f"{case}.png"), output / f"{case}.png")
        result = {"device": {"model": target.identity["ProductType"], "system": target.identity["ProductVersion"]},
                  "results": {}}
        for case in args.cases:
            result["results"][case] = {}
            for mode in ("cold", "warm"):
                rows = [s for s in samples if s["case"] == case and s["mode"] == mode]
                summary = {}
                for key in ("firstFrameMs", "mainToFrameMs", "bitmapReadyMs", "engineMs", "decodeMs", "paintMs"):
                    values = [row[key] for row in rows]
                    summary[key] = {"median": statistics.median(values), "min": min(values), "max": max(values)}
                summary["peakRssBytes"] = max(row["frame"]["peakRssBytes"] for row in rows)
                summary["rssBeforeMedianBytes"] = statistics.median(row["before"]["rssBytes"] for row in rows)
                summary["rssFrameMedianBytes"] = statistics.median(row["frame"]["rssBytes"] for row in rows)
                result["results"][case][mode] = summary
        (output / "results.json").write_text(json.dumps(result, indent=2) + "\n")


def compare_size(control, candidate):
    executable = "Payload/ChatGPTX.app/ChatGPTX"
    with zipfile.ZipFile(control) as a, zipfile.ZipFile(candidate) as b:
        def entries(package):
            return {info.filename: (info.file_size, info.CRC) for info in package.infolist()
                    if info.filename != executable}

        if entries(a) != entries(b):
            raise RuntimeError("The two app builds differ outside the executable")
        before = a.getinfo(executable)
        after = b.getinfo(executable)
        sizes = {
            "installedExecutableBytes": [before.file_size, after.file_size],
            "ipaBytes": [control.stat().st_size, candidate.stat().st_size],
        }
        print(json.dumps({key: {"control": base, "withMerman": new, "delta": new - base}
                          for key, (base, new) in sizes.items()}, indent=2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    build_parser = commands.add_parser("build")
    build_parser.add_argument("output", type=Path)
    build_parser.add_argument("--offline", action="store_true")
    phone_parser = commands.add_parser("phone")
    phone_parser.add_argument("ipa", type=Path)
    phone_parser.add_argument("output", type=Path)
    phone_parser.add_argument("--device")
    phone_parser.add_argument("--runs", type=int, choices=range(1, 11), default=5)
    phone_parser.add_argument("--cases", nargs="+", choices=CASES, default=CASES)
    phone_parser.add_argument("--skip-install", action="store_true")
    size_parser = commands.add_parser("size")
    size_parser.add_argument("control", type=Path)
    size_parser.add_argument("candidate", type=Path)
    args = parser.parse_args()
    if args.command == "size":
        compare_size(args.control, args.candidate)
        return
    args.profile = args.udid = None
    args.output = args.output.resolve()
    args.output.mkdir(parents=True, mode=0o700, exist_ok=False)
    if args.command == "build":
        build(args.output, args.offline)
    else:
        test_phone(args.ipa.resolve(), args.output, args)


if __name__ == "__main__":
    main()
