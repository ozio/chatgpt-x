#!/usr/bin/env python3
"""Build ChatGPTX from a captured source tree; no network/install actions."""
import argparse, hashlib, importlib.util, json, os, plistlib, shutil, subprocess
from pathlib import Path
from archive_utils import deterministic_zip
import deps
R=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser(description=__doc__);p.add_argument('--output',type=Path,required=True);p.add_argument('--acceptance',action='store_true');p.add_argument('--webport-probe-bundled',action='store_true',help='temporary physical bundled-engine acceptance; final build uses system priority');p.add_argument('--webport-runtime',type=Path,default=deps.WEBPORT_RUNTIME);p.add_argument('--build-number',type=int,default=11);p.add_argument('--release',action='store_true',help='public release: no ChatUIState.json receipt, no probe or acceptance code');engines=p.add_mutually_exclusive_group();engines.add_argument('--engine-comparison',choices=['webport','yozora'],help='private, separately identified comparison build');engines.add_argument('--engine-app',choices=['webport','yozora'],help='full signed-out app for manual inspection of the login page');p.add_argument('--yozora-root',type=Path);p.add_argument('--yozora-link',type=Path,help='optional comparison-only Yozora archive link file');a=p.parse_args();O=a.output.resolve();assert not O.exists();O.mkdir(parents=True)
comparison=a.engine_comparison
engine=a.engine_app or comparison
yozora=engine=='yozora'
assert not (engine and (a.acceptance or a.webport_probe_bundled))
assert not (a.engine_app=='yozora' and not a.yozora_link), 'manual login requires the Yozora HTTP diagnostics archive'
assert bool(a.yozora_root)==yozora and (not a.yozora_link or yozora)
bundle='io.ozio.chatgptx'
if comparison:bundle+='.compare.'+comparison
if a.engine_app:bundle+='.engine.'+a.engine_app
engineRoot=a.yozora_root.resolve() if yozora else None
if yozora:
 assert subprocess.check_output(['git','-C',engineRoot,'rev-parse','HEAD'],text=True).strip()=='187552e019610d05d4bc2e9eca18f2f4920d50e3'
 engineLink=a.yozora_link.resolve() if a.yozora_link else engineRoot/'build/armv7/link.rsp'
 assert engineLink.is_file()
sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
# Every third-party input comes from `make deps` (scripts/deps.py) and must be unchanged.
deps.require('tools','mbedtls','sentinel','libssh2','voice','pocketsphinx',*([] if yozora else ['webport']))
resources=O/'sentinel-resources'
subprocess.run(['node',str(R/'support/sentinel-minimal/extract.mjs'),str(resources)],cwd=R,check=True)
provenance=json.loads((resources/'provenance.json').read_text())
assert sha(resources/'MinimalSentinelCore.js')==provenance['sourceSHA256']
project=R/'ios/standalone/chat-app';t=json.loads(deps.MBED_BUILD.read_text());mbed=deps.MBED_SOURCE;archive=Path(t['armv7Archive']['path']);roots=deps.ROOTS;assert sha(archive)==t['armv7Archive']['sha256'];assert sha(Path(t['config']))==t['configSHA256']
account_modules=('conversation-access', 'workspace-integrations', 'workspace-collections', 'account-controls', 'account-sessions', 'conversation-configuration')
sources=[Path(__file__).resolve(),R/'scripts/archive_utils.py',R/'support/sentinel-minimal/extract.mjs',*sorted((R/'ios/chat').rglob('*')),*sorted((R/'ios/localization').rglob('*')),*sorted((R/'ios/api').glob('*.[hm]')),*sorted((R/'ios/api/content').glob('*.[hm]')),*sorted((R/'ios/api/session').glob('*.[hm]')),*sorted((R/'ios/ui/generation').glob('*.[hm]')),*sorted((R/'ios/ui/messages').glob('*.[hm]')),*sorted(path for module in ('common', 'conversation-catalog', 'account', 'models', 'translation', 'settings', 'personalization') for path in (R/'ios/ui'/module).glob('*.[hm]')),*sorted((R/'ios/api/conversation-services').glob('*.[hm]')),R/'support/conversation-services/admission.json',*sorted((R/'ios/ui/conversation-interactions').glob('*.[hm]')),*sorted(f for d in ['conversation-access','workspace-integrations','work-handoff','workspace-collections','account-controls','account-sessions','conversation-configuration','account-features','voice-settings'] for f in (R/'ios/api'/d).glob('*.[hm]')),*[R/'support'/module/'contracts.json' for module in account_modules],R/'support/account-features/admission.json',*sorted(path for module in ('workspace-integrations','voice-settings','library','projects','tasks') for path in (R/'ios/ui'/module).glob('*.[hm]')),*sorted((R/'ios/ui/conversation-access').glob('*.[hm]')),*sorted((R/'ios/ui/account-sessions').glob('*.[hm]')),*sorted((R/'ios/ui/gpts').glob('*.[hm]')),*sorted((R/'ios/ui/account-privacy').glob('*.[hm]')),*sorted((R/'ios/ui').glob('*.[hm]')),R/'ios/ui/CGXGlyphData.inc',R/'ios/ui/CGXKit.mk',*sorted((R/'ios/ui/Resources').glob('*.png')),R/'ios/CGXAudio.h',R/'ios/CGXAudio.m',R/'ios/CGXFiles.h',R/'ios/CGXFiles.m',*sorted((R/'ios/auth').glob('CGXWeb*')),R/'ios/auth/CGXAuthEngine.h',R/'ios/CGXContent.h',R/'ios/CGXContent.m',R/'prototype-login/ORLHTTP.m',R/'prototype-login/ORLHTTP.h',R/'support/native-api/contracts.json',Path(t['config']),R/'ios/standalone/web-session-app/Resources/web-session-probe.js',*[f for f in project.glob('*')if f.is_file() and f.name!='.stamp'],*sorted((project/'Resources').rglob('*'))];sources += [R/p for p in ['tests/chat-models-device/PhoneFixture.m','tests/api/planned-generation/replay.m','tests/api/operation-controls/replay.m','tests/web-session/CoreFixture.m','tests/conversation-services-live/Policy.h','tests/conversation-services-live/Policy.m','tests/conversation-services-live/PhoneProbe.m','tests/conversation-media-device/Backend.h','tests/conversation-media-device/Backend.m','tests/conversation-media-device/PhoneFixture.m']] if a.acceptance else []
sources += [R/'tests/operation-controls-device/PhoneFixture.m',R/'tests/stock-production/PhoneCycle.m',R/'tests/voice-realtime-device/PhoneFixture.m',R/'tests/codex-ui/PhoneFixture.m',R/'tests/codex-pair/key-phone.m',R/'tests/codex-pair/phone-qr-fixtures.json'] if a.acceptance else []
sources += [*sorted((R/'ios/api/conversation-catalog').glob('*.[hm]')),R/'support/conversation-catalog/contracts.json',
            *sorted((R/'ios/api/personalization').glob('*.[hm]')),R/'support/personalization/contracts.json',
            *sorted((R/'ios/api/account-privacy').glob('*.[hm]')),R/'support/account-privacy/contracts.json',
            *sorted((R/'ios/api/conversation-tools').glob('*.[hm]')),R/'support/conversation-tools/contracts.json',
            *sorted((R/'ios/api/local-conversation').glob('*.[hm]')),R/'support/local-conversation/contracts.json',
            *sorted((R/'ios/api/media').glob('*.[hm]'))]
sources += [*sorted((R/'ios/api/projects').glob('*.[hm]')),R/'support/projects/conversation-contracts.json',
            *sorted((R/'ios/api/library').glob('*.[hm]')),R/'support/library/remote-file-contracts.json']
