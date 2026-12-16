#!/usr/bin/env python3
"""Set up a USB-connected, jailbroken legacy iOS device for development (make phone-setup).

Writes a private device profile under .private/devices/ that scripts/phone.py
picks up automatically, then checks what the device has:

1. reads the identity of the one connected supported device (or --udid);
2. starts a UDID-bound iproxy tunnel from a loopback port to the device's SSH;
3. records the device's SSH host key after you compare its fingerprint;
4. creates an SSH key for this device and authorises it. The only password
   step is yours: when the key is not authorised yet, ssh asks for the device's
   root password once. Agents never type it; they print the command instead;
5. checks appinst or installation_proxy, uiopen, OpenSSH and MobileSubstrate.

Run it again at any time: it keeps the existing key, port and host key.
"""
import argparse
import hashlib
import json
import os
import re
import socket
import subprocess
import sys
import time
from pathlib import Path

R = Path(__file__).resolve().parents[1]
DEVICES = R / '.private/devices'
IDENTITY_KEYS = ('ProductType', 'ProductVersion', 'BuildVersion')
LEGACY_SSH = [
    'KexAlgorithms +diffie-hellman-group1-sha1,diffie-hellman-group14-sha1,diffie-hellman-group-exchange-sha1',
    'HostKeyAlgorithms +ssh-rsa',
    'PubkeyAcceptedAlgorithms +ssh-rsa',
    'Ciphers +aes128-cbc,3des-cbc,aes128-ctr,aes256-ctr',
]


def supported(identity):
    return identity['ProductVersion'].startswith('6.') or (
        identity['ProductType'] == 'iPhone4,1' and
        (identity['ProductVersion'], identity['BuildVersion']) in
        {('8.4.1', '12H321'), ('9.3.6', '13G37')})


def connected_devices():
    try:
        out = subprocess.check_output(['idevice_id', '-l'], text=True)
    except FileNotFoundError:
        raise SystemExit('libimobiledevice is missing: brew install libimobiledevice')
    devices = []
    for udid in dict.fromkeys(out.split()):
        identity = {k: subprocess.check_output(['ideviceinfo', '-u', udid, '-k', k], text=True).strip()
                    for k in IDENTITY_KEYS}
        devices.append((udid, identity))
    return devices


def port_open(port):
    with socket.socket() as s:
        s.settimeout(0.5)
        return s.connect_ex(('127.0.0.1', port)) == 0


def ensure_tunnel(udid, port, log_dir=None):
    """Start `iproxy PORT 22 -u UDID` on loopback unless the port already answers."""
    if port_open(port):
        return 'running'
    log = open(Path(log_dir or DEVICES) / ('iproxy-%d.log' % port), 'a')
    subprocess.Popen(['iproxy', '%d:22' % port, '-u', udid], stdout=log, stderr=log,
                     stdin=subprocess.DEVNULL, start_new_session=True)
    for _ in range(20):
        time.sleep(0.25)
        if port_open(port):
            return 'started'
    raise SystemExit('iproxy did not open port %d; is the device unlocked and trusted?' % port)


def free_port(udid):
    base = 2300 + int(hashlib.sha256(udid.encode()).hexdigest(), 16) % 90
    for port in range(base, base + 10):
        # A tunnel this script started earlier for the same device can be reused.
        ours = subprocess.run(['pgrep', '-f', 'iproxy %d:22 -u %s' % (port, udid)], capture_output=True).returncode == 0
        if ours or not port_open(port):
            return port
    raise SystemExit('No free loopback port near %d; pass --port' % base)


def ssh(config, host, command, batch=True, timeout=20):
    argv = ['ssh', '-F', str(config)]
    if batch:
        argv += ['-o', 'BatchMode=yes']
    return subprocess.run([*argv, host, command], capture_output=batch, text=True, timeout=timeout,
                          stdin=None if not batch else subprocess.DEVNULL)


