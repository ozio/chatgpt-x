#!/usr/bin/env python3
"""libssh2 1.11.1 on the transport's Mbed TLS, for Codex over SSH. Host and armv7 archives."""
import json, os, shlex, subprocess, sys
from pathlib import Path

R = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(R / 'scripts'))
import deps

P = deps.pin('libssh2')
O = deps.SSH_DIR
T = json.loads(deps.MBED_BUILD.read_text())
source = deps.SSH_SOURCE
if not source.is_dir():
    deps.extract_tar(deps.fetch(P['url'], P['sha256']), O, P['top'])

# The memory RSA loader omits mbedtls_rsa_init before rsa_copy. In a threaded
# Mbed TLS build this leaves its mutex invalid, so signing fails. Mirror the
# initialization used by upstream's file loader, without changing algorithms.
crypto = source / 'src/mbedtls.c'
text = crypto.read_text()
needle = '    *rsa = (libssh2_rsa_ctx *) mbedtls_calloc(1, sizeof(libssh2_rsa_ctx));\n    if(!*rsa)\n        return -1;'
patched = needle + '\n\n#if MBEDTLS_VERSION_NUMBER >= 0x03000000\n    mbedtls_rsa_init(*rsa);\n#else\n    mbedtls_rsa_init(*rsa, MBEDTLS_RSA_PKCS_V15, 0);\n#endif'
if patched not in text:
    assert text.count(needle) == 1, 'libssh2 RSA loader changed upstream'
    crypto.write_text(text.replace(needle, patched))

commands = []
env = dict(os.environ, ZERO_AR_DATE='1')


def run(name, args):
    p = subprocess.run(list(map(str, args)), capture_output=True, text=True, timeout=600, env=env)
    (O / (name + '.log')).write_text(p.stdout + p.stderr)
    commands.append(dict(name=name, exit=p.returncode))
    if p.returncode:
        raise SystemExit(name + ': ' + (p.stdout + p.stderr)[-5000:])


disabled = ['-DLIBSSH2_NO_DSA', '-DLIBSSH2_NO_RSA_SHA1', '-DLIBSSH2_NO_AES_CBC', '-DLIBSSH2_NO_RC4',
            '-DLIBSSH2_NO_3DES', '-DLIBSSH2_NO_BLOWFISH', '-DLIBSSH2_NO_CAST']
result = {}
for platform in ['host', 'armv7']:
    build = O / platform
    sdkflags = T['hostFlags'] if platform == 'host' else T['armFlags']
    sdk = sdkflags[sdkflags.index('-isysroot') + 1]
    flags = [*sdkflags, *[x for x in T['includeFlags'] if not x.startswith('-I')], *disabled]
    args = ['cmake', '-S', source, '-B', build, '-DBUILD_SHARED_LIBS=OFF', '-DBUILD_STATIC_LIBS=ON',
            '-DBUILD_EXAMPLES=OFF', '-DBUILD_TESTING=OFF', '-DCRYPTO_BACKEND=mbedTLS',
            '-DENABLE_ZLIB_COMPRESSION=OFF', '-DENABLE_DEBUG_LOGGING=OFF', '-DCMAKE_BUILD_TYPE=Release',
            '-DCMAKE_C_COMPILER=' + T['clang'], '-DCMAKE_C_FLAGS=' + shlex.join(flags),
            '-DMBEDTLS_INCLUDE_DIR=' + str(deps.MBED_SOURCE / 'include'),
            '-DMBEDCRYPTO_LIBRARY=' + T[platform + 'Archive']['path'], '-DCMAKE_OSX_SYSROOT=' + sdk]
    if platform == 'armv7':
        args += ['-DCMAKE_SYSTEM_NAME=Generic', '-DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY',
                 '-DCMAKE_OSX_ARCHITECTURES=armv7']
    run('ssh-' + platform + '-configure', args)
    run('ssh-' + platform + '-build', ['cmake', '--build', build, '--parallel', str(os.cpu_count() or 4)])
    library = build / 'src/libssh2.a'
    assert library.is_file()
    result[platform] = dict(path=str(library), sha256=deps.sha(library))
    print(platform, library.name, result[platform]['sha256'], flush=True)

(O / 'build.json').write_text(json.dumps(dict(version=P['version'], sourceSHA256=P['sha256'],
    source=str(source), patchSHA256=deps.sha(crypto), mbedArchives={k: T[k + 'Archive']['sha256'] for k in result},
    archives=result, commands=commands), indent=2) + '\n')
print('LIBSSH2_BUILT')
