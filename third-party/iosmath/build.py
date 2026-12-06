#!/usr/bin/env python3
"""iosMath 0.9.4, the formula typesetter behind CGXMathFormula: a host and an SDK 6.1 armv7 archive.

Downloads the pinned release and checks its sources, licence and the Latin Modern Math
font against the pinned tree hash. iosMath declares iOS 6 support but its headers use
`@import`, which the iOS 6.1 SDK (no module maps) cannot serve; each `@import X;` line is
rewritten to `#import <X/X.h>`, collection type arguments
(NSArray<MTDisplay*>, which the 6.1 SDK's NSArray does not take) are removed with
the few dot-syntax uses that needed them (a cast or a message instead), and compat.h defines the later SDKs'
NS_ASSUME_NONNULL_BEGIN, NS_DESIGNATED_INITIALIZER and NS_UNAVAILABLE as empty. The sources compile with ARC (the
library requires it) into a static archive the MRC app links; the iOS 6 runtime has ARC.

Outputs: include/ (all headers, flat, and compat.h, which the kit imports first), libiosmath-armv7.a (parser and typesetter),
libiosmath-host.a (the parser alone, for offline tests), fonts/mathFonts.bundle (the
font and its math table, copied into the app) and build.json.
"""
from pathlib import Path
import hashlib, json, os, re, shutil, subprocess, sys

R = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(R / 'scripts'))
import deps

P = deps.pin('iosmath')
O = deps.IOSMATH_DIR
S = deps.IOSMATH_SOURCE
sha = deps.sha
FONT = ('latinmodern-math.otf', 'latinmodern-math.plist', 'GUST-FONT-LICENSE.txt', 'README-Latin-Modern-Math.txt')

if not S.is_dir():
    deps.extract_tar(deps.fetch(P['url'], P['sha256'], 'iosMath-' + P['version'] + '.tar.gz'), O, P['top'])
files = [p for p in sorted((S / 'iosMath').rglob('*')) if p.is_file()] + [S / 'LICENSE'] + [S / 'fonts' / n for n in FONT]
tree = {str(p.relative_to(S)): sha(p) for p in files}
digest = hashlib.sha256(json.dumps(tree, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
assert len(tree) == P['treeFiles'] and digest == P['treeSHA256'], 'iosMath source tree differs from the pin'

# The sources as compiled: flat, with @import lines rewritten.
src = O / 'src'
shutil.rmtree(src, ignore_errors=True); src.mkdir()
for p in (S / 'iosMath').rglob('*.[hm]'):
    text = p.read_text()
    text = re.sub(r'^@import (\w+);', r'#import <\1/\1.h>', text, flags=re.M)
    while True:  # NSArray<MTDisplay*>* → NSArray*: the 6.1 SDK's collections take no type arguments
        changed = re.sub(r'\b(NS(?:Mutable)?(?:Array|Dictionary|Set))\s*<[^<>]*>', r'\1', text)
        if changed == text: break
        text = changed
    # A few places used the element type for dot syntax; they get it back by a cast.
    for old, new in [('row[i] = row[i].finalized;', 'row[i] = [row[i] finalized];'),
                     ('cell.atoms[0].', '((MTMathAtom *)cell.atoms[0]).')]:
        text = text.replace(old, new)
    text = re.sub(r'([\w.]+\[\w+\])\.(shortValue|floatValue|integerValue|doubleValue|intValue|boolValue)\b', r'[\1 \2]', text)
    assert '@import' not in text, p
    (src / p.name).write_text(text)
include = O / 'include'
shutil.rmtree(include, ignore_errors=True); include.mkdir()
for p in src.glob('*.h'): shutil.copyfile(p, include / p.name)

bundle = O / 'fonts/mathFonts.bundle'
shutil.rmtree(bundle.parent, ignore_errors=True); bundle.mkdir(parents=True)
for n in FONT[:2]: shutil.copyfile(S / 'fonts' / n, bundle / n)
shutil.copyfile(S / 'fonts/GUST-FONT-LICENSE.txt', O / 'fonts/LatinModernMath-LICENSE.txt')

CLANG = Path(subprocess.check_output(['xcrun', '--find', 'clang'], text=True).strip())
HOSTSDK = subprocess.check_output(['xcrun', '--sdk', 'macosx', '--show-sdk-path'], text=True).strip()
SDK = deps.theos() / 'sdks/iPhoneOS6.1.sdk'
assert SDK.is_dir(), f'{SDK} is missing; run `make toolchain`'

prefix = ['-ffile-prefix-map=' + str(R) + '=/build', '-ffile-prefix-map=' + str(O) + '=/iosmath']
(include / 'compat.h').write_text('// Macros of later SDKs that iosMath uses; empty on the iOS 6.1 SDK.\n#import <Foundation/Foundation.h>\n'
    + ''.join(f'#ifndef {m}\n#define {m}\n#endif\n' for m in ('NS_ASSUME_NONNULL_BEGIN', 'NS_ASSUME_NONNULL_END', 'NS_DESIGNATED_INITIALIZER', 'NS_UNAVAILABLE')))
common = ['-fobjc-arc', '-include', str(include / 'compat.h'), '-Os', '-fno-modules', '-I', str(src), '-Wno-deprecated-declarations', '-Wno-nullability-completeness', *prefix]
hostflags = ['-isysroot', HOSTSDK, '-mmacosx-version-min=10.13', *common]
armflags = ['-arch', 'armv7', '-isysroot', str(SDK), '-miphoneos-version-min=6.0',
            '-Wno-unused-command-line-argument', '-resource-dir', str(CLANG.parent.parent / 'lib/swift/clang'), *common]
# The typesetter on the phone; the parser alone (Foundation and Core Graphics) on the host.
LIB = ['MTMathAtomFactory', 'MTMathList', 'MTMathListBuilder', 'MTMathListIndex', 'MTUnicode']
RENDER = ['MTFont', 'MTFontManager', 'MTMathListDisplay', 'MTFontMathTable', 'MTTypesetter']
env = dict(os.environ, ZERO_AR_DATE='1')


def run(args):
    p = subprocess.run(list(map(str, args)), capture_output=True, text=True, env=env)
    if p.returncode:
        raise SystemExit('Command failed: ' + ' '.join(map(str, args)) + '\n' + p.stderr[-8000:])
    return p.stdout


receipt = {'schema': 1, 'version': P['version'], 'sourceTreeSHA256': digest, 'include': str(include),
           'fontBundle': str(bundle), 'fontLicense': str(O / 'fonts/LatinModernMath-LICENSE.txt'), 'license': str(S / 'LICENSE'),
           'clang': str(CLANG), 'clangVersion': run([CLANG, '--version']).splitlines()[0]}
for label, flags, names in [('host', hostflags, LIB), ('armv7', armflags, LIB + RENDER)]:
    objects = O / (label + '-objects')
    shutil.rmtree(objects, ignore_errors=True); objects.mkdir()
    built = []
    for name in names:
        obj = objects / (name + '.o')
        run([CLANG, *flags, '-c', src / (name + '.m'), '-o', obj])
        built.append(obj)
    archive = O / ('libiosmath-' + label + '.a')
    temporary = archive.with_name(archive.name + '.tmp')
    temporary.unlink(missing_ok=True)
    run(['xcrun', 'ar', 'rcs', temporary, *built])
    os.replace(temporary, archive)
    receipt[label + 'Archive'] = {'path': str(archive), 'sha256': sha(archive)}
    print(label, archive.name, receipt[label + 'Archive']['sha256'], flush=True)

(O / 'build.json').write_text(json.dumps(receipt, indent=2) + '\n')
print('IOSMATH_BUILT')