sources += [*sorted(path for module in ('images','composer','conversation-sharing') for path in (R/'ios/ui'/module).glob('*.[hm]'))]
sources += [*sorted((R/'ios/ui/dil').glob('*.[hm]'))] # visual answers: the DIL script interpreter (kit)
sources += [*sorted((R/'ios/ui/attachments').glob('*.[hm]')),*sorted((R/'ios/api/attachments').glob('*.[hm]')),*sorted((R/'ios/api/generation').glob('*.[hm]')),*sorted((R/'ios/api/models').glob('*.[hm]'))]
sources += [*sorted((R/'ios/api/transport').glob('*.[hm]')),*sorted((R/'ios/api/dictation').glob('*.[hm]')),*sorted((R/'ios/ui/dictation').glob('*.[hm]'))]
sources += [*sorted(path for module in ('chat-feature-extensions','composer','skills','images','read-aloud') for path in (R/'ios/api'/module).glob('*.[hm]')),*sorted(path for module in ('skills','codex') for path in (R/'ios/ui'/module).glob('*.[hm]')),*sorted((R/'ios/api/skill-autocomplete').glob('*.[hm]')),R/'support/skill-autocomplete/contracts.json']
sources += [R/'scripts/build-stock-preparation.mjs',*sorted((R/'support/stock-compat').glob('*'))]
sources += [*sorted((R/'ios/api/codex').glob('*.[hm]')),*sorted((R/'ios/api/codex/pair').glob('*.[hm]')),R/'ios/auth/CGXOAuthCrypto.h',R/'ios/auth/CGXOAuthCrypto.m',R/'support/codex/contracts.json']
sources += [*sorted((R/'ios/yozora').glob('*.[hm]'))]
sources += [*sorted((R/'ios/webport').glob('*.[chm]')),R/'scripts/webport-bundle.py',R/'support/webport-bundle/inputs.json',R/'support/webport-bundle/runtime.json']
sources += [*sorted(p for module in ('conversation-capabilities','device-conversation-media','conversation-content-actions','account-subscription','mail','writing','app-blocks') for p in (R/'ios/api'/module).iterdir() if p.suffix in ('.h','.m','.inc')),
            R/'support/conversation-content-actions/build-contracts.py']
sources += [R/'ios/api/codex/CGXCodexWorkspaceHost.inc',*[R/'support/codex'/name for name in ('workspace-host.py','workspace-operations.json','workspace-operation-coverage.json','collaboration-operations.json','project-and-automation-operations.json')],R/'support/codex/build-contracts.py']
sources += [p for k in ['group-conversations','shared-library','study-tools','account-governance','family-safety','extended-features','native-capabilities','workspace-context','device-integrations','video','content-tools','passkeys','offline-transcription'] for p in (R/'ios/api'/k).glob('*') if p.suffix in ['.h','.m','.inc']]
extended_feature_modules = ('group-conversations','shared-library','study-tools','account-governance','family-safety')
sources += [R/'support'/module/'contracts.json' for module in extended_feature_modules]
# Pinned offline recognizer: package only verified local build inputs, never fetch during app build.
asrBuild=deps.ASR_BUILD
asr=json.loads(asrBuild.read_text())
assert asr['tag']=='v5.0.4' and asr['commit']=='a9ec4b881de75771d8e6b8ded2823266589cbd5d'
asrArchive=Path(asr['archives']['armv7']);assert sha(asrArchive)==asr['archiveBinarySHA256']['armv7']
for path,h in asr['includeHeaderSHA256']['armv7'].items():assert sha(Path(path))==h,path
for path,h in asr['configurationHeaderSHA256']['armv7'].items():assert sha(Path(path))==h,path
for path,h in asr['effectiveSourceSHA256'].items():assert sha(Path(asr['sourceDirectory'])/path)==h,path
asrModel=Path(asr['modelDirectory']);asrResources={str(p.relative_to(asrModel)):sha(p)for p in asrModel.rglob('*')if p.is_file()}
assert json.loads((asrModel/'manifest.json').read_text())['files']==asr['modelSHA256']
for name,h in asr['modelSHA256'].items():assert asrResources[name]==h,name
sources += [R/'support/offline-transcription/build.py',asrBuild,asrBuild.with_name('portable.patch'),asrArchive,*map(Path,asr['includeHeaderSHA256']['armv7']),*map(Path,asr['configurationHeaderSHA256']['armv7']),*[Path(asr['sourceDirectory'])/'src'/name for name in asr['librarySources']],*asrModel.rglob('*')]
rtcBuild=deps.VOICE_BUILD
uses_legacy_realtime_abi=False
rtc=json.loads(rtcBuild.read_text());rtcArchive=Path(rtc['archive']);assert sha(rtcArchive)==rtc['archiveSHA256']
for path,h in {**rtc['sources'],**rtc.get('headers',{})}.items():
 assert sha(R/path)==h,'voice runtime input changed since `make deps`: '+path
