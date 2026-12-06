#!/usr/bin/env python3
"""Build the locked Merman diagram archive for the application's iOS 6 linker."""

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess


HERE = Path(__file__).resolve().parent
NIGHTLY = "+nightly-2026-08-21"
ARCHIVE = "libcgx_merman_probe.a"


def build_archive(output, offline=False):
    target = json.loads(subprocess.check_output([
        "rustc", NIGHTLY, "-Z", "unstable-options", "--print", "target-spec-json", "--target", "armv7s-apple-ios",
    ]))
    target.update({
        "llvm-target": "armv7-apple-ios", "cpu": "cortex-a8", "features": "+v7,+vfp3,+neon",
        "has-thread-local": False, "panic-strategy": "abort",
    })
    spec = output / "ios-armv7.json"
    spec.write_text(json.dumps(target, sort_keys=True, indent=2) + "\n")
    work = output / "cargo"
    env = dict(os.environ, CARGO_TARGET_DIR=str(work), IPHONEOS_DEPLOYMENT_TARGET="10.0")
    flags = [
        f"--remap-path-prefix={HERE}=/build/third-party/merman",
        f"--remap-path-prefix={Path(os.environ.get('CARGO_HOME', Path.home() / '.cargo')).resolve()}=/cargo",
    ]
    rustflags = env.pop("RUSTFLAGS", "")
    env["CARGO_ENCODED_RUSTFLAGS"] = "\x1f".join([*rustflags.split(), *flags])
    command = ["cargo", NIGHTLY, "build", "--locked", "--release",
               "-Zjson-target-spec", "-Zbuild-std=std,panic_abort", "--target", str(spec)]
    if offline:
        command.append("--offline")
    with (output / "build-ios.log").open("w") as log:
        result = subprocess.run(command, env=env, cwd=HERE, stdout=log, stderr=subprocess.STDOUT)
    if result.returncode:
        raise RuntimeError(f"ARMv7 Rust build failed, see {output / 'build-ios.log'}")
    return work / spec.stem / "release" / ARCHIVE


def copy_notices(output, offline):
    command = ["cargo", NIGHTLY, "metadata", "--locked", "--format-version", "1",
               "--filter-platform", "armv7s-apple-ios"]
    if offline:
        command.append("--offline")
    metadata = json.loads(subprocess.check_output(command, cwd=HERE))
    resolved = {node["id"] for node in metadata["resolve"]["nodes"]}
    notice_dir = output / "Notices"
    if notice_dir.exists():
        shutil.rmtree(notice_dir)
    notice_dir.mkdir()
    index = []
    texts = []
    for crate in sorted(metadata["packages"], key=lambda item: (item["name"], item["version"])):
        if crate["id"] not in resolved or crate["source"] is None:
            continue
        label = f'{crate["name"]}-{crate["version"]}'
        folder = Path(crate["manifest_path"]).parent
        files = {p for pattern in ("LICENSE*", "COPYING*", "NOTICE*") for p in folder.glob(pattern) if p.is_file()}
        if crate["license_file"]:
            files.add(folder / crate["license_file"])
        for file in sorted(files):
            texts.extend([f"\n\n{label} — {file.name}\n\n".encode(), file.read_bytes()])
        index.append(f'{label}: {crate["license"] or crate["license_file"]}')
    (notice_dir / "Cargo-packages.txt").write_text("\n".join(index) + "\n")
    (notice_dir / "Cargo-licenses.txt").write_bytes(b"".join(texts))
    rustdoc = Path(subprocess.check_output(
        ["rustc", NIGHTLY, "--print", "sysroot"], text=True).strip()) / "share/doc/rust"
    shutil.copyfile(rustdoc / "COPYRIGHT-library.html", notice_dir / "COPYRIGHT-library.html")
    shutil.copytree(rustdoc / "licenses", notice_dir / "licenses", dirs_exist_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--offline", action="store_true")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    archive = build_archive(output, args.offline)
    theos = Path(os.environ.get("THEOS", Path.home() / "theos"))
    sdk = theos / "sdks/iPhoneOS6.1.sdk"
    subprocess.run([
        "xcrun", "clang", "-target", "armv7-apple-ios6.0", "-isysroot", str(sdk), "-Os",
        "-Wall", "-Wextra", "-Werror", "-fno-builtin-sin", "-fno-builtin-cos",
        "-fno-builtin-sinf", "-fno-builtin-cosf", "-fno-builtin-pow", "-c",
        str(HERE / "compat.c"), "-o", str(output / "compat.o"),
    ], check=True)
    copy_notices(output, args.offline)
    shutil.copyfile(archive, output / ARCHIVE)


if __name__ == "__main__":
    main()
