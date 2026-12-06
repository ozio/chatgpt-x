#!/usr/bin/env python3
"""Fetch and build every pinned third-party input of ChatGPT X.

Everything lands in the git-ignored .artifacts/deps/. Each download is pinned by
SHA-256 in third-party/pins.json (or in the step's own manifest), and every
step records the hashes of what it produced in .artifacts/deps/state.json.

  python3 scripts/deps.py              build whatever is missing or out of date
  python3 scripts/deps.py --check      only report; exit 1 if anything is not ready
  python3 scripts/deps.py --force voice   rebuild one step (and the steps after it)

Other scripts import this module for the paths below.
"""
import argparse, hashlib, json, os, shutil, subprocess, sys, tarfile, time
from pathlib import Path, PurePosixPath

R = Path(__file__).resolve().parents[1]
DEPS = R / '.artifacts/deps'
DOWNLOADS = DEPS / 'downloads'
PINS = R / 'third-party/pins.json'

MBED_DIR = DEPS / 'mbedtls'
MBED_SOURCE = MBED_DIR / 'mbedtls-3.6.7'
MBED_BUILD = MBED_DIR / 'build.json'
ROOTS = R / 'third-party/mbedtls/system-public-roots.pem'
SSH_DIR = DEPS / 'libssh2'
SSH_SOURCE = SSH_DIR / 'libssh2-1.11.1'
SSH_BUILD = SSH_DIR / 'build.json'
MD4C_DIR = DEPS / 'md4c'
MD4C_SOURCE = MD4C_DIR / 'md4c-release-0.5.2'
MD4C_BUILD = MD4C_DIR / 'build.json'
IOSMATH_DIR = DEPS / 'iosmath'
IOSMATH_SOURCE = IOSMATH_DIR / 'iosMath-0.9.4'
IOSMATH_BUILD = IOSMATH_DIR / 'build.json'
MERMAN_DIR = DEPS / 'merman'
MERMAN_ARCHIVE = MERMAN_DIR / 'libcgx_merman_probe.a'
MERMAN_COMPAT = MERMAN_DIR / 'compat.o'
MERMAN_NOTICES = MERMAN_DIR / 'Notices'
VOICE_DIR = DEPS / 'voice'
VOICE_BUILD = VOICE_DIR / 'armv7/build.json'
VOICE_NOTICES = VOICE_DIR / 'THIRD_PARTY_NOTICES.txt'
ASR_DIR = DEPS / 'pocketsphinx'
ASR_BUILD = ASR_DIR / 'build.json'
WEBPORT_DIR = DEPS / 'webport'
WEBPORT_RUNTIME = WEBPORT_DIR / 'runtime'
SENTINEL_DIR = DEPS / 'sentinel'
TOOLS_MODULES = R / 'tools/node_modules'
STATE = DEPS / 'state.json'

# Archive tools (ar, libtool) then write zero member timestamps: same inputs, same bytes.
os.environ.setdefault('ZERO_AR_DATE', '1')

USER_AGENT = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)'


