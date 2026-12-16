#!/usr/bin/env python3
"""Theos build → local USB/SSH IPA update → installed bytes and app receipt.
No remote Mac. Private configuration: .private/phone.json.
"""
import argparse,contextlib,fcntl,hashlib,json,os,plistlib,re,shlex,shutil,subprocess,sys,time,uuid
from pathlib import Path
from installation_proxy import Proxy
import phone_setup,phone_touch
R=Path(__file__).resolve().parents[1]
BUNDLE='io.ozio.chatgptx'
GALLERY='io.ozio.chatgptx.kit'
SUPPORTED_DEVICES=[
 {'ProductType':'iPhone5,2','ProductVersion':'6.1.4','BuildVersion':'10B350'},
 {'ProductType':'iPad2,5','ProductVersion':'6.1.3','BuildVersion':'10B329'},
]
IDENTITY_KEYS=('ProductType','ProductVersion','BuildVersion')
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()

def png_dimensions(path):
 header=Path(path).read_bytes()[:24]
 if len(header)<24 or header[:8]!=b'\x89PNG\r\n\x1a\n' or header[12:16]!=b'IHDR':raise RuntimeError('Invalid PNG screenshot')
 return int.from_bytes(header[16:20],'big'),int.from_bytes(header[20:24],'big')