def write_config(folder, host, port):
    lines = ['Host ' + host, '  HostName 127.0.0.1', '  Port %d' % port, '  User root',
             '  IdentityFile ' + str(folder / 'id_rsa'), '  IdentitiesOnly yes',
             '  PreferredAuthentications publickey', '  StrictHostKeyChecking yes',
             '  UserKnownHostsFile ' + str(folder / 'known_hosts'), '  ConnectTimeout 15',
             *('  ' + line for line in LEGACY_SSH)]
    (folder / 'ssh_config').write_text('\n'.join(lines) + '\n')
    (folder / 'ssh_config').chmod(0o600)


def record_host_key(folder, port, accept):
    known = folder / 'known_hosts'
    if known.exists() and known.read_text().strip():
        return 'kept'
    scan = subprocess.run(['ssh-keyscan', '-p', str(port), '-t', 'rsa', '127.0.0.1'],
                          capture_output=True, text=True, timeout=20)
    entries = [l for l in scan.stdout.splitlines() if l and not l.startswith('#')]
    if not entries:
        raise SystemExit('The device did not answer on SSH. Install OpenSSH from Cydia and try again.')
    tmp = folder / 'known_hosts.new'
    tmp.write_text('\n'.join(entries) + '\n')
    print_fp = subprocess.run(['ssh-keygen', '-lf', str(tmp)], capture_output=True, text=True).stdout.strip()
    print('Device SSH host key: ' + print_fp)
    print('Compare it with the device (on the device: ssh-keygen -lf /etc/ssh/ssh_host_rsa_key.pub).')
    if not accept:
        if not sys.stdin.isatty():
            tmp.unlink()
            raise SystemExit('Run again with --accept-host-key once the fingerprint matches.')
        if input('Trust this host key? [y/N] ').strip().lower() != 'y':
            tmp.unlink()
            raise SystemExit('Host key not trusted.')
    tmp.rename(known)
    known.chmod(0o600)
    return 'recorded'


def ensure_key(folder, name):
    key = folder / 'id_rsa'
    if not key.exists():
        # RSA: the OpenSSH builds for iOS 6 in Cydia predate Ed25519.
        subprocess.run(['ssh-keygen', '-q', '-t', 'rsa', '-b', '3072', '-N', '', '-C', 'chatgptx-' + name,
                        '-f', str(key)], check=True)
    return key


def authorise(folder, host):
    config = folder / 'ssh_config'
    if ssh(config, host, 'true').returncode == 0:
        return 'authorised'
    pub = (folder / 'id_rsa.pub').read_text().strip()
    remote = ('mkdir -p ~/.ssh && chmod 700 ~/.ssh && touch ~/.ssh/authorized_keys && '
              'grep -qxF "%s" ~/.ssh/authorized_keys || echo "%s" >> ~/.ssh/authorized_keys; '
              'chmod 600 ~/.ssh/authorized_keys') % (pub, pub)
    password_login = ['ssh', '-F', str(config), '-o', 'BatchMode=no', '-o', 'IdentitiesOnly=yes',
                      '-o', 'PubkeyAuthentication=no',
                      '-o', 'PreferredAuthentications=password,keyboard-interactive', host, remote]
    if not sys.stdin.isatty():
        print('\nThe key is not authorised yet. A person runs this once and types the device\'s root password:')
        print('  ' + ' '.join(_quote(a) for a in password_login))
        print('Then run make phone-setup again.')
        return 'needs-password'
    print('Authorising the key: type the device\'s root password (the jailbreak default is alpine; change it with passwd).')
    if subprocess.run(password_login).returncode != 0 or ssh(config, host, 'true').returncode != 0:
        raise SystemExit('Key login still fails; check the password and OpenSSH on the device.')
    return 'authorised'


def _quote(arg):
    return arg if re.fullmatch(r'[\w@%+=:,./-]+', arg) else "'" + arg.replace("'", "'\\''") + "'"


