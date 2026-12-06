#!/usr/bin/env python3
"""Build the offline kit gallery (ChatGPTXKit, io.ozio.chatgptx.kit) into an IPA.

Theos leaves objects next to the sources, so the build runs in a scratch copy of
ios/ under .artifacts/gallery/. The IPA gets the English and Russian Kit.strings.
Prints the IPA path. Install and open pages with: make gallery-open PAGE=Form
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

R = Path(__file__).resolve().parents[1]
OUT = R / '.artifacts/gallery'


def build(output=None):
    out = Path(output) if output else OUT / 'latest'
    if out.exists():
        shutil.rmtree(out)
    src = out / 'src'
    shutil.copytree(R / 'ios', src, ignore=shutil.ignore_patterns('.theos', '*.o', '.stamp', 'packages'))
    project = src / 'ui/gallery-app'
    sys.path.insert(0, str(R / 'scripts'))
    import deps
    deps.require('md4c', 'iosmath', 'merman')
    md4c = json.loads(deps.MD4C_BUILD.read_text())
    iosmath = json.loads(deps.IOSMATH_BUILD.read_text())
    env = dict(os.environ, THEOS=os.environ.get('THEOS', str(Path.home() / 'theos')),
               CGX_MD4C_INCLUDE=md4c['include'], CGX_MD4C_ARCHIVE=md4c['armv7Archive']['path'],
               CGX_IOSMATH_INCLUDE=iosmath['include'], CGX_IOSMATH_ARCHIVE=iosmath['armv7Archive']['path'],
               CGX_MERMAN_ARCHIVE=str(deps.MERMAN_ARCHIVE), CGX_MERMAN_COMPAT=str(deps.MERMAN_COMPAT))
    with (out / 'build.log').open('w') as log:
        result = subprocess.run(['gmake', 'clean', 'stage', 'messages=yes'], cwd=project, env=env,
                                stdout=log, stderr=subprocess.STDOUT)
    if result.returncode:
        sys.exit('Gallery build failed: ' + str(out / 'build.log'))
    app = project / '.theos/_/Applications/ChatGPTXKit.app'
    if not (app / 'ChatGPTXKit').is_file():
        sys.exit('Gallery app missing after build: ' + str(out / 'build.log'))
    shutil.copytree(iosmath['fontBundle'], app / 'mathFonts.bundle')
    shutil.copytree(deps.MERMAN_NOTICES, app / 'Licenses/Merman')
    shutil.copyfile(R / 'tests/merman-ios6/families.json', app / 'MermaidFixtures.json')
    for lang in ['en', 'ru']:
        target = app / (lang + '.lproj')
        target.mkdir(exist_ok=True)
        shutil.copyfile(R / 'ios/localization/Resources' / (lang + '.lproj') / 'Kit.strings', target / 'Kit.strings')
    ipa = out / 'ChatGPTXKit.ipa'
    with zipfile.ZipFile(ipa, 'w', zipfile.ZIP_DEFLATED) as z:
        for path in sorted(app.rglob('*')):
            info = zipfile.ZipInfo('Payload/ChatGPTXKit.app/' + str(path.relative_to(app)) + ('/' if path.is_dir() else ''))
            info.date_time = (1980, 1, 1, 0, 0, 0)
            if path.is_dir():
                info.external_attr = (0o40755 << 16) | 0x10
                z.writestr(info, b'')
            else:
                info.external_attr = ((0o100755 if os.access(path, os.X_OK) else 0o100644) << 16)
                info.compress_type = zipfile.ZIP_DEFLATED
                z.writestr(info, path.read_bytes())
    return ipa


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--output', type=Path, help='build folder (default .artifacts/gallery/latest)')
    a = p.parse_args()
    ipa = build(a.output)
    print(json.dumps({'ipa': str(ipa), 'bytes': ipa.stat().st_size}))


if __name__ == '__main__':
    main()
