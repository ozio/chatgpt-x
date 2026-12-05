#!/usr/bin/env python3
"""Run the DIL script interpreter over synthetic scripts on the Mac."""
import argparse
import json
import os
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]
FIXTURE = Path(__file__).resolve().parent
SOURCES = [
    'ios/ui/dil/CGXDILSyntax.m',
    'ios/ui/dil/CGXDILValues.m',
    'ios/ui/dil/CGXDILRuntime.m',
    'ios/ui/dil/CGXDILScript.m',
]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    toolchain = json.loads((ROOT / '.artifacts/deps/mbedtls/build.json').read_text())
    compile_flags = ('-fno-objc-arc', '-fblocks', '-Wall', '-Wextra', '-Werror', '-Wno-deprecated-declarations')
    variants = {
        'host': (),
        'sanitized': ('-fsanitize=address,undefined', '-fno-omit-frame-pointer', '-g', '-O1'),
    }
    for name, flags in variants.items():
        binary = output / name
        subprocess.run([toolchain['clang'], *toolchain['hostFlags'], *compile_flags, *flags, *SOURCES,
                        str(FIXTURE / 'replay.m'), '-framework', 'Foundation', '-o', binary], cwd=ROOT, check=True)
        replay = subprocess.run(['/usr/bin/sandbox-exec', '-p', '(version 1)(allow default)(deny network*)',
                                 binary, str(FIXTURE)],
                                cwd=ROOT, check=True, text=True, stdout=subprocess.PIPE,
                                env=dict(os.environ, ASAN_OPTIONS='detect_leaks=0:abort_on_error=1',
                                         UBSAN_OPTIONS='halt_on_error=1'))
        summary = replay.stdout.strip().splitlines()[-1]
        assert summary.startswith('DIL_SCRIPT_REPLAY_OK'), summary
        print(name, summary, flush=True)


if __name__ == '__main__':
    main()