def device_tools(folder, host):
    checks = {
        'appinst': 'test -x /usr/bin/appinst',
        'uiopen': 'test -x /usr/bin/uiopen',
        'ssh-agent': 'test -x /usr/bin/ssh-agent',
        'MobileSubstrate': 'test -f /Library/MobileSubstrate/MobileSubstrate.dylib',
        'touchHelper': 'test -x /var/root/ChatGPTXTouch/cgxtouch',
    }
    result = {}
    for name, command in checks.items():
        result[name] = ssh(folder / 'ssh_config', host, command).returncode == 0
    return result


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--name', help='profile name, for example iphone5 or ipad (default: from the model)')
    p.add_argument('--udid', help='pick this device when several are connected')
    p.add_argument('--port', type=int, help='loopback port for the SSH tunnel')
    p.add_argument('--accept-host-key', action='store_true', help='trust the scanned host key without asking')
    a = p.parse_args()

    devices = [(u, i) for u, i in connected_devices() if not a.udid or u == a.udid]
    eligible = [(u, i) for u, i in devices if supported(i)]
    if len(eligible) != 1:
        found = ', '.join('%s iOS %s' % (i['ProductType'], i['ProductVersion']) for _, i in devices) or 'none'
        raise SystemExit('Connect exactly one iOS 6 device or 4s on 8.4.1/9.3.6 over USB, or pass --udid (found: %s).' % found)
    udid, identity = eligible[0]
    name = a.name or re.sub(r'[^a-z0-9]+', '-', identity['ProductType'].lower()).strip('-')
    if not a.name and not identity['ProductVersion'].startswith('6.'):
        name += '-' + identity['BuildVersion'].lower()
    if not re.fullmatch(r'[a-z0-9][a-z0-9-]{0,30}', name):
        raise SystemExit('Use a short lowercase --name')
    DEVICES.mkdir(parents=True, exist_ok=True, mode=0o700)
    folder = DEVICES / name
    folder.mkdir(exist_ok=True, mode=0o700)
    profile_path = DEVICES / (name + '.json')
    old = json.loads(profile_path.read_text()) if profile_path.exists() else {}
    if old and old.get('udid') != udid:
        raise SystemExit('Profile %s belongs to another device; pick another --name.' % name)
    port = a.port or old.get('port') or free_port(udid)
    host = 'cgx-' + name

    write_config(folder, host, port)
    tunnel = ensure_tunnel(udid, port, folder)
    host_key = record_host_key(folder, port, a.accept_host_key)
    ensure_key(folder, name)
    auth = authorise(folder, host)
    profile = {'schema': 2, 'name': name, 'udid': udid, 'identity': identity, 'host': host,
               'sshConfig': str(folder / 'ssh_config'), 'port': port,
               'touchHelper': '/var/root/ChatGPTXTouch/cgxtouch', 'touchPrivate': str(folder)}
    tmp = profile_path.with_suffix('.tmp')
    tmp.write_text(json.dumps(profile, indent=2) + '\n')
    tmp.chmod(0o600)
    tmp.rename(profile_path)
    report = {'profile': str(profile_path), 'device': identity, 'tunnel': tunnel, 'port': port,
              'hostKey': host_key, 'key': auth}
    if auth == 'authorised':
        tools = device_tools(folder, host)
        report['deviceTools'] = tools
        missing = []
        if not tools['appinst']:
            missing.append('appinst is missing: installs go through installation_proxy (AppSync Unified still required)')
        if not tools['uiopen']:
            missing.append('uiopen is missing: install it from Cydia to launch the app from the Mac')
        if not identity['ProductVersion'].startswith('6.'):
            missing.append('For in-app actions use scripts/phone.py window with a development build')
        elif not tools['MobileSubstrate']:
            missing.append('Check Cydia Substrate (MobileSubstrate) for touch input')
        elif not tools['touchHelper']:
            missing.append('touch input is not installed: make phone-touch-install DEVICE=' + name)
        report['next'] = missing or ['make phone-doctor DEVICE=' + name]
    print(json.dumps(report, indent=2))
    return 0 if auth == 'authorised' else 2


if __name__ == '__main__':
    sys.exit(main())
