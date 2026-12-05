"""Development touch input for a USB-connected iOS 6 device (see docs/device.md).

The helper has two parts, both built from ios/phone-tools/touch/:

- ChatGPTXTouch.dylib, a MobileSubstrate library loaded only into backboardd
  that replays digitizer events (CGXTouchHID.m);
- cgxtouch, a small device-side client that sends one JSON request to it.

Each device gets its own random token, kept in .private/devices/<name>/touch-token
and compiled into its dylib. Installing or removing the helper restarts
backboardd, which restarts the device's interface and closes running apps.
"""
import hashlib
import json
import os
import secrets
import subprocess
import time
import uuid
from pathlib import Path

R = Path(__file__).resolve().parents[1]
SOURCE = R / 'ios/phone-tools/touch'
LIBRARY = '/Library/MobileSubstrate/DynamicLibraries/ChatGPTXTouch'
HOME = '/var/root/ChatGPTXTouch'
CLIENT = HOME + '/cgxtouch'
# The helper this project used before it had its own (pixel coordinates, 640x1136).
LEGACY_LIBRARY = '/Library/MobileSubstrate/DynamicLibraries/ReviveChatTouch'
LEGACY_HOME = '/var/root/ReviveChatTouch'


def uses_fractions(helper_path):
    """New helpers take fractions of the framebuffer; the legacy one took 640x1136 pixels."""
    return 'ReviveChatTouch' not in helper_path


def _theos():
    return Path(os.environ.get('THEOS', str(Path.home() / 'theos')))


def build(private_dir, output):
    """Compile the dylib and client for one device. Returns {file: sha256}."""
    private_dir = Path(private_dir)
    private_dir.mkdir(parents=True, exist_ok=True, mode=0o700)
    token_file = private_dir / 'touch-token'
    if not token_file.exists():
        token_file.write_text(secrets.token_hex(32) + '\n')
        token_file.chmod(0o600)
    token = token_file.read_text().strip()
    theos = _theos()
    sdk = theos / 'sdks/iPhoneOS6.1.sdk'
    linker = theos / 'toolchain/legacy/bin/arm-apple-darwin11-ld'
    if not sdk.is_dir() or not linker.is_file():
        raise RuntimeError('The iOS 6 toolchain is missing; run make toolchain')
    clang = subprocess.check_output(['xcrun', '--find', 'clang'], text=True).strip()
    flags = ['-arch', 'armv7', '-isysroot', str(sdk), '-miphoneos-version-min=6.0', '-fno-modules',
             '-fno-objc-arc', '-Os', '-Wall', '-Werror', '-Wno-unused-command-line-argument',
             '--ld-path=' + str(linker), '-mlinker-version=450', '-Wl,-no_data_const',
             '-Wl,-no_fixup_chains', '-Wl,-sdk_version,6.1', '-framework', 'Foundation',
             '-framework', 'CoreFoundation']
    out = Path(output)
    out.mkdir(parents=True, exist_ok=True, mode=0o700)
    subprocess.run([clang, *flags, '-dynamiclib', '-install_name', LIBRARY + '.dylib',
                    '-DCGX_TOUCH_TOKEN=@"' + token + '"', str(SOURCE / 'CGXTouchHID.m'),
                    '-o', str(out / 'ChatGPTXTouch.dylib')], check=True)
    subprocess.run([clang, *flags, str(SOURCE / 'cgxtouch.m'), '-o', str(out / 'cgxtouch')], check=True)
    for name in ['ChatGPTXTouch.dylib', 'cgxtouch']:
        subprocess.run(['ldid', '-S', str(out / name)], check=True)
    (out / 'ChatGPTXTouch.plist').write_text('{ Filter = { Executables = ( "backboardd" ); }; }\n')
    return {name: hashlib.sha256((out / name).read_bytes()).hexdigest()
            for name in ['ChatGPTXTouch.dylib', 'cgxtouch', 'ChatGPTXTouch.plist']}


def ping(phone, client=CLIENT):
    request = json.dumps({'op': 'ping'})
    return json.loads(phone.remote([client, request]))


def _wait_ready(phone, seconds=45):
    deadline = time.monotonic() + seconds
    last = None
    while time.monotonic() < deadline:
        try:
            last = ping(phone)
            if last.get('callbackReady'):
                return last
        except (RuntimeError, ValueError, subprocess.TimeoutExpired) as error:
            last = {'error': str(error)}
        time.sleep(1.5)
    raise RuntimeError('The touch helper did not become ready: ' + json.dumps(last))


def _restart_backboardd(phone):
    phone.remote(['sh', '-c', 'killall backboardd || true'], timeout=30)
    time.sleep(6)


def install(phone, private_dir, output):
    """Build, publish and start the helper on the connected device; removes the legacy one."""
    hashes = build(private_dir, Path(output) / 'touch-build')
    built = Path(output) / 'touch-build'
    stage = '/var/tmp/cgxtouch-' + uuid.uuid4().hex
    phone.remote(['mkdir', '-m', '700', stage])
    for name in ['ChatGPTXTouch.dylib', 'ChatGPTXTouch.plist', 'cgxtouch']:
        phone.copy(built / name, phone.profile['host'] + ':' + stage + '/' + name)
    phone.copy(Path(private_dir) / 'touch-token', phone.profile['host'] + ':' + stage + '/token')
    steps = [
        'mkdir -p -m 700 ' + HOME,
        'mv -f %s/token %s/token' % (stage, HOME), 'chmod 600 %s/token' % HOME,
        'mv -f %s/cgxtouch %s' % (stage, CLIENT), 'chmod 700 ' + CLIENT,
        'mv -f %s/ChatGPTXTouch.dylib %s.dylib' % (stage, LIBRARY),
        'mv -f %s/ChatGPTXTouch.plist %s.plist' % (stage, LIBRARY),
        'chmod 644 %s.dylib %s.plist' % (LIBRARY, LIBRARY),
        'rm -f %s.dylib %s.plist' % (LEGACY_LIBRARY, LEGACY_LIBRARY),
        'rm -rf -- ' + LEGACY_HOME, 'rm -rf -- ' + stage,
    ]
    phone.remote(['sh', '-c', ' && '.join(steps)], timeout=60)
    _restart_backboardd(phone)
    return {'installed': hashes, 'ping': _wait_ready(phone), 'legacyRemoved': True}


def uninstall(phone):
    command = 'rm -f %s.dylib %s.plist && rm -rf -- %s' % (LIBRARY, LIBRARY, HOME)
    phone.remote(['sh', '-c', command], timeout=30)
    _restart_backboardd(phone)
    return {'removed': True}


def play(phone, helper_path, bundle, frames):
    request = json.dumps({'op': 'play', 'bundleId': bundle, 'frames': frames})
    return json.loads(phone.remote([helper_path, request], timeout=40))


def to_fractions(frames, width, height):
    """Pixel frames (screenshot space) → fractions of the framebuffer."""
    converted = []
    for frame in frames:
        contacts = [dict(c, x=round(c['x'] / width, 6), y=round(c['y'] / height, 6)) for c in frame['contacts']]
        converted.append(dict(frame, contacts=contacts))
    return converted


__all__ = ['build', 'install', 'uninstall', 'ping', 'play', 'to_fractions', 'uses_fractions', 'CLIENT']