def private_json(path,value):
 path=Path(path);path.parent.mkdir(parents=True,exist_ok=True,mode=0o700)
 tmp=path.with_name('.'+path.name+'.'+uuid.uuid4().hex)
 fd=os.open(tmp,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
 with os.fdopen(fd,'w') as f:json.dump(value,f,ensure_ascii=False,indent=2);f.write('\n');f.flush();os.fsync(f.fileno())
 os.replace(tmp,path)

def require_current(package,fresh=True,allow_acceptance=False):
 package=Path(package).resolve();d=json.loads((package/'build.json').read_text())
 if d['bundleID']!=BUNDLE or (d['acceptance'] and not allow_acceptance) or sha(package/'ChatGPTX.ipa')!=d['ipaSHA256']:raise RuntimeError('Not a verified ordinary ChatGPTX package (acceptance requires an explicit flag)')
 changed=[p for p,h in d['sourceFiles'].items() if not (R/p).is_file() or sha(R/p)!=h]
 if changed and fresh:raise RuntimeError('Package is stale; rebuild current source: '+', '.join(changed))
 return d

def planned_stop_marker(data,build):
 # Only a foreground v2 record from this build. A fatal trailer, a partial
 # write or an earlier failed launch must survive a developer restart.
 if not 12<=len(data)<=512 or data[:5]!=b'CGX\x02\x01' or not 5<=data[5]<=9 or data[6]>1:return False
 checksum=0x53
 for value in data[:9]:checksum^=value
 if checksum!=data[9]:return False
 try:info=json.loads(data[10:].decode('utf-8'))
 except (ValueError,RecursionError):return False
 return isinstance(info,dict) and str(info.get('version','')).endswith(' ('+str(build)+')')

def data_container(app):
 # iOS 8 split the read-only app bundle from its writable sandbox.
 root=r'(?:/private)?/var/mobile/'
 guid=r'[A-Fa-f0-9]{8}(?:-[A-Fa-f0-9]{4}){3}-[A-Fa-f0-9]{12}'
 path=(app or {}).get('Path') or ''
 if re.fullmatch(root+'Applications/'+guid+r'/ChatGPTX\.app',path):
  return path.removesuffix('/ChatGPTX.app')
 data=(app or {}).get('Container') or ''
 # iOS 9 moved bundles out of mobile. The data root stays the same.
 bundle_root=r'(?:/private)?/var/(?:mobile/Containers|containers)/Bundle/Application/'
 if (re.fullmatch(bundle_root+guid+r'/ChatGPTX\.app',path)
     and re.fullmatch(root+'Containers/Data/Application/'+guid,data)):
  return data
 raise RuntimeError('Invalid ChatGPT X bundle or data container')

def resolve_profile(args):
 # --profile, then --device NAME, then the one set-up device that is connected, then .private/phone.json.
 if args.profile:return args.profile
 if args.device:
  p=phone_setup.DEVICES/(args.device+'.json')
  if not p.exists():raise RuntimeError('No device profile '+args.device+'; run make phone-setup')
  return p
 connected=set(subprocess.check_output(['idevice_id','-l'],text=True).split())
 mine=[p for p in sorted(phone_setup.DEVICES.glob('*.json')) if json.loads(p.read_text()).get('udid') in connected]
 if len(mine)>1:
  # A restored phone keeps its UDID but may have a different SSH key per firmware.
  live=dict(phone_setup.connected_devices())
  def matches(path):
   profile=json.loads(path.read_text())
   return profile.get('identity') and profile['identity']==live.get(profile['udid'])
  mine=[p for p in mine if matches(p)]
  if not mine:raise RuntimeError('No saved profile matches the connected OS build; run make phone-setup')
  if len(mine)>1:raise RuntimeError('Several matching profiles are connected; pass DEVICE=name')
 if mine:return mine[0]
 legacy=R/'.private/phone.json'
 if legacy.exists():return legacy
 raise RuntimeError('No device profile; connect the device and run make phone-setup')

def local_profile(profile):
 d=json.loads(Path(profile).read_text())
 if not re.fullmatch(r'[A-Za-z0-9_.-]+',d['host']):raise RuntimeError('Invalid SSH alias')
 p=subprocess.run(['ssh','-G','-F',d['sshConfig'],d['host']],capture_output=True,text=True,check=True)
 settings=dict(line.split(' ',1) for line in p.stdout.splitlines() if ' ' in line)
 if settings.get('hostname') not in ['127.0.0.1','localhost','::1']:raise RuntimeError('Only local USB loopback SSH is allowed')
 if settings.get('proxyjump','none')!='none' or settings.get('proxycommand','none')!='none':raise RuntimeError('SSH must not proxy through another host')
 if settings.get('stricthostkeychecking') not in ['true','yes']:raise RuntimeError('SSH host verification must be strict')
 return d

def device_identity(requested=None,profile=None):
 # A profile from make phone-setup names its device; older profiles use SUPPORTED_DEVICES.
 bound=(profile or {}).get('udid');requested=requested or bound
 if bound and requested!=bound:raise RuntimeError('--udid does not match the profile device')
 devices=dict.fromkeys(subprocess.check_output(['idevice_id','-l'],text=True).split());found=[]
 for u in devices:
  if requested and u!=requested:continue
  d={k:subprocess.check_output(['ideviceinfo','-u',u,'-k',k],text=True).strip() for k in IDENTITY_KEYS}
  if (d==profile.get('identity')) if bound else (d in SUPPORTED_DEVICES):found.append((u,d))
 if bound and len(found)!=1:raise RuntimeError('The profile device ('+profile['identity']['ProductType']+' iOS '+profile['identity']['ProductVersion']+') is not connected over USB, or its iOS changed (run make phone-setup)')
 if len(found)!=1:raise RuntimeError('Connect exactly one supported device (iPhone5,2/6.1.4 or iPad2,5/6.1.3) over USB (use --udid if multiple are connected)')
 return found[0]

def build_helper(output):
 o=Path(output);o.mkdir(parents=True,exist_ok=False)
 for p in (R/'ios/phone-tools').iterdir():
  if p.is_file():shutil.copyfile(p,o/p.name)
 with (o/'build.log').open('w') as f:p=subprocess.run(['gmake','clean','all','messages=yes'],cwd=o,env=dict(os.environ,THEOS=os.environ.get('THEOS',str(Path.home()/'theos'))),stdout=f,stderr=subprocess.STDOUT)
 (o/'build.exit').write_text(str(p.returncode)+'\n')
 if p.returncode:raise RuntimeError('Theos phone helper build failed: '+str(o/'build.log'))
 binary=o/'.theos/obj/CGXPhoneCheck'
 if not binary.is_file():raise RuntimeError('Theos helper missing')
 return binary

def next_build():
 # A fresh clone must also build above the last public version.
 numbers=[int(plistlib.loads((R/'ios/app/Resources/Info.plist').read_bytes())['CFBundleVersion'])]
 for p in (R/'.artifacts').glob('*/**/ChatGPTX.app/Info.plist'):
  try:numbers.append(int(plistlib.loads(p.read_bytes())['CFBundleVersion']))
  except (ValueError,KeyError,plistlib.InvalidFileException):pass
 return max(numbers,default=0)+1

def build(output=None):
 n=next_build();builds=R/'.artifacts/phone-theos-20261110'
 # A leftover folder without a readable ChatGPTX.app (failed or foreign build) still owns its number.
 while not output and (builds/('ordinary'+str(n))).exists():n+=1
 o=Path(output).resolve() if output else builds/('ordinary'+str(n))
 subprocess.run([sys.executable,str(R/'scripts/build-chat.py'),'--output',str(o),'--build-number',str(n)],cwd=R,check=True)
 require_current(o);private_json(R/'.private/phone-latest-build.json',{'package':str(o)})
 return o

class Phone:
 def __init__(self,args,output):
  self.args=args;self.profile=local_profile(args.profile);self.udid,self.identity=device_identity(args.udid,self.profile)
  if self.profile.get('port'):phone_setup.ensure_tunnel(self.udid,int(self.profile['port']),Path(self.profile['sshConfig']).parent)
  self.output=Path(output).resolve();self.output.mkdir(parents=True,exist_ok=True,mode=0o700)
  self.env=dict(os.environ)
  if self.profile.get('askpass'):self.env.update(SSH_ASKPASS=self.profile['askpass'],SSH_ASKPASS_REQUIRE='force',DISPLAY='chatgptx-theos')
  self.ssh=['ssh','-F',self.profile['sshConfig'],'-o','StrictHostKeyChecking=yes',self.profile['host']]
  self.scp=['scp','-O','-F',self.profile['sshConfig'],'-o','StrictHostKeyChecking=yes']
  self.stage='/var/tmp/chatgptx-theos-'+uuid.uuid4().hex
  self.receipt={'schema':1,'bundleID':BUNDLE,'udid':self.udid,'identity':self.identity,'stage':self.stage,'state':'prepared','deviceRoute':'local-usb-ssh','accountGenerations':0}
 def save(self,state):self.receipt['state']=state;private_json(self.output/'deployment.json',self.receipt)
 def remote(self,argv,timeout=30):
  p=subprocess.run([*self.ssh,shlex.join(argv)],env=self.env,stdin=subprocess.DEVNULL,capture_output=True,text=True,timeout=timeout)
  if p.returncode:raise RuntimeError('Direct USB SSH failed (exit '+str(p.returncode)+')')
  return p.stdout
 def copy(self,source,target,recursive=False):
  subprocess.run([*self.scp,*(['-r']if recursive else[]),str(source),str(target)],env=self.env,stdin=subprocess.DEVNULL,capture_output=True,check=True,timeout=90)
 def helper(self,*argv):return json.loads(self.remote([self.stage+'/check',*argv]))
 def apps(self):
  with Proxy(self.udid) as p:return p.apps()
 def own(self):
  a=self.apps().get(BUNDLE)
  data_container(a)
  return a
 @contextlib.contextmanager
 def connection(self):
  # Honor the per-device writer lock used by existing direct tooling; no daemon.
  lockdir=Path.home()/'.config/chatgpt-x/locks';lockdir.mkdir(parents=True,exist_ok=True,mode=0o700)
  fence=Path.home()/'.config/chatgpt-x/supervisor/fences'/(hashlib.sha256(self.udid.encode()).hexdigest()+'.json')
  if fence.exists():raise RuntimeError('An existing device operation is unresolved; inspect its checkpoint')
  with (lockdir/(hashlib.sha256(self.udid.encode()).hexdigest()+'.lock')).open('a') as lock:
   fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
   if self.remote(['uname','-m']).strip()!=self.identity['ProductType']:raise RuntimeError('SSH device differs from selected USB hardware')
   self.remote(['mkdir','-m','700',self.stage]);self.save('connected')
   try:
    h=build_helper(self.output/'helper-build');self.copy(h,self.profile['host']+':'+self.stage+'/check');self.remote(['chmod','700',self.stage+'/check'])
    actual=self.helper('identity')
    if actual.get('udid')!=self.udid.lower() or any(actual.get(k)!=v for k,v in self.identity.items()):raise RuntimeError('USB and SSH device identities differ')
    yield self
   finally:
    self.remote(['rm','-rf','--',self.stage]);self.receipt['stageRemoved']=True
    private_json(self.output/'deployment.json',self.receipt)
 def app_state(self,app):
  p=data_container(app)+'/Documents/ChatUIState.json'
  return json.loads(self.remote(['cat',p]))
 def capture_window(self,action=None):
  # Window pixels exclude system UI and cannot authorize device taps.
  tmp=data_container(self.own())+'/tmp/'
  nonce=uuid.uuid4().hex
  request=tmp+'CGXWindow.request'
  result=tmp+'CGXWindow-'+nonce+('.result' if action else '.png')
  payload=shlex.quote(nonce+(' '+action if action else ''))
  target=self.output/'window.png'
  self.remote(['su','mobile','-c',f'set -C; umask 077; printf %s {payload} > {request}'])
  try:
   if not self.helper('window')['posted']:raise RuntimeError('Window request failed')
   for _ in range(12):
    if self.remote(['sh','-c',f'if test -f {result} && ! test -L {result}; then echo ready; fi']).strip():
     if action:return self.remote(['cat',result]).strip()
     self.copy(self.profile['host']+':'+result,target)
     png_dimensions(target)
     self.receipt['windowObservation']={'at':time.time(),'nonce':nonce,'sha256':sha(target),'used':False}
     return target
    time.sleep(.25)
   raise RuntimeError('Window unavailable. Open an ordinary development build in the foreground.')
  finally:
   self.remote(['rm','-f',request,result])
 def window_action(self,observation,op,x,y,to_x=None,to_y=None):
  if not observation or op not in ('tap','scroll','sample'):raise RuntimeError('Expected a window observation and action')
  path=Path(observation)
  old=json.loads(path.read_text())
  shot=old.get('windowObservation',{})
  source=path.parent/'window.png'
  if (old.get('udid')!=self.udid or shot.get('used',True) or not 0<=time.time()-shot.get('at',0)<=30
      or not re.fullmatch('[0-9a-f]{32}',shot.get('nonce','')) or sha(source)!=shot['sha256']):
   raise RuntimeError('A fresh unused window observation is required')
  width,height=png_dimensions(source)
  coords=[x,y]+([to_x,to_y] if op=='scroll' else [])
  if any(type(c)!=int or not 0<=c<(width,height)[i%2] for i,c in enumerate(coords)):raise RuntimeError('Invalid window coordinates')
  pending=R/'.private/phone-active-input.json'
  if pending.exists():raise RuntimeError('Prior input outcome is unresolved')
  shot['used']=True;private_json(path,old)
  self.receipt.update(inputOperation=op,inputCoordinates=coords,inputBundle=BUNDLE)
  self.save('window-input-dispatched')
  private_json(pending,{'checkpoint':str(self.output/'deployment.json')})
  outcome=self.capture_window(' '.join([shot['nonce'],op,*map(str,coords)]))
  if outcome not in ('ok','stale','unsupported'):raise RuntimeError('Unknown input outcome')
  self.receipt['inputResult']=outcome;self.save('window-input-returned');pending.unlink()
  if outcome!='ok':raise RuntimeError('Window action refused: '+outcome)
  time.sleep(.6)
  image=self.capture_window()
  self.save('window-verified')
  return {'action':op,'window':str(image)}
 def capture(self,name='screen.png'):
  target=self.stage+'/screen.png';v=self.helper('screenshot',target)
  if not v.get('saved'):raise RuntimeError('Native screenshot failed')
  self.copy(self.profile['host']+':'+target,self.output/name);self.receipt['lastScreenshot']={'at':time.time(),'file':str(self.output/name),'sha256':sha(self.output/name),'used':False,'frontmostBundle':self.helper('state')['frontmostBundle']};return self.output/name
 def tap(self,observation,x,y):
  if x is None or y is None:raise RuntimeError('Tap coordinates are required')
  frames=[{'t':round(i*.08/3,4),'contacts':[{'id':1,'phase':'down'if i==0 else'up'if i==3 else'move','x':x,'y':y}]}for i in range(4)]
  return self.touch(observation,frames,[x,y])
 def swipe(self,observation,x,y,to_x,to_y):
  if any(v is None for v in [x,y,to_x,to_y]) or not 80<=((to_x-x)**2+(to_y-y)**2)**.5<=850:raise RuntimeError('Swipe requires observed endpoints 80–850 pixels apart')
  frames=[{'t':round(i*.5/8,4),'contacts':[{'id':1,'phase':'down'if i==0 else'up'if i==8 else'move','x':round(x+(to_x-x)*i/8),'y':round(y+(to_y-y)*i/8)}]}for i in range(9)]
  return self.touch(observation,frames,[[x,y],[to_x,to_y]])
 def longpress(self,observation,x,y):
  if x is None or y is None:raise RuntimeError('Long-press coordinates are required')
  frames=[{'t':t,'contacts':[{'id':1,'phase':'down' if i==0 else 'up' if i==4 else 'move','x':x,'y':y}]}for i,t in enumerate([0,.1,.4,.7,.85])]
  return self.touch(observation,frames,[x,y])
 def touch(self,observation,frames,coordinates):
  oldpath=Path(observation);old=json.loads(oldpath.read_text());shot=old.get('lastScreenshot',{})
  if old.get('udid')!=self.udid or shot.get('used') or not 0<=time.time()-shot.get('at',0)<=30:raise RuntimeError('A fresh unused screenshot observation is required')
  width,height=png_dimensions(shot['file'])
  if sha(shot['file'])!=shot['sha256'] or any(not(0<=c['x']<width and 0<=c['y']<height) for f in frames for c in f['contacts']):raise RuntimeError('Screenshot/coordinates invalid')
  target=getattr(getattr(self,'args',None),'foreground_bundle',None)or BUNDLE
  if target not in [BUNDLE,'com.apple.mobilesafari','com.apple.mobilemail','com.apple.mobileslideshow']:raise RuntimeError('Unsupported foreground bundle')
  if self.helper('state')['frontmostBundle']!=target or (target!=BUNDLE and shot.get('frontmostBundle')!=target):raise RuntimeError('Observed app must still be foreground')
  pending=R/'.private/phone-active-input.json'
  if pending.exists():raise RuntimeError('Prior input outcome is unresolved; inspect its original checkpoint')
  shot['used']=True;private_json(oldpath,old)
  self.receipt['inputDispatched']=True;self.receipt['inputCoordinates']=coordinates;self.receipt['inputBundle']=target;self.save('input-dispatched');private_json(pending,{'checkpoint':str(self.output/'deployment.json')})
  helper=self.profile.get('touchHelper',phone_touch.CLIENT)
  if phone_touch.uses_fractions(helper):frames=phone_touch.to_fractions(frames,width,height)
  result=phone_touch.play(self,helper,target,frames)
  if not result.get('ok'):raise RuntimeError('HID input refused; inspect original checkpoint')
  self.receipt['inputResult']=result;pending.unlink();time.sleep(.4);self.capture();self.save('input-returned')
  return {'inputResult':result,'screenshot':str(self.output/'screen.png')}
 def verify_files(self,app,package,meta):
  import zipfile
  with zipfile.ZipFile(Path(package)/'ChatGPTX.ipa') as z:
   names=['ChatGPTX','Info.plist','contracts.json','Default.png','Default@2x.png','Default-568h@2x.png','Icon.png','Icon@2x.png']
   # The executable and its conversation/account contract resources are one
   # composition. Keep older ordinary packages checkable, but refuse a partial
   # new composition and verify every installed registry against this IPA.
   extensions=[]
   app_prefix='Payload/ChatGPTX.app/'
   packaged={name[len(app_prefix):] for name in z.namelist() if name.startswith(app_prefix)}
   for name,legacy in [('contracts-conversation-access.json','contracts-6a.json'),
                       ('contracts-account-sessions.json','contracts-6e.json'),
                       ('contracts-workspace-integrations.json','contracts-6b.json'),
                       ('contracts-workspace-collections.json','contracts-6c.json'),
                       ('contracts-account-controls.json','contracts-6d.json'),
                       ('contracts-conversation-configuration.json','contracts-6f.json'),
                       ('account-features-admission.json','priority6-admission.json'),
                       ('conversation-services-admission.json','priority7-admission.json'),
                       ('contracts-conversation-catalog.json','contracts-7.json'),
                       ('contracts-personalization.json','contracts-7b.json'),
                       ('contracts-account-privacy.json','contracts-7e.json'),
                       ('contracts-conversation-tools.json','contracts-7f.json'),
                       ('contracts-local-conversation.json','contracts-7g.json'),
                       ('contracts-project-conversations.json','contracts-7d.json'),
                       ('contracts-remote-library.json','contracts-7c.json')]:
    if name in packaged and legacy in packaged:raise RuntimeError('Multiple versions of the same contract in package: '+name)
    extensions.append(legacy if legacy in packaged else name)
   present=set(extensions).intersection(packaged)
   if present and present!=set(extensions):raise RuntimeError('Incomplete conversation or account contracts in package')
   names+=sorted(present)
   if meta.get('extensionContracts') or meta.get('offlineASR'):
    for module, *previous in (('chat-interactions','group-conversations','5a'),('shared-library','5b'),('study-tools','5c'),
                             ('account-governance','5d'),('family-safety','5e'),('skill-autocomplete','4b')):
     candidates = [f'contracts-{value}.json' for value in (module, *previous)]
     available = [name for name in candidates if name in packaged]
     if len(available) != 1:raise RuntimeError('Invalid extension contract resources: '+module)
     names.extend(available)
   if meta.get('offlineASR'):  # Older packages only
    model_paths = ('OfflineSpeechModel', 'Rev5ASRModel')
    model_roots = [root for root in model_paths if f'{root}/manifest.json' in packaged]
    if len(model_roots) != 1:raise RuntimeError('Invalid offline speech model resources')
    for name,h in meta['offlineASR']['resourceSHA256'].items():
     path=model_roots[0]+'/'+name
     if hashlib.sha256(z.read('Payload/ChatGPTX.app/'+path)).hexdigest()!=h:raise RuntimeError('Offline ASR package resource differs: '+name)
     names.append(path)
   if 'Payload/ChatGPTX.app/codex-contracts.json' in z.namelist():names.append('codex-contracts.json')
   stock=[n.removeprefix('Payload/ChatGPTX.app/') for n in z.namelist() if n.startswith('Payload/ChatGPTX.app/StockPreparation/') and not n.endswith('/')]
   if stock:
    manifest=json.loads(z.read('Payload/ChatGPTX.app/StockPreparation/Manifest.json'))
    required={'StockCompatibility.js','SentinelCore.js','SentinelBridge.js','DocumentCheck.js','DocumentMIME.js','LegacyCrypto.js','compat-fixtures.js'}
    if set(manifest['files'])!=required or manifest['rootsSHA256']!=hashlib.sha256(z.read('Payload/ChatGPTX.app/roots.pem')).hexdigest():raise RuntimeError('Incomplete stock preparation provenance')
    for name,h in manifest['files'].items():
     if hashlib.sha256(z.read('Payload/ChatGPTX.app/StockPreparation/'+name)).hexdigest()!=h:raise RuntimeError('Stock resource provenance differs')
    names+=sorted(stock)
   if meta.get('bundledThirdPartyEngine')=='WebPort':
    manifest_data=z.read('Payload/ChatGPTX.app/WebPort/Manifest.json')
    if hashlib.sha256(manifest_data).hexdigest()!=meta['webportRuntimeManifestSHA256']:raise RuntimeError('WebPort manifest differs')
    manifest=json.loads(manifest_data)
    for name,record in manifest['files'].items():
     if hashlib.sha256(z.read('Payload/ChatGPTX.app/WebPort/'+name)).hexdigest()!=record['sha256']:raise RuntimeError('WebPort package bytes differ: '+name)
    names+=['WebPort/Manifest.json']+['WebPort/'+n for n,r in manifest['files'].items() if r.get('macho')]
   proofs={}
   for name in names:
    expected=hashlib.sha256(z.read('Payload/ChatGPTX.app/'+name)).hexdigest();actual=self.helper('hash',app['Path']+'/'+name)['sha256']
    if actual!=expected:raise RuntimeError('Installed bytes differ: '+name)
    proofs[name]=actual
  if app['CFBundleVersion']!=meta['bundleVersion']:raise RuntimeError('Installed build number differs')
  return proofs
 def check(self,package,meta,launch=False,conversation=None,draft_hash=None):
  app=self.own();proof=self.verify_files(app,package,meta)
  if launch:
   url='chatgptx-auth://conversation/'+conversation if conversation else 'chatgptx-auth://open'
   self.receipt['launchDispatched']=True;self.save('launch-dispatched');self.remote(['su','mobile','-c',shlex.join(['/usr/bin/uiopen',url])])
  deadline=time.monotonic()+45
  while True:
   procs=self.helper('process',app['Path']+'/ChatGPTX')['matches'];front=self.helper('state')['frontmostBundle'];s=self.app_state(app)
   current=len(procs)==1 and s.get('pid')==procs[0]['pid'] and front==BUNDLE
   u=s.get('ui',{}).get('conversation',{})
   target_ready=not conversation or (u.get('conversationId')==conversation and u.get('loaded'))
   # A ready foreground must not conceal a stop from an automatic UI read.
   issues=[s.get('web',{}).get('issue'),s.get('sessionDiagnostics',{}).get('issue'),u.get('accountFeatureActions',u.get('api6',{})).get('lastIssue')]
   issue=next((v for v in issues if v in ['rate_limited','service_challenge','access_denied','auth_failed','not_authenticated','login_required']),None)
   if issue:
    self.receipt['observedState']=s;self.save('service-stop')
    raise RuntimeError('App reported service stop: '+issue)
   if current and target_ready and s.get('session',{}).get('authenticated') and not s.get('web',{}).get('active') and not s.get('core',{}).get('activeCount') and (not draft_hash or u.get('draftSHA256')==draft_hash):break
   if time.monotonic()>deadline:
    self.receipt['observedState']=s;self.save('installed-app-check-incomplete')
    raise RuntimeError('Installed app check incomplete: '+str(s.get('sessionDiagnostics',{}).get('issue') or 'foreground/session not ready')+'; inspect original checkpoint, do not reinstall')
   time.sleep(.5)
  if draft_hash and s['ui']['conversation'].get('draftSHA256')!=draft_hash:raise RuntimeError('Draft restoration not confirmed')
  if draft_hash:self.remote(['test','!','-e',data_container(app)+'/Documents/ChatGPTXDeploymentDraft.json'])
  pending=R/'.private/phone-active-install.json'
  if pending.exists():
   old=json.loads(pending.read_text())
   if old['udid']!=self.udid or Path(old['package']).resolve()!=Path(package).resolve():raise RuntimeError('Different pending installation must be inspected')
   oldpath=Path(old['checkpoint']);previous=json.loads(oldpath.read_text());previous.update(state='verified-after-uncertain-install',reconciledBy=str(self.output/'deployment.json'));private_json(oldpath,previous);pending.unlink()
  self.receipt.update(installed=app,fileHashes=proof,finalState=s,draftVerified=bool(draft_hash));self.capture();self.save('verified')
  return {'build':app['CFBundleVersion'],'authenticated':True,'foreground':True,'draftLength':s['ui']['conversation']['draftLength'],'screenshot':str(self.output/'screen.png')}
 def stop_for_update(self,app):
  executable=app['Path']+'/ChatGPTX'
  stopped=self.helper('stop',executable)
  deadline=time.monotonic()+10
  while self.helper('process',executable)['matches']:
   if time.monotonic()>deadline:raise RuntimeError('Own app has not stopped')
   time.sleep(.2)
  if not stopped['matches']:return
  path=data_container(app)+'/Library/Caches/CGXLastRun-v1'
  if not self.remote(['sh','-c',f'if test -f {path} && ! test -L {path}; then echo present; fi']).strip():return
  marker=self.output/'planned-stop.bin'
  self.copy(self.profile['host']+':'+path,marker);marker.chmod(0o600)
  if not planned_stop_marker(marker.read_bytes(),app['CFBundleVersion']):return
  if self.helper('process',executable)['matches'] or self.helper('hash',path)['sha256']!=sha(marker):
   raise RuntimeError('App state changed during planned stop')
  self.remote(['mv',path,self.stage+'/planned-stop.bin'])
  self.receipt['plannedStopMarkerArchived']=True
 def restart(self,package,meta,draft_file=None):
  app=self.own();self.verify_files(app,package,meta);s=self.app_state(app);u=s['ui']['conversation']
  if s['core']['activeCount'] or s['web']['active'] or u['sending'] or u['uncertain']:raise RuntimeError('Cannot restart an active app operation')
  conversation=(u.get('conversationId') or getattr(self.args,'conversation_id',None))if u.get('hasConversation')else None
  if u.get('hasConversation') and not conversation:raise RuntimeError('Original conversation UUID is required')
  h=None
  if u['draftLength']:
   if not draft_file:raise RuntimeError('Preserve the current unsent draft with --draft-file before restart')
   text=Path(draft_file).read_text();h=hashlib.sha256(text.encode()).hexdigest()
   if len(text.encode('utf-16-le'))//2!=u['draftLength'] or (u.get('draftSHA256') and u['draftSHA256']!=h):raise RuntimeError('Restart draft backup differs')
   d={'schema':1,'conversationId':conversation,'text':text,'textSHA256':h};local=self.output/'private-draft.json';private_json(local,d)
   target=data_container(app)+'/Documents/ChatGPTXDeploymentDraft.json';self.remote(['test','!','-e',target]);self.copy(local,self.profile['host']+':'+target);self.remote(['chown','mobile:mobile',target]);self.remote(['chmod','600',target])
  self.receipt['restartDispatched']=True;self.save('restart-dispatched');self.stop_for_update(app)
  return self.check(package,meta,True,conversation,h)
 def rejected_draft(self,app,operation):
  if not re.fullmatch(r'[A-Fa-f0-9]{8}(?:-[A-Fa-f0-9]{4}){3}-[A-Fa-f0-9]{12}',operation):raise RuntimeError('Invalid rejected operation ID')
  library=data_container(app)+'/Library';records=[]
  for directory in ['ChatGPTXOperations-v1','ChatGPTXWebOps-v1']:
   paths=self.remote(['find',library+'/'+directory,'-maxdepth','1','-type','f','-name','*.json']).splitlines()
   if len(paths)>256:raise RuntimeError('Journal inspection limit')
   found=[]
   for path in paths:
    if not path.startswith(library+'/'+directory+'/') or not re.fullmatch(r'[a-f0-9]{64}\.json',Path(path).name):raise RuntimeError('Invalid journal path')
    r=json.loads(self.remote(['cat',path]))
    if r.get('operationId')==operation:found.append(r)
   if len(found)!=1:raise RuntimeError('Rejected operation not uniquely recorded')
   records.append(found[0])
  core,native=records;q=core.get('request',{});text=q.get('text')
  if core.get('command')!='messages.send' or native.get('command')!='native.send.v1' or core.get('state')!='rejected' or native.get('state')!='rejected':raise RuntimeError('Outcome is not proven rejected; never resend it')
  if not isinstance(text,str) or not text or len(text.encode('utf-16-le'))//2>16000 or q.get('attachments') or q.get('temporary') or q.get('conversationId'):raise RuntimeError('Only a plain rejected new-chat text can be restored by this handoff')
  digest=hashlib.sha256(text.encode()).hexdigest()
  if native.get('request',{}).get('textSHA256')!=digest:raise RuntimeError('Rejected request fingerprints differ')
  return {'schema':1,'conversationId':None,'text':text,'textSHA256':digest}
 def install_ipa(self,package):
  ipa=Path(package);ipa=ipa if ipa.suffix=='.ipa' else ipa/'ChatGPTX.ipa'
  has_appinst=subprocess.run([*self.ssh,'test -x /usr/bin/appinst'],env=self.env,stdin=subprocess.DEVNULL,capture_output=True,timeout=15).returncode==0
  if has_appinst:
   remote=self.stage+'/app.ipa';self.copy(ipa,self.profile['host']+':'+remote)
   return self.remote(['/usr/bin/appinst',remote],timeout=150)
  name='chatgptx-'+uuid.uuid4().hex+'.ipa'
  staging_rel='PublicStaging/'+name
  staging_abs='/var/mobile/Media/'+staging_rel
  self.remote(['mkdir','-p','/var/mobile/Media/PublicStaging'])
  self.copy(ipa,self.profile['host']+':'+staging_abs)
  self.remote(['chown','mobile:mobile',staging_abs])
  try:
   with Proxy(self.udid) as p:res=p.install(staging_rel)
   return json.dumps(res)+'\n'
  finally:
   self.remote(['rm','-f','--',staging_abs])
 def open_url(self,url):
  # Only the project's own apps: the kit gallery and ChatGPT X's sign-in route.
  if not re.fullmatch(r'(chatgptxkit|chatgptx-auth)://[\x21-\x7e]{1,400}',url or ''):raise RuntimeError('open accepts chatgptxkit:// and chatgptx-auth:// URLs')
  self.remote(['su','mobile','-c',shlex.join(['/usr/bin/uiopen',url])]);time.sleep(2.5)
  return {'opened':url,'frontmost':self.helper('state')['frontmostBundle'],'screenshot':str(self.capture())}
 def gallery_install(self,ipa):
  log=self.install_ipa(ipa)
  with Proxy(self.udid) as p:app=p.apps().get(GALLERY)
  if not app:raise RuntimeError('Gallery did not register after install: '+log[-300:])
  return {'installed':GALLERY,'path':app['Path']}
 def first_install(self,package,meta):
  # First install of this bundle ID: there is no session, draft or private data to preserve.
  pending=R/'.private/phone-active-install.json'
  require_current(package,allow_acceptance=bool(getattr(getattr(self,'args',None),'acceptance',False)))
  self.receipt.update(firstInstall=True,package=str(package),packageSHA256=meta['ipaSHA256'],installDispatched=True);self.save('install-dispatched')
  private_json(pending,{'checkpoint':str(self.output/'deployment.json'),'package':str(package),'udid':self.udid})
  log=self.install_ipa(package);(self.output/'install.log').write_text(log)
  current=self.own();self.verify_files(current,package,meta);pending.unlink();self.save('first-install-verified')
  self.remote(['su','mobile','-c',shlex.join(['/usr/bin/uiopen','chatgptx-auth://open'])]);time.sleep(4);self.capture('screen.png')
  return {'build':current['CFBundleVersion'],'firstInstall':True,'signInRequired':True,'screenshot':str(self.output/'screen.png')}
 def deploy(self,package,meta,draft_file=None):
  pending=R/'.private/phone-active-install.json'
  if pending.exists():raise RuntimeError('Prior install has an unresolved outcome: '+str(pending))
  before=self.apps()
  if BUNDLE not in before:return self.first_install(package,meta)
  app=before[BUNDLE];s=self.app_state(app);u=s['ui']['conversation']
  if not s.get('session',{}).get('authenticated') and not u.get('draftLength') and not s['core']['activeCount']:return self.first_install(package,meta) # signed out: nothing to preserve
  docs=data_container(app)+'/Documents'
  if s['core']['activeCount'] or s['web']['active'] or u['sending'] or u['uncertain']:raise RuntimeError('App operation active; preserve it before updating')
  if int(meta['bundleVersion'])<int(app['CFBundleVersion']):raise RuntimeError('Refusing to downgrade a newer installed build')
  self.receipt.update(before=app,package=str(package),packageSHA256=meta['ipaSHA256']);self.capture('before.png')
  conversation=(u.get('conversationId') or getattr(getattr(self,'args',None),'conversation_id',None))if u.get('hasConversation') else None;draft=None
  recover=getattr(getattr(self,'args',None),'recover_rejected',None)
  if recover:
   if u.get('draftLength') or u.get('hasConversation') or u.get('phase')!='rejected':raise RuntimeError('Rejected recovery must not replace another current draft/chat')
   draft=self.rejected_draft(app,recover);private_json(self.output/'private-draft.json',draft)
   self.receipt['rejectedTextRestoredFromOperation']=recover
   self.receipt['draftBackup']={'characters':len(draft['text'].encode('utf-16-le'))//2,'sha256':draft['textSHA256']}
  if conversation and not re.fullmatch(r'[A-Fa-f0-9]{8}(?:-[A-Fa-f0-9]{4}){3}-[A-Fa-f0-9]{12}',conversation):raise RuntimeError('Invalid conversation identifier')
  if u.get('hasConversation') and not conversation:raise RuntimeError('Existing conversation identifier is unavailable; do not move its draft')
  if u['draftLength']:
   self.remote(['test','!','-e',docs+'/ChatGPTXDeploymentDraft.json'])
   if not draft_file:raise RuntimeError('Unsent draft present; supply its private --draft-file before updating')
   text=Path(draft_file).read_text();n=len(text.encode('utf-16-le'))//2
   if n!=u['draftLength'] or n>16000:raise RuntimeError('Saved draft does not match current draft length')
   h=hashlib.sha256(text.encode()).hexdigest()
   if u.get('draftSHA256') and u['draftSHA256']!=h:raise RuntimeError('Saved draft hash differs')
   draft={'schema':1,'conversationId':conversation,'text':text,'textSHA256':h};private_json(self.output/'private-draft.json',draft)
   self.receipt['draftBackup']={'characters':n,'sha256':h}
  # Stop only this exact executable, then archive without dereferencing normal
  # iOS Library symlinks. Keep the archive opaque; never extract private links.
  self.stop_for_update(app)
  container=data_container(app);archive=self.stage+'/private-data.tar'
  self.remote(['tar','-cf',archive,'-C',container,'Documents','Library'],timeout=90)
  backup=self.output/'private-data.tar';self.copy(self.profile['host']+':'+archive,backup);backup.chmod(0o600)
  self.receipt['privateDataBackup']={'archive':str(backup),'sha256':sha(backup),'bytes':backup.stat().st_size}
  self.save('private-data-backed-up')
  require_current(package,allow_acceptance=bool(getattr(getattr(self,'args',None),'acceptance',False))) # Last check immediately before device mutation.
  self.receipt['installDispatched']=True;self.save('install-dispatched');private_json(pending,{'checkpoint':str(self.output/'deployment.json'),'package':str(package),'udid':self.udid})
  log=self.install_ipa(package);(self.output/'install.log').write_text(log)
  current=self.own();self.verify_files(current,package,meta);self.receipt['installerReturned']=True;self.save('installed-bytes-verified');pending.unlink()
  docs=data_container(current)+'/Documents'
  if draft:
   local=self.output/'private-draft.json';target=docs+'/ChatGPTXDeploymentDraft.json';self.copy(local,self.profile['host']+':'+target);self.remote(['chown','mobile:mobile',target]);self.remote(['chmod','600',target])
  for name in ['ChatUIAcceptanceKey','ChatUIAcceptanceCommand.json','ChatUIAcceptanceResult.json','ConversationReadShapeCapture','ConversationReadShapes.json']:self.remote(['rm','-f','--',docs+'/'+name])
  if meta['acceptance']:
   if not getattr(self.args,'acceptance',False):raise RuntimeError('Acceptance package was not explicitly selected')
   keyfile=self.output/'private-acceptance-key';keyfile.write_text(os.urandom(32).hex());keyfile.chmod(0o600)
   self.copy(keyfile,self.profile['host']+':'+docs+'/ChatUIAcceptanceKey');self.remote(['chown','mobile:mobile',docs+'/ChatUIAcceptanceKey']);self.remote(['chmod','600',docs+'/ChatUIAcceptanceKey'])
   self.receipt['temporaryAcceptanceEnabled']=True
  result=self.check(package,meta,True,conversation,draft['textSHA256']if draft else None)
  after=self.apps();changes={k for k in set(before)|set(after) if k!=BUNDLE and before.get(k)!=after.get(k)}
  if changes:raise RuntimeError('Unrelated application registrations changed')
  self.receipt['unrelatedAppsUnchanged']=True;self.save('verified');return result

def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('command',choices=['doctor','build','deploy','install','check','screen','window','window-tap','window-scroll','window-sample','tap','swipe','longpress','restart','touch-install','touch-uninstall','touch-ping','gallery-install','open']);p.add_argument('--url',help='open: a chatgptxkit:// or chatgptx-auth:// URL');p.add_argument('--profile',type=Path,help='device profile (default: the connected device from make phone-setup)');p.add_argument('--device',help='device profile name from make phone-setup');p.add_argument('--udid');p.add_argument('--package',type=Path);p.add_argument('--output',type=Path);p.add_argument('--draft-file',type=Path);p.add_argument('--recover-rejected',help='restore a proven rejected plain new-chat send into the draft, never send it');p.add_argument('--conversation-id',help='original UUID when preserving a draft in an existing conversation');p.add_argument('--observation',type=Path);p.add_argument('--x',type=int);p.add_argument('--y',type=int);p.add_argument('--to-x',type=int);p.add_argument('--to-y',type=int);p.add_argument('--launch',action='store_true',help='check: launch once after verifying installed bytes');p.add_argument('--foreground-bundle',choices=[BUNDLE,'com.apple.mobilesafari','com.apple.mobilemail','com.apple.mobileslideshow'],help='observed system handoff app for bounded touch only');p.add_argument('--acceptance',action='store_true',help='explicit temporary development package, final ordinary install required');args=p.parse_args()
 if args.command=='build':print(build(args.output));return
 output=args.output or R/'.artifacts/phone-theos-20261110'/('device-'+uuid.uuid4().hex[:12])
 if (Path(output)/'deployment.json').exists():raise RuntimeError('Output already has an operation checkpoint; inspect it, do not replay')
 package=args.package
 if args.command=='deploy' and not package:package=build()
 if args.command in ['install','check','restart'] and not package:package=Path(json.loads((R/'.private/phone-latest-build.json').read_text())['package'])
 if args.acceptance and args.command not in ['install','check','restart']:raise RuntimeError('Acceptance flag requires an explicit install/check/restart package')
 if args.acceptance and not args.package:raise RuntimeError('Acceptance package must be explicit')
 meta=require_current(package,fresh=args.command in ['install','deploy'],allow_acceptance=args.acceptance)if package else None
 args.profile=resolve_profile(args)
 phone=Phone(args,output)
 with phone.connection():
  if args.command=='doctor':result={'identity':phone.identity,'installedBuild':phone.own()['CFBundleVersion'],'route':'local-usb-ssh'};phone.save('doctor-verified')
  elif args.command=='touch-install':result=phone_touch.install(phone,phone.profile.get('touchPrivate') or R/'.private/devices'/(phone.profile.get('name') or Path(args.profile).stem),phone.output);phone.save('touch-installed')
  elif args.command=='touch-uninstall':result=phone_touch.uninstall(phone);phone.save('touch-removed')
  elif args.command=='touch-ping':result=phone_touch.ping(phone,phone.profile.get('touchHelper',phone_touch.CLIENT))
  elif args.command=='gallery-install':
   import importlib.util;spec=importlib.util.spec_from_file_location('build_gallery',R/'scripts/build-gallery.py');g=importlib.util.module_from_spec(spec);spec.loader.exec_module(g)
   result=phone.gallery_install(g.build());phone.save('gallery-installed')
  elif args.command=='open':result=phone.open_url(args.url);phone.save('opened')
  elif args.command=='window':result={'window':str(phone.capture_window())};phone.save('window-verified')
  elif args.command.startswith('window-'):result=phone.window_action(args.observation,args.command[7:],args.x,args.y,args.to_x,args.to_y)
  elif args.command=='screen':result={'screenshot':str(phone.capture())};phone.save('screen-verified')
  elif args.command=='tap':result=phone.tap(args.observation,args.x,args.y)
  elif args.command=='swipe':result=phone.swipe(args.observation,args.x,args.y,args.to_x,args.to_y)
  elif args.command=='longpress':result=phone.longpress(args.observation,args.x,args.y)
  elif args.command=='restart':result=phone.restart(package,meta,args.draft_file)
  elif args.command=='check':result=phone.check(package,meta,args.launch)
  else:result=phone.deploy(package,meta,args.draft_file)
 print(json.dumps(result,ensure_ascii=False))
if __name__=='__main__':
 try:main()
 except Exception as e:print('phone: '+str(e),file=sys.stderr);sys.exit(1)
