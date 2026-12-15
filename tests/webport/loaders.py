"""Check the actual loader metadata, including the system-engine variant."""
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

sys.path.insert(0, str(Path('scripts').resolve()))
from deps import WEBPORT_RUNTIME

pin = json.loads(Path('third-party/webport/runtime.json').read_text())
manifest = (WEBPORT_RUNTIME / 'Manifest.json').read_bytes()
assert hashlib.sha256(manifest).hexdigest() == pin['manifestSHA256']
files = json.loads(manifest)['files']
for variant in ('system', 'bundled'):
    for name, expected in [('WK26', {'CGXWBlockProtocol', 'CGXWPageZoomPanel'}),
                           ('STBridge', {'CGXBridgeObj'})]:
        relative = f'Loaders/{variant}/{name}.dylib'
        loader = WEBPORT_RUNTIME / relative
        assert hashlib.sha256(loader.read_bytes()).hexdigest() == files[relative]['sha256']
        metadata = subprocess.check_output(['otool', '-ov', loader], text=True)
        classes = set(re.findall(r'\bname\s+0x[0-9a-f]+\s+((?:CGX|WK26|STBridge)\w+)', metadata))
        assert classes == expected, (relative, classes)
        if name == 'STBridge':
            deps = subprocess.check_output(['otool', '-L', loader], text=True)
            assert './Substr/libsubstrate.dylib' in deps and '/usr/lib/libsubstrate.dylib' not in deps
print('WEBPORT_LOADERS_OK')
