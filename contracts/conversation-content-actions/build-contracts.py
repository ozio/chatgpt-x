#!/usr/bin/env python3
"""Authored local API contracts. Service requests live only in native Policy."""
from pathlib import Path
import json
R=Path(__file__).resolve().parents[2]
def text(n,nullable=False):return dict(type=['string','null']if nullable else 'string',maxLength=n)
def obj(p):return dict(type='object',properties=p,required=list(p),additionalProperties=False)
def arr(x,n):return dict(type='array',items=x,maxItems=n)
def enum(*xs):return dict(enum=list(xs))
def num(n,m):return dict(type='integer',minimum=n,maximum=m)
uuid=text(36); ident=text(128); revision=text(64); boolean=dict(type='boolean')
ops=[];fm={};tiers={}
def add(op,p,r,f,t='local',events=[]):
 events=[dict(name=n,schema={'$ref':'#/types/'+{'message':'MessageSnapshot','status':'GenerationStatus','state':'OperationReceipt','failed':'Error'}[n]})for n in events]
 ops.append(dict(id=op,requestSchema=obj(p),responseSchema=r,events=events));fm.setdefault(f,[]).append(op);tiers[op]=t
section=obj(dict(id=ident,title=text(4096),description=text(32768)))
summary=obj(dict(sections=arr(section,64),generatedAtIso=text(128),sourceChecksum=text(256,True),emptyStateMessage=text(4096),revision=revision))
settings=obj(dict(m3m=dict(type=['boolean','null']),optedOut=dict(type=['boolean','null']),memoryInSearch=dict(type=['boolean','null']),presentation=enum('rich','standard',None),locked=arr(text(128),32),revision=revision))
add('memory.summary.get',dict(operationId=uuid),summary,'memory.summary','user_action')
add('memory.summary.refresh',dict(operationId=uuid),summary,'memory.summary_refresh','user_action')
add('memory.summary.correct',dict(operationId=uuid,expectedRevision=revision,correction=text(16000)),obj(dict(ok=enum(True),updatedSections=arr(section,64),deletedSectionIds=arr(ident,64),assistantResponse=text(32768,True),conversationId=text(36,True))),'memory.summary_correct','user_action')
add('memory.summary.clearDisable',dict(operationId=uuid,expectedRevision=revision,confirmed=enum(True)),obj(dict(memoryDisabled=enum(True),cacheDeleteAcknowledged=enum(True))),'memory.summary_clear_disable','user_action')
add('memory.experience.get',{},settings,'memory.experience_switch','candidate_read')
add('memory.experience.set',dict(operationId=uuid,expectedRevision=revision,experience=enum('improved','legacy')),settings,'memory.experience_switch','user_action')
add('preferences.visualAnswers.get',{},settings,'preferences.visual_answers','candidate_read')
add('preferences.visualAnswers.set',dict(operationId=uuid,expectedRevision=revision,mode=enum('rich','standard')),settings,'preferences.visual_answers','user_action')
doc=obj(dict(documentId=uuid,text=text(200000),revision=num(1,2147483647),canUndo=boolean,canRedo=boolean,scope=enum('client_session'),serverSaved=enum(False)))
add('writing.editor.open',dict(conversationId=uuid,messageId=uuid),doc,'tools.writing_editor')
add('writing.editor.get',dict(documentId=uuid),doc,'tools.writing_editor')
for action in ['replace','undo','redo']:
 p=dict(documentId=uuid,expectedRevision=num(1,2147483646))
 if action=='replace':p['text']=text(200000)
 add('writing.editor.'+action,p,doc,'tools.writing_editor')
