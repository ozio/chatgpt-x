#!/usr/bin/env python3
"""md4c 0.5.2, the Markdown parser behind CGXMarkdownDocument: a host and an SDK 6.1 armv7 archive.

Downloads the pinned release, checks src/ against the pinned tree hash and compiles
md4c.c (the parser) and entity.c (HTML entity names) for both targets. The kit
includes md4c.h from the extracted src/ directory; build.json records the paths.
"""
from pathlib import Path
import hashlib, json, os, subprocess, sys

R = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(R / 'scripts'))
import deps

P = deps.pin('md4c')
O = deps.MD4C_DIR
S = deps.MD4C_SOURCE
sha = deps.sha

if not S.is_dir():
    deps.extract_tar(deps.fetch(P['url'], P['sha256'], 'md4c-' + P['version'] + '.tar.gz'), O, P['top'])
tree = {str(p.relative_to(S)): sha(p) for p in sorted((S / 'src').rglob('*')) if p.is_file()}
digest = hashlib.sha256(json.dumps(tree, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
assert len(tree) == P['treeFiles'] and digest == P['treeSHA256'], 'md4c source tree differs from the pin'

CLANG = Path(subprocess.check_output(['xcrun', '--find', 'clang'], text=True).strip())
HOSTSDK = subprocess.check_output(['xcrun', '--sdk', 'macosx', '--show-sdk-path'], text=True).strip()
SDK = deps.theos() / 'sdks/iPhoneOS6.1.sdk'
assert SDK.is_dir(), f'{SDK} is missing; run `make toolchain`'

prefix = ['-ffile-prefix-map=' + str(R) + '=/build']
common = ['-std=c99', '-Os', '-Wall', '-Wno-unused-function', *prefix]
hostflags = ['-isysroot', HOSTSDK, '-fno-modules', *common]
armflags = ['-arch', 'armv7', '-isysroot', str(SDK), '-miphoneos-version-min=6.0', '-fno-modules',
            '-Wno-unused-command-line-argument', '-resource-dir', str(CLANG.parent.parent / 'lib/swift/clang'), *common]
env = dict(os.environ, ZERO_AR_DATE='1')


def run(args):
    p = subprocess.run(list(map(str, args)), capture_output=True, text=True, env=env)
    if p.returncode:
        raise SystemExit('Command failed: ' + ' '.join(map(str, args)) + '\n' + p.stderr[-8000:])
    return p.stdout


receipt = {'schema': 1, 'version': P['version'], 'sourceTreeSHA256': digest, 'include': str(S / 'src'),
           'clang': str(CLANG), 'clangVersion': run([CLANG, '--version']).splitlines()[0]}
for label, flags in [('host', hostflags), ('armv7', armflags)]:
    objects = O / (label + '-objects')
    objects.mkdir(exist_ok=True)
    built = []
    for name in ('md4c', 'entity'):
        obj = objects / (name + '.o')
        run([CLANG, *flags, '-c', S / 'src' / (name + '.c'), '-o', obj])
        built.append(obj)
    archive = O / ('libmd4c-' + label + '.a')
    temporary = archive.with_name(archive.name + '.tmp')
    temporary.unlink(missing_ok=True)
    run(['xcrun', 'ar', 'rcs', temporary, *built])
    os.replace(temporary, archive)
    receipt[label + 'Archive'] = {'path': str(archive), 'sha256': sha(archive)}
    print(label, archive.name, receipt[label + 'Archive']['sha256'], flush=True)

(O / 'build.json').write_text(json.dumps(receipt, indent=2) + '\n')
print('MD4C_BUILT')