sources += [*sorted((R/'ios/api/voice-realtime').glob('*.[hm]')),*sorted((R/'ios/voice').glob('*.[hmc]')),R/'support/voice-realtime/build.py',rtcBuild,rtcArchive,deps.VOICE_NOTICES,roots]
sources=sorted(set(x for x in sources if x.is_file()));before={str(x.relative_to(R)):sha(x)for x in sources}
for f in sources:
 dest=O/'source-snapshot'/f.relative_to(R);dest.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(f,dest)
# Compile exactly the captured inputs in a private build directory.
project=O/'source-snapshot/ios/standalone/chat-app'
ssh=json.loads(deps.SSH_BUILD.read_text());ssh_archive=Path(ssh['archives']['armv7']['path']);assert sha(ssh_archive)==ssh['archives']['armv7']['sha256']
env=dict(os.environ,CGX_CODEX_SSH_SOURCE=str(deps.SSH_SOURCE),CGX_CODEX_SSH_ARCHIVE=str(ssh_archive),THEOS=os.environ.get('THEOS',str(Path.home()/'theos')),CGX_API_MBED_SOURCE=str(mbed),CGX_API_MBED_ARCHIVE=str(archive),CGX_CHAT_ACCEPTANCE='1'if a.acceptance else'0',
         # Strings like __FILE__ name /build, not this checkout or output folder.
         ADDITIONAL_CFLAGS=' '.join([os.environ.get('ADDITIONAL_CFLAGS',''),'-ffile-prefix-map='+str(O/'source-snapshot')+'=/build','-ffile-prefix-map='+str(R)+'=/build']).strip())
env.update(CGX_REALTIME_ARCHIVE=str(O/'source-snapshot'/rtcArchive.relative_to(R)),
           CGX_LEGACY_REALTIME_ABI='1' if uses_legacy_realtime_abi else '0')
env.update(CGX_ASR_ARCHIVE=str(O/'source-snapshot'/asrArchive.relative_to(R)),CGX_ASR_INCLUDE_FLAGS=' '.join('-I'+str(O/'source-snapshot'/Path(flag[2:]).relative_to(R))for flag in asr['includeFlags']['armv7']))
env.update(CGX_ENGINE_COMPARISON='1' if comparison else '0',
           CGX_ENGINE_APP='1' if a.engine_app else '0',CGX_USE_YOZORA='1' if yozora else '0')
if a.engine_app:env['CGX_PERF_PROBE']='0'
if a.release:
 assert not(a.acceptance or comparison or a.engine_app or a.webport_probe_bundled),'--release builds only the ordinary app'
 env.update(CGX_RELEASE='1',CGX_PERF_PROBE='0')
if yozora:
 vendor=O/'source-snapshot/ios/yozora/vendor';vendor.mkdir()
 for name in ('YZSceneView.h','YZSceneView.m'):shutil.copyfile(engineRoot/'app'/name,vendor/name)
 env.update(CGX_USE_YOZORA='1',CGX_YOZORA_INCLUDE=str(engineRoot),CGX_YOZORA_LINK=str(engineLink))
