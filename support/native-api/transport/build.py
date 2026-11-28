#!/usr/bin/env python3
"""Mbed TLS 3.6.7 for the native HTTPS transport: a host and an SDK 6.1 armv7 archive.

Downloads the pinned release, checks the include/ and library/ trees against the
pinned tree hash and compiles every library/*.c with mbed-user-threaded.h. The
result and the flags every other Mbed TLS caller must reuse go to build.json.
"""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import hashlib, json, os, subprocess, sys

R = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(R / 'scripts'))
import deps

P = deps.pin('mbedtls')
O = deps.MBED_DIR
S = deps.MBED_SOURCE
CONFIG = R / 'support/native-api/transport/mbed-user-threaded.h'
sha = deps.sha

if not S.is_dir():
    deps.extract_tar(deps.fetch(P['url'], P['sha256']), O, P['top'])
tree = {str(p.relative_to(S)): sha(p) for base in P['treeRoots'] for p in sorted((S / base).rglob('*')) if p.is_file()}
digest = hashlib.sha256(json.dumps(tree, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
assert len(tree) == P['treeFiles'] and digest == P['treeSHA256'], 'Mbed TLS source tree differs from the pin'

CLANG = Path(subprocess.check_output(['xcrun', '--find', 'clang'], text=True).strip())
HOSTSDK = subprocess.check_output(['xcrun', '--sdk', 'macosx', '--show-sdk-path'], text=True).strip()
SDK = deps.theos() / 'sdks/iPhoneOS6.1.sdk'
assert SDK.is_dir(), f'{SDK} is missing; run `make toolchain`'

include = ['-I' + str(S / 'include'), '-I' + str(R / 'ios/api'), '-DMBEDTLS_USER_CONFIG_FILE="' + str(CONFIG) + '"']
# __FILE__ in library asserts must not carry this checkout's path: every Mbed TLS
# caller reuses these flags, so the archives are the same in any clone location.
prefix = ['-ffile-prefix-map=' + str(R) + '=/build']
hostflags = ['-isysroot', HOSTSDK, '-fno-modules', *prefix, '-Os']
armflags = ['-arch', 'armv7', '-isysroot', str(SDK), '-miphoneos-version-min=6.0', '-fno-modules',
            '-Wno-unused-command-line-argument', '-resource-dir', str(CLANG.parent.parent / 'lib/swift/clang'), *prefix, '-Os']
# Deterministic archives: zero member timestamps, sorted members.
env = dict(os.environ, ZERO_AR_DATE='1')


def run(args):
    p = subprocess.run(list(map(str, args)), capture_output=True, text=True, env=env)
    if p.returncode:
        raise SystemExit('Command failed: ' + ' '.join(map(str, args)) + '\n' + p.stderr[-8000:])
    return p.stdout


receipt = {'schema': 2, 'version': P['version'], 'sourceTreeSHA256': digest, 'source': str(S),
           'config': str(CONFIG), 'configSHA256': sha(CONFIG), 'includeFlags': include,
           'hostFlags': hostflags, 'armFlags': armflags, 'clang': str(CLANG),
           'clangVersion': run([CLANG, '--version']).splitlines()[0]}
sources = sorted((S / 'library').glob('*.c'))
for label, flags in [('host', hostflags), ('armv7', armflags)]:
    objects = O / (label + '-objects')
    objects.mkdir(exist_ok=True)
    for old in objects.glob('*.o'):
        old.unlink()

    def compile_one(source):
        obj = objects / (source.stem + '.o')
        run([CLANG, *flags, *include, '-I' + str(S / 'library'), '-c', source, '-o', obj])
        return obj
    with ThreadPoolExecutor(max_workers=os.cpu_count() or 4) as pool:
        built = list(pool.map(compile_one, sources))
    archive = O / ('libmbed-' + label + '.a')
    temporary = archive.with_name(archive.name + '.tmp')
    temporary.unlink(missing_ok=True)
    run(['xcrun', 'ar', 'rcs', temporary, *built])
    os.replace(temporary, archive)
    receipt[label + 'Archive'] = {'path': str(archive), 'sha256': sha(archive), 'objectCount': len(built)}
    print(label, archive.name, receipt[label + 'Archive']['sha256'], flush=True)

(O / 'build.json').write_text(json.dumps(receipt, indent=2) + '\n')
print('MBEDTLS_BUILT')
