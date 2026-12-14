"""Check both string tables and run the production schedule formatter in both languages."""
import ast
import collections
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[2]
resources = root / 'ios/localization/Resources'
output = Path(sys.argv[1]).resolve()
fmt = re.compile(r'%(?:\d+\$)?[-+0 #]*\d*(?:\.\d+)?(?:ll|hh|[lzhtqL])?[@diouxXfFeEgGaAcCsSp%]')
literal = re.compile(r'\b(CGXKitCountL|CGXCountL|CGXKitL|CGXL)\s*\(\s*@("(?:[^"\\]|\\.)*")\s*[,)]')
tables = {}
for name in ('Kit', 'Client'):
    langs = []
    for lang in ('en', 'ru'):
        path = resources / (lang + '.lproj') / (name + '.strings')
        keys = [node.text for node in ET.parse(path).findall('.//key')]
        duplicates = [k for k, n in collections.Counter(keys).items() if n > 1]
        assert not duplicates, (path, duplicates)
        table = plistlib.loads(path.read_bytes())
        for key, value in table.items():
            assert key and value.strip(), (path, key)
            assert fmt.findall(key) == fmt.findall(value), (path, key, value)
        langs.append(table)
    en, ru = langs
    assert en.keys() == ru.keys(), (name, en.keys() ^ ru.keys())
    tables[name] = en

for file in (root / 'ios').rglob('*'):
    if file.suffix not in ('.h', '.m', '.mm', '.inc') or '.theos' in file.parts:
        continue
    source = file.read_text()
    for match in literal.finditer(source):
        func, raw = match.groups()
        table = 'Kit' if 'Kit' in func else 'Client'
        key = ast.literal_eval(raw)
        keys = [key + ' (' + form + ')' for form in ('one', 'few', 'many', 'other')] if 'Count' in func else [key]
        for item in keys:
            assert item in tables[table], (file, source.count('\n', 0, match.start()) + 1, table, item)

output.mkdir(parents=True, exist_ok=True)
binary = output / 'probe'
subprocess.run(['xcrun', 'clang', '-fno-objc-arc', '-Wall', '-Werror', '-Wno-deprecated-declarations', '-framework', 'Foundation',
                'ios/chat/CGXStartupDiagnostics.m', 'ios/webport/CGXWebPortPreflight.m', 'ios/api/codex/CGXCodexAutomations.m', 'ios/chat/codex/CGXCodexSchedule.m',
                'tests/localization/replay.m', '-o', binary], cwd=root, check=True)
# Each production bootstrap exit must have a distinct on-screen diagnostic.
bootstrap = (root / 'ios/webport/CGXWebPortBootstrap.m').read_text()
issues = sorted(set(re.findall(r'Fail\(@"([a-z_]+)"\)', bootstrap)) | {'not_initialized'})
assert len(issues) >= 16
for lang in ('en', 'ru'):
    contents = output / (lang + '.app') / 'Contents'
    exe = contents / 'MacOS/probe'
    exe.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy(binary, exe)
    (contents / 'Info.plist').write_bytes(plistlib.dumps(dict(CFBundleExecutable='probe',
                                                            CFBundleDevelopmentRegion=lang)))
    shutil.copytree(resources / (lang + '.lproj'), contents / 'Resources' / (lang + '.lproj'), dirs_exist_ok=True)
    subprocess.run(['sandbox-exec', '-p', '(version 1)(allow default)(deny network*)', exe, lang, *issues], check=True)
print('LOCALIZATION_OK', {name: len(table) for name, table in tables.items()})