with(O/'build.log').open('w')as log:
 result=subprocess.run(['gmake','clean','package','messages=yes'],cwd=project,env=env,stdout=log,stderr=subprocess.STDOUT)
(O/'build.exit').write_text(str(result.returncode)+'\n');assert result.returncode==0,'see '+str(O/'build.log')
runtime=a.webport_runtime.resolve();pin=json.loads((O/'source-snapshot/support/webport-bundle/runtime.json').read_text());assert sha(runtime/'Manifest.json')==pin['manifestSHA256'];manifest=json.loads((runtime/'Manifest.json').read_text());assert manifest['schema']==1 and manifest['inputSHA256']==pin['inputSHA256']==sha(O/'source-snapshot/support/webport-bundle/inputs.json')
for name,record in manifest['files'].items():assert sha(runtime/name)==record['sha256'],name
app=project/'.theos/_/Applications/ChatGPTX.app';info=plistlib.loads((app/'Info.plist').read_bytes());info['CFBundleVersion']=str(a.build_number);
if a.webport_probe_bundled:info['CGXWebPortProbeRequireBundled']=True
if comparison:
 info.update(CFBundleIdentifier=bundle,CFBundleDisplayName=('X Yozora' if yozora else 'X WebPort'),
             CFBundleURLTypes=[{'CFBundleURLName':bundle,'CFBundleURLSchemes':['cgx-'+comparison]}])
if a.engine_app:
 info.update(CFBundleIdentifier=bundle,CFBundleDisplayName=('CGX Yozora' if yozora else 'CGX WebPort'),
             CFBundleURLTypes=[{'CFBundleURLName':bundle,'CFBundleURLSchemes':['cgx-app-'+engine]}])
 info.pop('CFBundleDocumentTypes',None)
(app/'Info.plist').write_bytes(plistlib.dumps(info));assert info['CFBundleIdentifier']==bundle
if yozora:
 fonts=app/'YozoraFonts';fonts.mkdir()
 for name in ('Roboto-Regular.ttf','Roboto-Bold.ttf'):
  shutil.copyfile(engineRoot/'app/fonts'/name,fonts/name)
 shutil.copyfile(engineRoot/'app/ca-bundle.crt',app/'yozora-roots.pem')
else:shutil.copytree(runtime,app/'WebPort',symlinks=True)
for source,name in [(roots,'roots.pem'),(R/'support/native-api/contracts.json','contracts.json'),(R/'ios/chat/Resources/chat-web.js','chat-web.js'),(R/'ios/standalone/web-session-app/Resources/web-session-probe.js','web-session-probe.js'),(R/'ios/chat/Resources/Default.png','Default.png'),(R/'ios/chat/Resources/Default@2x.png','Default@2x.png'),(R/'ios/chat/Resources/Default-568h@2x.png','Default-568h@2x.png')]+[(R/'ios/chat/Resources'/n,n) for n in ['Default-Portrait~ipad.png','Default-Portrait@2x~ipad.png','Default-Landscape~ipad.png','Default-Landscape@2x~ipad.png']]:shutil.copyfile(source,app/name)
shutil.copyfile(resources/'MinimalSentinelCore.js',app/'MinimalSentinelCore.js')
subprocess.run(['node',str(R/'scripts/build-stock-preparation.mjs'),str(resources/'MinimalSentinelCore.js'),str(app/'StockPreparation'),str(roots)],cwd=R,check=True)
# Conversation service registry extensions and the admission tiers, from the captured snapshot (default-denied writes).
S=O/'source-snapshot'
shutil.copytree(S/asrModel.relative_to(R),app/'OfflineSpeechModel')
shutil.copyfile(S/'support/codex/contracts.json',app/'codex-contracts.json')
if a.acceptance:shutil.copyfile(S/'tests/codex-pair/phone-qr-fixtures.json',app/'codex-pair-qr-fixtures.json')
for module in account_modules:
 shutil.copyfile(S/'support'/module/'contracts.json',app/f'contracts-{module}.json')
