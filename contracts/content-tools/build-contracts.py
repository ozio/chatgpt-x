from pathlib import Path
import json,sys
R=Path(__file__).resolve().parents[2]
def obj(p):return dict(type='object',properties=p,required=list(p),additionalProperties=False)
def text(n,nullable=False,minimum=1):return dict(type=['string','null']if nullable else'string',minLength=minimum,maxLength=n)
def arr(i,n):return dict(type='array',items=i,maxItems=n)
def en(*vs):return {'enum':list(vs)}
bool_={'type':'boolean'};num={'type':'number'};i128=text(128);cid=text(36);nulltext=text(4096,True,0)
place=obj(dict(id=i128,name=text(1024),address=nulltext,category=text(128,True,0),latitude={'type':['number','null'],'minimum':-90,'maximum':90},longitude={'type':['number','null'],'minimum':-180,'maximum':180},rating={'type':['number','null'],'minimum':0,'maximum':5},website=nulltext,notes=nulltext))
offer=obj(dict(merchant=text(1024,True,0),price=text(512,True,0),originalPrice=text(512,True,0),url=nulltext,available={'type':['boolean','null']}))
product=obj(dict(id=i128,title=text(2048),description=text(8192,True,0),price=text(512,True,0),rating={'type':['number','null'],'minimum':0,'maximum':5},url=nulltext,offers=arr(offer,32)))
image=obj(dict(assetPointer=text(512),width={'type':['number','null'],'minimum':0},height={'type':['number','null'],'minimum':0},state=en('pending','completed','failed','unknown')))
template=obj(dict(id=i128,title=text(1024),prompt=text(32768),source=en('unknown','promptOnly','camera','gallery','cameraOrGallery','sketch'),minimumImages={'type':['integer','null'],'minimum':0,'maximum':10},maximumImages={'type':['integer','null'],'minimum':0,'maximum':10},requiresParameters=bool_))
ops=[]
def op(n,req,res,events=[]):ops.append(dict(id=n,requestSchema=req,responseSchema=res,events=events))
tools=json.loads((R/'contracts/conversation-tools/contracts.json').read_text());sops={o['id']:o for o in tools['operations']}
for new,old in [('codeExecution.start','tools.dataAnalysis'),('codeExecution.result','tools.dataAnalysis.result')]:
 o=dict(sops[old]);o['id']=new
 if 'notes' in o:o['notes']=o['notes'].replace('CGXAPI8Generation','CGXNativeGenerationHost')
 ops.append(o)
base=dict(conversationId=cid,messageId=cid)
ctx=lambda extra={}:obj(dict(base,**extra))
plist=obj(dict(items=arr(place,100)))
op('content.history.inspect',ctx(),obj(dict(referenceCount={'type':'integer','minimum':0,'maximum':256})))
op('places.list',ctx(),plist)
op('places.map.prepare',ctx(dict(filter=en('all','ratingAtLeast4'),focusPlaceId=text(128,True))),obj(dict(pins=arr(place,100),selectedId=text(128,True),bounds=obj(dict(south=num,north=num,west=num,east=num,crossesAntimeridian=bool_)),hasCoordinates=bool_)))
op('places.open',ctx(dict(placeId=i128)),obj(dict(action=en('open_browser'),url=text(4096),completed=en(False))))
op('places.followup.prepare',ctx(dict(placeId=i128,question=text(2000))),obj(dict(conversationId=cid,parentMessageId=cid,text=text(8192),submitted=en(False))))
op('shopping.products',ctx(),obj(dict(items=arr(product,100),quotesFromMessage=en(True))))
op('shopping.home.open',obj({}),obj(dict(action=en('open_browser'),url=en('https://chatgpt.com/shopping'),completed=en(False))))
op('images.batch.get',ctx(),obj(dict(items=arr(image,16),messageState=en('in_progress','completed','failed','unknown'),liveStream=en(False))))
op('images.templates.list',obj({}),obj(dict(items=arr(template,100))))
op('images.templates.prepare',obj(dict(templateId=i128)),obj(dict(text=text(32768),source=en('unknown','promptOnly','camera','gallery','cameraOrGallery','sketch'),minimumImages={'type':['integer','null'],'minimum':0,'maximum':10},maximumImages={'type':['integer','null'],'minimum':0,'maximum':10},submitted=en(False))))
# Minimal native synthesis request: text is required; pronunciationLanguage is
# optional in the shipped request and omitted until its key mapping is proven.
op('pronunciation.play',obj(dict(operationId=cid,text=text(8192))),obj(dict(assetId=i128,playback={'$ref':'#/types/LocalMediaPlaybackState'})))
for action in ['pause','resume','stop','status','rate']:
 op('pronunciation.'+action,obj(dict(rate=en(.5,1,1.5,2))if action=='rate'else{}),{'$ref':'#/types/LocalMediaPlaybackState'})
features={'tools.code_execution':['codeExecution.start','codeExecution.result'],'search.places':['places.list','places.open'],'search.places_map':['places.map.prepare'],'search.places_followup':['places.followup.prepare'],'shopping.products':['shopping.products'],'shopping.home':['shopping.home.open'],'images.batch':['images.batch.get'],'images.templates':['images.templates.list','images.templates.prepare'],'audio.pronunciation':[o['id']for o in ops if o['id'].startswith('pronunciation.')]}
d=dict(schemaVersion=1,operations=ops,featureMap=[dict(featureId=k,operations=v)for k,v in features.items()],types={})
s=json.dumps(d,separators=(',',':'));inc=R/'ios/api/content-tools/CGXContentToolsContracts.inc';literal='@"'+s.replace('\\','\\\\').replace('"','\\"')+'"\n'
if '--check'in sys.argv:assert inc.read_text()==literal,'embedded contract drift'
else:inc.write_text(literal)
print(f'Content tools contracts verified for {len(ops)} operations')