add('writing.editor.export',dict(documentId=uuid,expectedRevision=num(1,2147483647)),obj(dict(text=text(200000),serverSaved=enum(False))),'tools.writing_editor')
asset=obj(dict(assetId=uuid,width=num(1,2048),height=num(1,2048),localOnly=enum(True)))
add('images.resize',dict(assetId=ident,width=num(1,2048),height=num(1,2048)),asset,'images.resize')
point=obj(dict(x=dict(type='number',minimum=0,maximum=2048),y=dict(type='number',minimum=0,maximum=2048)))
stroke=obj(dict(kind=enum('pen','eraser','line','rectangle','ellipse'),color=arr(dict(type='number',minimum=0,maximum=1),4),width=num(1,128),points=arr(point,1024)))
add('images.sketch',dict(width=num(1,2048),height=num(1,2048),strokes=arr(stroke,128)),asset,'images.sketch')
receipt={'$ref':'#/types/MutationReceipt'}
# Existing native generation returns a receipt. We return only this closed result.
imageResult=obj(dict(operationId=uuid,conversationId=text(36,True),userMessageId=text(36,True),assistantMessageId=text(36,True),persisted=boolean,state=enum('completed','uncertain','rejected')))
add('images.edit.general',dict(operationId=uuid,draftId=uuid,assetId=ident,conversationId=text(36,True),parentMessageId=uuid,modelId=ident,text=text(16000)),imageResult,'images.edit_general','user_action',events=['message','status','state'])
add('email.compose',dict(operationId=uuid,to=arr(text(320),10),subject=text(998),body=text(200000)),obj(dict(state=enum('sent','saved','cancelled'),handedToMail=boolean,delivered=enum(False))),'tools.email_send','user_action')
add('images.annotate',dict(assetId=ident,width=num(1,2048),height=num(1,2048),strokes=arr(stroke,128)),asset,'images.edit_precise_notes')
annotated=dict(operationId=uuid,draftId=uuid,assetId=ident,markupAssetId=ident,conversationId=text(36,True),parentMessageId=uuid,modelId=ident,text=text(16000))
add('images.edit.annotated',annotated,imageResult,'images.edit_precise_notes','user_action',events=['message','status','state'])
add('images.mask.create',dict(assetId=ident,width=num(1,2048),height=num(1,2048),strokes=arr(stroke,128)),asset,'images.remove_area')
inpaint=dict(operationId=uuid,draftId=uuid,assetId=ident,maskAssetId=ident,conversationId=text(36,True),parentMessageId=uuid,modelId=ident,text=text(16000))
add('images.edit.removeArea',inpaint,imageResult,'images.remove_area','user_action',events=['message','status','state'])
flow=obj(dict(flowToken=uuid,connectorId=ident,requiresUserAction=enum(True),connected=enum(False)))
add('connectors.auth.begin',dict(operationId=uuid,connectorId=ident),flow,'tools.connector_auth','user_action')
add('connectors.reconnect.begin',dict(operationId=uuid,connectorId=ident),flow,'tools.connector_reconnect','user_action')
connection=obj(dict(connectorId=ident,linkId=text(256),connected=enum(True)))
add('connectors.auth.complete',dict(operationId=uuid,flowToken=uuid),connection,'tools.connector_auth','user_action')
add('connectors.auth.reconcile',dict(flowToken=uuid),connection,'tools.connector_auth','candidate_read')
widgetResult=obj(dict(handle=uuid,value=dict(type=['object','array','string','number','boolean','null']),serverAcknowledged=enum(True)))
add('appBlocks.tool.call',dict(operationId=uuid,handle=uuid,arguments=dict(type='object'),confirmed=enum(True)),widgetResult,'tools.app_blocks','user_action')
canvasItem=obj(dict(documentId=ident,title=text(4096,True),contentAvailable=boolean))
add('canvas.documents.list',dict(conversationId=uuid),obj(dict(items=arr(canvasItem,64))),'tools.canvas','candidate_read')
add('canvas.document.open',dict(conversationId=uuid,documentId=ident),obj(dict(sourceDocumentId=ident,editor=doc)),'tools.canvas','candidate_read')
x=dict(schemaVersion=1,types={},operations=ops,featureMap=[dict(featureId=f,operations=v)for f,v in sorted(fm.items())])
def literal(x):
 if isinstance(x,dict):return '@{'+','.join(literal(k)+':'+literal(v)for k,v in x.items())+'}'
 if isinstance(x,list):return '@['+','.join(map(literal,x))+']'
 if isinstance(x,bool):return '@YES'if x else '@NO'
 if x is None:return 'NSNull.null'
 if isinstance(x,int):return '@'+str(x)
 return '@'+json.dumps(x)
(R/'ios/api/conversation-content-actions/CGXConversationContentContracts.inc').write_text('// Generated by contracts/conversation-content-actions/build-contracts.py\nstatic NSDictionary *Extension(void){return '+literal(x)+';}\nNSDictionary *CGXConversationContentTiers(void){return '+literal(tiers)+';}\n')
