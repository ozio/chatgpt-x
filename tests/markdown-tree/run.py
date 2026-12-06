#!/usr/bin/env python3
"""Parse synthetic Markdown with CGXMarkdownDocument (md4c) on the Mac and check the trees,
the readable text, the code tokens (CGXCodeHighlight) and which formulas iosMath parses."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
FIXTURE = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / 'scripts'))
import deps  # noqa: E402


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('--print', action='store_true', help='show the trees instead of checking them')
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    deps.require('md4c', 'iosmath')
    iosmath = json.loads(deps.IOSMATH_BUILD.read_text())
    toolchain = json.loads((ROOT / '.artifacts/deps/mbedtls/build.json').read_text())
    md4c = Path(json.loads(deps.MD4C_BUILD.read_text())['include'])
    # md4c is compiled from its source here so the sanitizers cover it as well.
    sources = ['ios/ui/CGXMarkdownDocument.m', 'ios/ui/CGXCodeHighlight.m', str(FIXTURE / 'replay.m')]
    c_sources = [str(md4c / 'md4c.c'), str(md4c / 'entity.c')]
    compile_flags = ('-fno-objc-arc', '-fblocks', '-Wall', '-Wextra', '-Werror', '-Wno-deprecated-declarations', '-Wno-unused-parameter')
    variants = {
        'host': (),
        'sanitized': ('-fsanitize=address,undefined', '-fno-omit-frame-pointer', '-g', '-O1'),
    }
    for name, flags in variants.items():
        binary = output / name
        objects = []
        for c in c_sources:
            obj = output / (name + '-' + Path(c).stem + '.o')
            subprocess.run([toolchain['clang'], *toolchain['hostFlags'], '-std=c99', '-w', *flags, '-c', c, '-o', obj], cwd=ROOT, check=True)
            objects.append(str(obj))
        subprocess.run([toolchain['clang'], *toolchain['hostFlags'], *compile_flags, *flags, '-Iios/ui', '-I' + str(md4c), '-isystem', iosmath['include'],
                        *sources, *objects, iosmath['hostArchive']['path'], '-framework', 'Foundation', '-framework', 'CoreGraphics', '-o', binary], cwd=ROOT, check=True)
        replay = subprocess.run(['/usr/bin/sandbox-exec', '-p', '(version 1)(allow default)(deny network*)',
                                 binary, str(FIXTURE), *(['--print'] if args.print else [])],
                                cwd=ROOT, text=True, stdout=subprocess.PIPE,
                                env=dict(os.environ, ASAN_OPTIONS='detect_leaks=0:abort_on_error=1',
                                         UBSAN_OPTIONS='halt_on_error=1'))
        if args.print:
            print(replay.stdout)
            return
        summary = replay.stdout.strip().splitlines()[-1] if replay.stdout.strip() else ''
        if replay.returncode or not summary.startswith('MARKDOWN_TREE_OK'):
            sys.exit(replay.stdout)
        print(name, summary, flush=True)


if __name__ == '__main__':
    main()