for module in (*extended_feature_modules, 'skill-autocomplete'):
 shutil.copyfile(S/'support'/module/'contracts.json',app/f'contracts-{module}.json')
shutil.copyfile(S/'support/conversation-catalog/contracts.json',app/'contracts-conversation-catalog.json')
shutil.copyfile(S/'support/personalization/contracts.json',app/'contracts-personalization.json')
shutil.copyfile(S/'support/account-privacy/contracts.json',app/'contracts-account-privacy.json')
shutil.copyfile(S/'support/conversation-tools/contracts.json',app/'contracts-conversation-tools.json')
shutil.copyfile(S/'support/local-conversation/contracts.json',app/'contracts-local-conversation.json')
shutil.copyfile(S/'support/projects/conversation-contracts.json',app/'contracts-project-conversations.json')
shutil.copyfile(S/'support/library/remote-file-contracts.json',app/'contracts-remote-library.json')
shutil.copyfile(S/'support/conversation-services/admission.json',app/'conversation-services-admission.json')
shutil.copyfile(S/'support/account-features/admission.json',app/'account-features-admission.json')
shutil.copyfile(R/'ios/chat/Resources/sentinel-bridge.js',app/'sentinel-bridge.js')
for language in ['en','ru']:
 shutil.copytree(R/'ios/localization/Resources'/(language+'.lproj'),app/(language+'.lproj'),dirs_exist_ok=True)
(app/'Licenses').mkdir(exist_ok=True);shutil.copyfile(R/'LICENSE',app/'Licenses/Application.txt');shutil.copyfile(mbed/'LICENSE',app/'Licenses/MbedTLS.txt');shutil.copyfile(deps.VOICE_NOTICES,app/'Licenses/Realtime-Third-Party.txt');shutil.copyfile(S/'ios/chat/codex/qr/LICENSE',app/'Licenses/Quirc.txt');shutil.copyfile(deps.SSH_SOURCE/'COPYING',app/'Licenses/LibSSH2.txt');ent=O/'Entitlements.plist';ent.write_bytes(plistlib.dumps({'application-identifier':bundle}));subprocess.run(['ldid','-Hsha1','-S'+str(ent),app/'ChatGPTX'],check=True)
if yozora:
 shutil.copyfile(engineRoot/'LICENSE',app/'Licenses/Yozora.txt')
 shutil.copyfile(engineRoot/'app/LICENSE-Roboto.txt',app/'Licenses/Yozora-Roboto.txt')