def sha(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for block in iter(lambda: f.read(1 << 20), b''):
            h.update(block)
    return h.hexdigest()


def tree_sha(root):
    """One hash for a directory: sorted relative paths, file hashes and symlink targets."""
    rows = []
    for p in sorted(Path(root).rglob('*')):
        rel = p.relative_to(root).as_posix()
        if p.is_symlink():
            rows.append(rel + ' -> ' + os.readlink(p))
        elif p.is_file():
            rows.append(rel + ' ' + sha(p))
    return hashlib.sha256('\n'.join(rows).encode()).hexdigest()


def pins():
    return json.loads(PINS.read_text())


def pin(name):
    return pins()[name]


def fetch(url, digest, name=None):
    """Download url into .artifacts/deps/downloads once and check its SHA-256."""
    DOWNLOADS.mkdir(parents=True, exist_ok=True)
    dest = DOWNLOADS / (name or PurePosixPath(url).name)
    if dest.is_file() and sha(dest) == digest:
        return dest
    partial = dest.with_name(dest.name + '.part')
    print('fetch', url, flush=True)
    subprocess.run(['curl', '-fsSL', '--retry', '2', '--max-time', '600', '-A', USER_AGENT,
                    '-o', str(partial), url], check=True)
    got = sha(partial)
    if got != digest:
        partial.unlink()
        raise SystemExit(f'{url}: SHA-256 {got}, expected {digest}')
    os.replace(partial, dest)
    return dest


def extract_tar(archive, dest, top):
    """Extract a release tarball whose members all live under top/, refusing links and escapes."""
    dest.mkdir(parents=True, exist_ok=True)
    with tarfile.open(archive) as tf:
        for m in tf.getmembers():
            parts = PurePosixPath(m.name).parts
            assert parts and parts[0] == top and '..' not in parts and not m.name.startswith('/'), m.name
            assert not m.issym() and not m.islnk(), 'link in ' + m.name
        tf.extractall(dest, filter='data') if hasattr(tarfile, 'data_filter') else tf.extractall(dest)
    return dest / top


def git_checkout(url, commit, dest):
    """Clone url at an exact commit (blobless) or verify an existing clone."""
    def git(*args):
        return subprocess.check_output(['git', '-C', str(dest), *args], text=True).strip()
    if not dest.exists():
        dest.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(['git', 'clone', '--quiet', '--no-checkout', '--filter=blob:none', url, str(dest)], check=True)
        subprocess.run(['git', '-C', str(dest), '-c', 'advice.detachedHead=false', 'checkout', '--quiet', '--detach', commit], check=True)
    assert git('rev-parse', 'HEAD') == commit, (dest, 'not at', commit)
    assert not git('status', '--porcelain', '--untracked-files=no'), (dest, 'has local changes')
    return dest


def theos():
    return Path(os.environ.get('THEOS', str(Path.home() / 'theos')))


# ---------------------------------------------------------------------------
# Steps. Each has the files that define its recipe and the outputs it records.

def _run_script(*argv):
    subprocess.run([sys.executable, *map(str, argv)], cwd=R, check=True)


def _tools():
    subprocess.run(['npm', 'ci', '--ignore-scripts', '--no-audit', '--no-fund'], cwd=R / 'tools', check=True)


def _sentinel():
    SENTINEL_DIR.mkdir(parents=True, exist_ok=True)
    for f in pin('sentinel')['files']:
        shutil.copyfile(fetch(f['url'], f['sha256'], f['name']), SENTINEL_DIR / f['name'])


def _webport():
    if WEBPORT_RUNTIME.exists():
        shutil.rmtree(WEBPORT_RUNTIME)
    _run_script(R / 'scripts/webport-bundle.py', '--output', WEBPORT_RUNTIME)


STEPS = [
    dict(name='tools', what='Babel and core-js for JavaScript preparation (npm ci)', run=_tools,
         recipe=['tools/package.json', 'tools/package-lock.json'],
         outputs=lambda: {'tools/node_modules/.package-lock.json': R / 'tools/node_modules/.package-lock.json'}),
    dict(name='mbedtls', what='Mbed TLS 3.6.7, host and armv7 archives', run=lambda: _run_script(R / 'third-party/mbedtls/build.py'),
         recipe=['third-party/mbedtls/build.py', 'third-party/mbedtls/mbed-user-threaded.h'], pins=['mbedtls'],
         outputs=lambda: {'build.json': MBED_BUILD, 'libmbed-armv7.a': MBED_DIR / 'libmbed-armv7.a', 'libmbed-host.a': MBED_DIR / 'libmbed-host.a'}),
    dict(name='sentinel', what='two public chatgpt.com scripts for the Sentinel module', run=_sentinel, pins=['sentinel'],
         outputs=lambda: {f['name']: SENTINEL_DIR / f['name'] for f in pin('sentinel')['files']}),
    dict(name='libssh2', what='libssh2 1.11.1 on Mbed TLS, armv7', run=lambda: _run_script(R / 'third-party/libssh2/build.py'),
         recipe=['third-party/libssh2/build.py'], pins=['libssh2'], after=['mbedtls'],
         outputs=lambda: {'build.json': SSH_BUILD, 'libssh2.a': SSH_DIR / 'armv7/src/libssh2.a'}),
    dict(name='md4c', what='md4c 0.5.2 Markdown parser, host and armv7 archives', run=lambda: _run_script(R / 'third-party/md4c/build.py'),
         recipe=['third-party/md4c/build.py'], pins=['md4c'],
         outputs=lambda: {'build.json': MD4C_BUILD, 'libmd4c-armv7.a': MD4C_DIR / 'libmd4c-armv7.a', 'libmd4c-host.a': MD4C_DIR / 'libmd4c-host.a'}),
    dict(name='iosmath', what='iosMath 0.9.4 formula typesetter and the Latin Modern Math font, host and armv7', run=lambda: _run_script(R / 'third-party/iosmath/build.py'),
         recipe=['third-party/iosmath/build.py'], pins=['iosmath'],
         outputs=lambda: {'build.json': IOSMATH_BUILD, 'libiosmath-armv7.a': IOSMATH_DIR / 'libiosmath-armv7.a', 'libiosmath-host.a': IOSMATH_DIR / 'libiosmath-host.a',
                          'latinmodern-math.otf': IOSMATH_DIR / 'fonts/mathFonts.bundle/latinmodern-math.otf'}),
    dict(name='voice', what='realtime voice: libpeer, libsrtp, usrsctp, Opus, private Mbed TLS', run=lambda: _run_script(R / 'third-party/voice/build.py', '--target', 'armv7'),
         recipe=['third-party/voice/build.py', 'third-party/voice/mbed-voice.h', 'third-party/voice/clock.c',
                 'ios/voice/CGXVoicePeer.c', 'ios/voice/CGXVoicePacket.c', 'ios/voice/CGXVoicePCM.c',
                 'ios/voice/CGXVoicePeer.h', 'ios/voice/CGXVoicePacket.h', 'ios/voice/CGXVoicePCM.h'],
         pins=['libpeer', 'libsrtp', 'usrsctp', 'opus'], after=['mbedtls'],
         outputs=lambda: {'build.json': VOICE_BUILD, 'libCGXRealtime.a': VOICE_DIR / 'armv7/libCGXRealtime.a', 'THIRD_PARTY_NOTICES.txt': VOICE_NOTICES}),
    dict(name='pocketsphinx', what='PocketSphinx 5.0.4 and the en-US model', run=lambda: _run_script(R / 'third-party/pocketsphinx/build.py'),
         recipe=['third-party/pocketsphinx/build.py'], after=['mbedtls'],
         outputs=lambda: {'build.json': ASR_BUILD, 'libpocketsphinx.a': ASR_DIR / 'armv7/libpocketsphinx.a', 'OfflineSpeechModel': ASR_DIR / 'OfflineSpeechModel'}),
    dict(name='webport', what='Web Port runtime from the pinned lululab packages', run=_webport,
         recipe=['scripts/webport-bundle.py', 'third-party/webport/inputs.json', 'third-party/webport/runtime.json'],
         outputs=lambda: {'runtime': WEBPORT_RUNTIME}),
    dict(name='merman', what='Merman 0.12.1 for native flowcharts, armv7',
         run=lambda: _run_script(R / 'third-party/merman/build.py', MERMAN_DIR),
         recipe=['third-party/merman/build.py', 'third-party/merman/Cargo.toml', 'third-party/merman/Cargo.lock',
                 'third-party/merman/src/lib.rs', 'third-party/merman/compat.c'],
         outputs=lambda: {'archive': MERMAN_ARCHIVE, 'compat.o': MERMAN_COMPAT, 'Notices': MERMAN_NOTICES}),
]
BY_NAME = {s['name']: s for s in STEPS}


def recipe_sha(step):
    h = hashlib.sha256()
    for rel in step.get('recipe', []):
        h.update(rel.encode() + b'\0' + sha(R / rel).encode() + b'\n')
    for name in step.get('pins', []):
        h.update(json.dumps(pin(name), sort_keys=True).encode() + b'\n')
    return h.hexdigest()


def output_hashes(step):
    out = {}
    for label, path in step['outputs']().items():
        if path.is_dir():
            out[label] = 'tree:' + tree_sha(path)
        elif path.is_file():
            out[label] = sha(path)
        else:
            out[label] = None
    return out


def load_state():
    try:
        return json.loads(STATE.read_text())
    except (OSError, ValueError):
        return {}


def status(step, state=None):
    state = load_state() if state is None else state
    rec = state.get(step['name'])
    if not rec:
        return 'missing'
    outputs = output_hashes(step)
    if any(v is None for v in outputs.values()):
        return 'missing'
    if rec.get('recipe') != recipe_sha(step):
        return 'stale'
    if rec.get('outputs') != outputs:
        return 'modified'
    return 'ok'


def require(*names):
    """Stop with a clear message unless the named steps are built and unchanged."""
    state = load_state()
    bad = [(n, status(BY_NAME[n], state)) for n in names]
    bad = [(n, s) for n, s in bad if s != 'ok']
    if bad:
        raise SystemExit('Build inputs not ready: ' + ', '.join(f'{n} ({s})' for n, s in bad) +
                         '. Run `make deps` (python3 scripts/deps.py).')


def check_host():
    problems = []
    for tool in ['git', 'curl', 'cmake', 'node', 'npm', 'gmake', 'ldid', 'xcrun']:
        if not shutil.which(tool):
            problems.append('missing tool: ' + tool)
    sdk = theos() / 'sdks/iPhoneOS6.1.sdk'
    if not sdk.is_dir():
        problems.append(f'missing {sdk} (run `make toolchain`)')
    ld = Path(os.environ.get('THEOS_LEGACY_PREFIX', str(theos() / 'toolchain/legacy'))) / 'bin/arm-apple-darwin11-ld'
    if not ld.exists():
        problems.append(f'missing {ld} (run `make toolchain`)')
    return problems


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--check', action='store_true', help='report the state of every step and build nothing')
    ap.add_argument('--force', nargs='+', metavar='STEP', choices=list(BY_NAME), default=[],
                    help='rebuild these steps and every step that depends on them')
    ap.add_argument('steps', nargs='*', metavar='STEP', help='limit to these steps: ' + ', '.join(BY_NAME))
    a = ap.parse_args()
    unknown = [s for s in a.steps if s not in BY_NAME]
    if unknown:
        ap.error('unknown step: ' + ', '.join(unknown))
    wanted = [s for s in STEPS if not a.steps or s['name'] in a.steps]
    state = load_state()

    if a.check:
        ok = True
        for s in wanted:
            st = status(s, state)
            ok &= st == 'ok'
            print(f'{s["name"]:<13} {st:<9} {s["what"]}')
        for p in check_host():
            ok = False
            print('host         ', p)
        sys.exit(0 if ok else 1)

    problems = check_host()
    if problems:
        raise SystemExit('\n'.join(problems))
    rebuilt = set()
    for s in wanted:
        forced = s['name'] in a.force or any(d in rebuilt for d in s.get('after', []))
        st = status(s, state)
        if st == 'ok' and not forced:
            print(f'{s["name"]:<13} ok')
            continue
        print(f'== {s["name"]}: {s["what"]} ({"forced" if forced and st == "ok" else st})', flush=True)
        started = time.time()
        s['run']()
        state[s['name']] = dict(recipe=recipe_sha(s), outputs=output_hashes(s),
                                seconds=round(time.time() - started, 1))
        missing = [k for k, v in state[s['name']]['outputs'].items() if v is None]
        if missing:
            raise SystemExit(f'{s["name"]}: did not produce ' + ', '.join(missing))
        DEPS.mkdir(parents=True, exist_ok=True)
        STATE.write_text(json.dumps(state, indent=2, sort_keys=True) + '\n')
        rebuilt.add(s['name'])
    print('DEPS_READY')


if __name__ == '__main__':
    main()
