#!/usr/bin/env python3
"""Offline extraction from CLI 0.163.0; does not contact or inspect an account."""
import argparse,hashlib,json,pathlib
R=pathlib.Path(__file__).resolve().parents[2]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--schema', type=pathlib.Path, default=R/'contracts/codex/schema')
parser.add_argument('--output', type=pathlib.Path, default=R/'contracts/codex')
args=parser.parse_args()
S=args.schema.resolve()
args.output.mkdir(parents=True,exist_ok=True)
methods={
 'initialize':('InitializeParams','InitializeResponse'),
 'thread/start':('ThreadStartParams','ThreadStartResponse'),
 'thread/list':('ThreadListParams','ThreadListResponse'),
 'thread/read':('ThreadReadParams','ThreadReadResponse'),
 'thread/resume':('ThreadResumeParams','ThreadResumeResponse'),
 'thread/turns/list':('ThreadTurnsListParams','ThreadTurnsListResponse'),
 'thread/items/list':('ThreadItemsListParams','ThreadItemsListResponse'),
 'turn/start':('TurnStartParams','TurnStartResponse'),
 'turn/steer':('TurnSteerParams','TurnSteerResponse'),
 'turn/interrupt':('TurnInterruptParams','TurnInterruptResponse'),
 'thread/backgroundTerminals/list':('ThreadBackgroundTerminalsListParams','ThreadBackgroundTerminalsListResponse'),
 'thread/backgroundTerminals/terminate':('ThreadBackgroundTerminalsTerminateParams','ThreadBackgroundTerminalsTerminateResponse'),
 'fs/readDirectory':('FsReadDirectoryParams','FsReadDirectoryResponse'),
 'fs/getMetadata':('FsGetMetadataParams','FsGetMetadataResponse'),
 'fs/createDirectory':('FsCreateDirectoryParams','FsCreateDirectoryResponse'),
 'command/exec':('CommandExecParams','CommandExecResponse'),
 'account/read':('GetAccountParams','GetAccountResponse'),
}
requests={
 'item/commandExecution/requestApproval':('CommandExecutionRequestApprovalParams','CommandExecutionRequestApprovalResponse'),
 'item/fileChange/requestApproval':('FileChangeRequestApprovalParams','FileChangeRequestApprovalResponse'),
 'item/tool/requestUserInput':('ToolRequestUserInputParams','ToolRequestUserInputResponse'),
}
notifications=['thread/started','thread/status/changed','thread/name/updated','thread/closed','thread/archived','thread/deleted','turn/started','turn/completed','turn/diff/updated','item/started','item/completed','item/agentMessage/delta','item/reasoning/summaryTextDelta','item/reasoning/textDelta','item/commandExecution/outputDelta','item/commandExecution/terminalInteraction','item/fileChange/outputDelta','item/fileChange/patchUpdated','serverRequest/resolved','error','warning']
ann={'$schema','description','title','default','deprecated','format'}
allowed={'type','enum','required','properties','additionalProperties','items','minLength','maxLength','minimum','maximum','minItems','maxItems','$ref','anyOf','allOf','oneOf'}
sourceHashes={str((S/n).relative_to(S)):hashlib.sha256((S/n).read_bytes()).hexdigest()for n in ['ClientRequest.json','ServerRequest.json']};definitions={}
def clean(v):
 if isinstance(v,bool):return v
 assert isinstance(v,dict),v
 out={}
 for k,x in v.items():
  if k in ann or k=='definitions':continue
  assert k in allowed,(k,v)
  if k=='properties':out[k]={a:clean(b)for a,b in x.items()}
  elif k in ['items','additionalProperties']:out[k]=clean(x)
  elif k in ['anyOf','allOf','oneOf']:out[k]=list(map(clean,x))
  else:out[k]=x
 return out

def load(name):
 files=list(S.rglob(name+'.json'));assert len(files)==1,(name,files)
 f=files[0];raw=f.read_bytes();sourceHashes[str(f.relative_to(S))]=hashlib.sha256(raw).hexdigest();d=json.loads(raw)
 for n,v in d.get('definitions',{}).items():
  v=clean(v);assert n not in definitions or definitions[n]==v,n
  definitions[n]=v
 return clean(d)

collaboration=json.loads((R/'contracts/codex/collaboration-operations.json').read_text())
methods.update(collaboration['methods']);requests.update(collaboration['requests']);notifications+=collaboration['notifications']
workspace=json.loads((R/'contracts/codex/workspace-operations.json').read_text())
methods.update(workspace['methods']);notifications+=workspace['notifications']
def group(rows):return {m:{'params':load(a) if a else {'type':'null'},'result':load(b)}for m,(a,b)in rows.items()}
client=group(methods);server=group(requests)
f=S/'ServerNotification.json';raw=f.read_bytes();sourceHashes[str(f.relative_to(S))]=hashlib.sha256(raw).hexdigest();d=json.loads(raw);byMethod={x['properties']['method']['enum'][0]:x['properties']['params']['$ref'].rsplit('/',1)[1]for x in d['oneOf']}
notify={m:load(byMethod[m])for m in notifications}
project_operations=json.loads((R/'contracts/codex/project-and-automation-operations.json').read_text())
assert not(client.keys() & project_operations['client'].keys())
assert not(definitions.keys() & project_operations['definitions'].keys())
client.update(project_operations['client'])
definitions.update(project_operations['definitions'])
features={
 'codex.approvals':10,
 'codex.collaboration':9,
 'codex.commands':9,
 'codex.diff':9,
 'codex.file-changes':9,
 'codex.home':9,
 'codex.new-task':10,
 'codex.secure-setup':9,
 'codex.task-list':9,
 'codex.transcript':10,
 'codex.workspace':9,
}
out=dict(protocolVersion='0.163.0',features=features,collaborationFeatures=collaboration['features'],
         workspaceFeatures=workspace['features'],client=client,server=server,notifications=notify,definitions=definitions)
for name,value in [('contracts.json',out),('provenance.json',dict(cliVersion='0.163.0',sourceSHA256=sourceHashes,documentation='https://learn.chatgpt.com/docs/app-server',accountRequests=0))]:
 (args.output/name).write_text(json.dumps(value,sort_keys=True,indent=2)+'\n')
print('CODEX_CONTRACTS_GENERATED',len(features),len(client),len(server),len(notify))