# Prebuilt archives keep absolute build paths in assert messages. Replace each local checkout
# prefix with a neutral path of the same length, then re-sign exactly as Theos does.
import re
binary=app/'ChatGPTX';data=binary.read_bytes();home=re.escape(str(Path.home()).encode())
data=re.sub(home+rb'/[^\x00]*?/(?=\.artifacts/|ios/|support/|prototype-login/|tests/)',lambda m:b'/build'+b'/'*(len(m.group(0))-6),data)
data=data.replace(str(Path.home()).encode(),b'/build'+b'/'*(len(str(Path.home()))-6))
ents=subprocess.run(['ldid','-e',str(binary)],check=True,capture_output=True).stdout;assert b'application-identifier' in ents,'entitlements missing before re-sign';entfile=O/'entitlements.plist';entfile.write_bytes(ents)
binary.write_bytes(data);subprocess.run(['ldid','-S'+str(entfile),'-Hsha1',str(binary)],check=True,env=dict(os.environ,CODESIGN_ALLOCATE=os.environ.get('THEOS_LEGACY_PREFIX',str(Path.home()/'theos/toolchain/legacy'))+'/bin/arm-apple-darwin11-codesign_allocate'))
assert str(Path.home()).encode() not in binary.read_bytes(),'local path left in binary'
assert subprocess.run(['ldid','-e',str(binary)],check=True,capture_output=True).stdout==ents,'entitlements changed by re-sign'
spec=importlib.util.spec_from_file_location('macho',R/'scripts/macho_verify.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m);data=(app/'ChatGPTX').read_bytes();mach=m.macho(data);assert mach['architecture']=='armv7'and mach['minimum_ios']=='6.0'and mach['sdk']=='6.1'
public={'/System/Library/Frameworks/'+x+'.framework/'+x for x in ['EventKit','AssetsLibrary','CoreLocation','MessageUI','UIKit','Foundation','CoreFoundation','CoreGraphics','CoreText','Security','CFNetwork','AVFoundation','AudioToolbox','ImageIO','MediaPlayer','CoreVideo','CoreMedia']}|{'/usr/lib/libobjc.A.dylib','/usr/lib/libz.1.dylib','/usr/lib/libSystem.B.dylib'};assert set(mach['libraries'])<=public|({'/System/Library/Frameworks/QuartzCore.framework/QuartzCore'} if yozora else set())
for marker in [b'/PrivateFrameworks/',b'127.0.0.1:28447']:assert marker not in data
assert a.acceptance or all(m not in data for m in [b'voice_fixture_open',b'CGXVoiceDeviceFixtureOpen',b'CGXCodexLegacyECProbe',b'codex-pair-qr-fixtures',b'CGXCodexFixture',b'CodexFixtureBackend',b'ChatUIAcceptanceKey',b'ChatGPTXConversationMediaFixture',b'CGXConversationMediaFixtureBackend',b'conversation_media_fixture_open',b'CGXImagePreviewCopyResolverForFixture',b'ConversationReadShapeCapture',b'ConversationReadShapes.json',b'conversation_services_live_begin',b'ChatServerAcceptance.json',b'StockProductionCycle.json',b'CGXStockPreparationFixture'])
epoch=int(subprocess.check_output(['git','show','-s','--format=%ct','HEAD'],cwd=R,text=True).strip());files=[('Payload/ChatGPTX.app/'+f.relative_to(app).as_posix(),f.read_bytes(),0o755 if f.name=='ChatGPTX' or f.suffix=='.dylib' else 0o644)for f in sorted(app.rglob('*'))if f.is_file()];ipa=O/'ChatGPTX.ipa';ipa.write_bytes(deterministic_zip(files,epoch));assert all(sha(R/k)==v for k,v in before.items())
report={'schema':1,'bundleID':info['CFBundleIdentifier'],'bundleVersion':info['CFBundleVersion'],'acceptance':a.acceptance,'ipaSHA256':sha(ipa),'ipaBytes':ipa.stat().st_size,'appMacho':mach,'sourceFiles':before,'realtimeArchiveSHA256':sha(rtcArchive),'offlineASR':{'engine':'pocketsphinx-5.0.4','language':'en-US','resourceSHA256':asrResources,'archiveSHA256':sha(asrArchive),'commit':asr['commit'],'patches':asr['patches']},'codexSSHArchiveSHA256':sha(ssh_archive),'archiveSHA256':sha(archive),'rootsSHA256':sha(roots),'requiresMacBridge':False,'networkDuringBuild':False,'sentinelCoreSHA256':provenance['sourceSHA256'],'sentinelProvenance':provenance,'nativeSendSSE':True,'noAppleSystemComponentsBundled':True,'bundledThirdPartyEngine':'Yozora' if yozora else 'WebPort','webportRuntimeManifestSHA256':None if yozora else sha(runtime/'Manifest.json'),'webportRequireBundled':a.webport_probe_bundled,'webportRuntime':None if yozora else str(runtime),'engineComparison':comparison,'engineApp':a.engine_app,'yozoraLinkSHA256':sha(engineLink) if yozora else None};(O/'build.json').write_text(json.dumps(report,indent=2)+'\n');print(json.dumps({k:report[k]for k in ['bundleVersion','acceptance','ipaSHA256','ipaBytes']}))
