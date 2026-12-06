#!/usr/bin/env python3
"""Drive the development performance probe on the connected phone.

Needs a build made with CGX_PERF_PROBE=1 installed (docs/performance.md). Each
command is a probe link without the prefix, run in order in one USB/SSH session:

  python3 scripts/perf.py --output /tmp/p 'scroll?target=chat&tag=chat1' 'mem?tag=m1'

The probe works locally on the phone (scrolling, synthetic content, memory
readings) and writes JSON into the app's Library/Caches/x-perf/; this script
copies each result into --output and prints a one-line summary.
"""
import argparse,json,re,sys,time
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import phone as P

def main():
 a=argparse.ArgumentParser(description=__doc__,formatter_class=argparse.RawDescriptionHelpFormatter)
 a.add_argument('--output',type=Path,required=True);a.add_argument('--profile',type=Path,help='device profile (default: the connected device from make phone-setup)');a.add_argument('--device');a.add_argument('--udid')
 a.add_argument('--timeout',type=float,default=180);a.add_argument('commands',nargs='+')
 args=a.parse_args();args.output.mkdir(parents=True,exist_ok=True)
 if not args.profile:args.profile=P.resolve_profile(args)
 phone=P.Phone(args,args.output/('session-'+P.uuid.uuid4().hex[:8]))
 with phone.connection():
  app=phone.own();box=app['Path'].removesuffix('/ChatGPTX.app')+'/Library/Caches/x-perf/'
  for c in args.commands:
   if not re.fullmatch(r'[a-z]+(\?[A-Za-z0-9_=&.-]*)?',c):raise SystemExit('bad command: '+c)
   q=dict(x.split('=',1) for x in c.partition('?')[2].split('&') if '=' in x);tag=q.get('tag',c.partition('?')[0])
   phone.remote(['rm','-f',box+tag+'.json'])
   phone.remote(['su','mobile','-c','/usr/bin/uiopen '+P.shlex.quote('chatgpt://x-perf/'+c)])
   deadline=time.monotonic()+args.timeout;data=None
   while time.monotonic()<deadline:
    time.sleep(1.5)
    try:data=json.loads(phone.remote(['cat',box+tag+'.json']))
    except Exception:continue
    if 'after' in data or not c.startswith(('scroll','stream')):break
   if data is None:raise SystemExit('no result for '+c)
   (args.output/(tag+'.json')).write_text(json.dumps(data,indent=1))
   s={k:data.get(k) for k in ['fps','droppedFrames','droppedPercent','longFrames','openMs','untilIdleMs','toggleMs','renderDrawerMs','ms','residentMB','residentPeakMB','events','samples','save','error'] if k in data}
   if 'mainThreadWork' in data:s['work']=data['mainThreadWork'];s['interval']=data['interval']
   if 'after' in data:s['after']=data['after']
   print(tag,json.dumps(s))
if __name__=='__main__':main()
