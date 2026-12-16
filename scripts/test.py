#!/usr/bin/env python3
"""Run every offline check (make test). No device, no network, no account.

Each suite compiles its fixtures against the app sources for the Mac, in a host
and an ASan/UBSan build, and runs them with outgoing network denied. Needs
`make deps` (Mbed TLS, libssh2). Logs go to .artifacts/tests/<time>/.

  make test                      all suites
  make test ONLY=codex-pair      one suite (names: --list)
"""
import argparse
import concurrent.futures
import os
import re
import subprocess
import sys
import time
from pathlib import Path

R = Path(__file__).resolve().parents[1]
REPLAYS = R / 'tests/domain-replays/run.py'


def replay_suites():
    usage = subprocess.run([sys.executable, str(REPLAYS), '-h'], capture_output=True, text=True, cwd=R).stdout
    match = re.search(r'\{([a-z0-9,-]+)\}', usage)
    return sorted(match.group(1).split(',')) if match else []


def suites():
    found = {
        'phone-window': lambda out: [sys.executable, 'tests/phone-window/run.py', str(out)],
        'webport': lambda out: ['sh', 'tests/webport/run.sh', str(out)],
        'localization': lambda out: [sys.executable, 'tests/localization/run.py', str(out)],
        'release': lambda out: [sys.executable, 'tests/release/run.py', str(out)],
        'app-updates': lambda out: ['sh', 'tests/app-updates/run.sh', str(out)],
        'dictation-streaming': lambda out: [sys.executable, 'tests/dictation-streaming/run.py', str(out)],
        'chat-ui-models': lambda out: [sys.executable, 'tests/chat-ui-models/run.py', str(out)],
        'dil-script': lambda out: [sys.executable, 'tests/dil-script/run.py', str(out)],
        'markdown-tree': lambda out: [sys.executable, 'tests/markdown-tree/run.py', str(out)],
        'codex-pair': lambda out: ['sh', 'tests/codex-pair/run.sh', str(out)],
        'voice-realtime': lambda out: ['sh', 'tests/voice-realtime/run.sh', str(out)],
        'feature-matrix': lambda out: [sys.executable, 'scripts/feature-matrix.py', '--check'],
    }
    for name in replay_suites():
        found['replay/' + name] = (lambda n: lambda out: [sys.executable, str(REPLAYS), n, str(out)])(name)
    return found


def run(name, command, root):
    out = root / name.replace('/', '-')
    started = time.monotonic()
    with open(str(out) + '.log', 'w') as log:
        code = subprocess.run(command(out), cwd=R, stdout=log, stderr=subprocess.STDOUT).returncode
    text = Path(str(out) + '.log').read_text(errors='replace')
    markers = sorted(set(re.findall(r'\b[A-Z][A-Z0-9_]+_OK\b', text)))
    ok = code == 0 and bool(markers)
    return name, ok, time.monotonic() - started, markers, text.strip().splitlines()[-6:]


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--only', action='append', help='suite name or prefix (repeatable)')
    p.add_argument('--list', action='store_true')
    p.add_argument('--jobs', type=int, default=max(1, (os.cpu_count() or 2) // 2))
    a = p.parse_args()
    available = suites()
    if a.list:
        print('\n'.join(available))
        return 0
    chosen = {n: c for n, c in available.items()
              if not a.only or any(n == o or n.startswith(o.rstrip('/') + '/') for o in a.only)}
    if not chosen:
        sys.exit('No suite matches ' + ', '.join(a.only or []))
    if not (R / '.artifacts/deps/state.json').exists():
        sys.exit('Run make deps first.')
    root = R / '.artifacts/tests' / time.strftime('%Y%m%d-%H%M%S')
    root.mkdir(parents=True)
    print('Running %d suites, logs in %s' % (len(chosen), root.relative_to(R)), flush=True)
    failed = []
    with concurrent.futures.ThreadPoolExecutor(a.jobs) as pool:
        jobs = [pool.submit(run, n, c, root) for n, c in chosen.items()]
        for job in concurrent.futures.as_completed(jobs):
            name, ok, seconds, markers, tail = job.result()
            print('%s %-48s %5.0fs %s' % ('ok  ' if ok else 'FAIL', name, seconds, ' '.join(markers)[:90]), flush=True)
            if not ok:
                failed.append(name)
                for line in tail:
                    print('     | ' + line[:160])
    print('\n%d passed, %d failed' % (len(chosen) - len(failed), len(failed)))
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
