#import "../api/CGXAPISchema.h"
#import "../localization/CGXLocalization.h"
#import "CGXChatUIState.h"
#import <CoreFoundation/CoreFoundation.h>
#import <CommonCrypto/CommonDigest.h>
#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
NSString*CGXChatUUID(void){CFUUIDRef uuid=CFUUIDCreate(NULL);NSString*s=[(NSString*)CFUUIDCreateString(NULL,uuid)autorelease];CFRelease(uuid);return s;}
static BOOL String(id value){return[value isKindOfClass:NSString.class]&&[value length]>0&&[value length]<=128;}
NSString*CGXChatDraftSHA256(NSString*text){
 NSData*d=[text?:@"" dataUsingEncoding:NSUTF8StringEncoding];unsigned char h[CC_SHA256_DIGEST_LENGTH];CC_SHA256(d.bytes,(CC_LONG)d.length,h);
 NSMutableString*hex=[NSMutableString stringWithCapacity:64];for(int i=0;i<CC_SHA256_DIGEST_LENGTH;i++)[hex appendFormat:@"%02x",h[i]];return hex;
}
NSString*CGXChatDeploymentDraftPath(void){
 NSArray*dirs=NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES);return dirs.count?[dirs[0]stringByAppendingPathComponent:@"ChatGPTXDeploymentDraft.json"]:nil;
}
static BOOL CGXChatUUIDString(id v){
 if(![v isKindOfClass:NSString.class]||[v length]!=36)return NO;
 for(NSUInteger i=0;i<36;i++){unichar c=[v characterAtIndex:i];BOOL dash=i==8||i==13||i==18||i==23;if(dash?c!='-':!((c>='0'&&c<='9')||(c>='a'&&c<='f')||(c>='A'&&c<='F')))return NO;}return YES;
}
NSDictionary*CGXChatReadDeploymentDraft(NSString*path,NSString**status){
 if(status)*status=@"invalid";if(![path isKindOfClass:NSString.class]||!path.length)return nil;
 // O_NOFOLLOW + fstat on the opened descriptor: a symlink, FIFO or swapped file is never read.
 int fd=open(path.fileSystemRepresentation,O_RDONLY|O_NOFOLLOW|O_NONBLOCK);
 if(fd<0){if(errno==ENOENT&&status)*status=@"absent";return nil;}
 struct stat st;NSMutableData*data=nil;
 if(fstat(fd,&st)==0&&S_ISREG(st.st_mode)&&st.st_nlink==1&&st.st_uid==geteuid()&&!(st.st_mode&077)&&st.st_size>0&&st.st_size<=131072){
  data=[NSMutableData dataWithLength:(NSUInteger)st.st_size+1];ssize_t total=0,n;
  while((n=read(fd,(char*)data.mutableBytes+total,data.length-(NSUInteger)total))>0)total+=n;
  data.length=n<0||total!=st.st_size?0:(NSUInteger)total; // grew, shrank or failed while reading: invalid
 }
 close(fd);if(!data.length)return nil;
 NSDictionary*d=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
 if(![d isKindOfClass:NSDictionary.class]||![[NSSet setWithArray:d.allKeys]isEqual:[NSSet setWithObjects:@"schema",@"conversationId",@"text",@"textSHA256",nil]])return nil;
 id schema=d[@"schema"],cid=d[@"conversationId"],text=d[@"text"],hash=d[@"textSHA256"];
 if(![schema isKindOfClass:NSNumber.class]||CFGetTypeID((CFTypeRef)schema)==CFBooleanGetTypeID()||![schema isEqual:@1])return nil;
 if(cid!=NSNull.null&&!CGXChatUUIDString(cid))return nil;
 if(![text isKindOfClass:NSString.class]||![text length]||[text length]>16000)return nil;
 if(![hash isKindOfClass:NSString.class]||[hash length]!=64||![[hash lowercaseString]isEqual:CGXChatDraftSHA256(text)])return nil;
 if(status)*status=@"valid";
 return @{@"conversationId":cid,@"text":text,@"device":@((long long)st.st_dev),@"inode":@((unsigned long long)st.st_ino)};
}
NSArray*CGXChatDisplayRows(NSArray*messages){NSMutableArray*rows=[NSMutableArray array];for(NSDictionary*m in messages){NSString*text=m[@"text"];NSUInteger offset=0;do{NSRange range=NSMakeRange(offset,MIN((NSUInteger)4096,text.length-offset));if(range.length)range=[text rangeOfComposedCharacterSequencesForRange:range];[rows addObject:@{@"id":m[@"id"],@"role":m[@"role"],@"text":[text substringWithRange:range],@"continued":@(offset>0)}];offset=NSMaxRange(range);}while(offset<text.length);}return rows;}
static NSString *ChatErrorMessage(NSString *code,NSString *stage){
 if([code isEqual:@"owner_mismatch"])return CGXL(@"The account could not be verified. Check the active session.");
 if([code isEqual:@"tls"])return CGXL(@"The secure connection failed. Check the date and time on your device.");
 if([@[@"not_authenticated",@"login_required",@"session_recovery"]containsObject:code])return CGXL(@"The session is unavailable. Open Session to restore your login.");
 if([@[@"service_challenge",@"rate_limited",@"access_denied"]containsObject:code])return CGXL(@"The service has temporarily restricted access. Do not send again now.");
 if([@[@"capability_unverified",@"not_implemented",@"capability_unavailable"]containsObject:code])return CGXL(@"This connection method is not available yet.");
 if([code isEqual:@"upstream_error"])return CGXL(@"ChatGPT could not finish the response.");
 if([code isEqual:@"timeout"])return CGXL(@"The connection timed out.");
 if([@[@"unknown_wire_shape",@"invalid_response"]containsObject:code]){
  if([stage isEqual:@"M1"])return CGXL(@"The model list could not be read.");
  if([stage isEqual:@"M2"])return CGXL(@"Choose a model");
  if([stage isEqual:@"P1"])return CGXL(@"Could not prepare the message for sending.");
  if([stage isEqual:@"S1"])return CGXL(@"Could not read the response stream. Check the chat before sending again.");
  if([stage isEqual:@"H1"])return CGXL(@"Could not read the conversation.");
  if([stage isEqual:@"H2"])return CGXL(@"Could not read the chat list.");
  if([stage isEqual:@"H3"])return CGXL(@"Could not read the search results.");
  return CGXL(@"The response format is not supported yet.");
 }
 if([@[@"network_unavailable",@"network"]containsObject:code])return CGXL(@"The connection was interrupted.");
 if([code isEqual:@"uncertain_outcome"])return CGXL(@"Updates were interrupted. The response may still be running on the server.");
 if([code isEqual:@"stale_context"])return CGXL(@"The session changed. Reopen the conversation.");
 if([code isEqual:@"storage_failure"])return CGXL(@"Could not save state on this iPhone. Check the result before sending again.");
 if([code isEqual:@"cancelled"])return CGXL(@"Updates were interrupted. The response may still be running on the server.");
 if([code isEqual:@"duplicate_operation"])return CGXL(@"This send was already attempted. Check its result first.");
 if([code isEqual:@"invalid_request"])return CGXL(@"Check your message and try again.");
 if([code isEqual:@"auth_failed"])return CGXL(@"Login did not complete. Try again.");
 if([code isEqual:@"size_limit"])return CGXL(@"This is larger than the allowed size.");
 if([code isEqual:@"expired"])return CGXL(@"The file has expired.");
 if([code isEqual:@"not_found"])return CGXL(@"It is no longer available.");
 return CGXL(@"Could not complete the request. Check your connection and the operation result.");
}
NSString *CGXChatErrorText(NSError *error) {
 // Revalidate at the presentation boundary. Never use localizedDescription,
 // arbitrary provider codes, request IDs or response data in a diagnostic.
 NSError *safe=CGXAPIErrorWithStage(error,error.userInfo[@"stage"]);
 NSString *code=safe.userInfo[@"code"],*stage=safe.userInfo[@"stage"];
 NSString *message=ChatErrorMessage(code,stage);
 NSString *tag=stage?[NSString stringWithFormat:@"%@/%@",stage,code]:code;
 return [NSString stringWithFormat:@"%@ [%@]",message,tag];
}
// Sources (citations with a safe http(s) URL), files and images (asset parts)
// and the parts this client cannot show yet. All come from history.get, whose
// normalized parts keep their fields under "data"; text and Send are unaffected.
static NSString*CGXChatPartString(NSDictionary*d,NSString*key,NSUInteger max){id v=d[key];return[v isKindOfClass:NSString.class]&&[v length]&&[v length]<=max?v:nil;}
// A publication date as seconds since 1970: a number, or an ISO date (2026-12-05, optionally
// with a time), which keeps only its day. Anything else, or a date beyond 2100, is dropped.
static NSNumber*CGXChatPublished(id v){
 if([v isKindOfClass:NSNumber.class]){if(CFGetTypeID((CFTypeRef)v)==CFBooleanGetTypeID())return nil;double t=[v doubleValue];return t>0&&t<4102444800.0?@(t):nil;}
 if(![v isKindOfClass:NSString.class]||[v length]<10)return nil;
 static NSDateFormatter*f;if(!f){f=[[NSDateFormatter alloc]init];f.locale=[[[NSLocale alloc]initWithLocaleIdentifier:@"en_US_POSIX"]autorelease];f.timeZone=[NSTimeZone timeZoneForSecondsFromGMT:0];f.dateFormat=@"yyyy-MM-dd";}
 NSDate*date=[f dateFromString:[v substringToIndex:10]];double t=date.timeIntervalSince1970;return date&&t>0&&t<4102444800.0?@(t):nil;
}
static NSDictionary*CGXChatSourceRow(NSDictionary*d,NSMutableSet*seen){
 NSString*url=CGXChatPartString(d,@"url",2048);NSURL*u=url?[NSURL URLWithString:url]:nil;NSString*scheme=u.scheme.lowercaseString;
 if(!u.host.length||u.user.length||u.password.length||[url rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location!=NSNotFound||[url rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound||!([scheme isEqual:@"http"]||[scheme isEqual:@"https"])||[seen containsObject:url])return nil;[seen addObject:url];
 NSString*title=CGXChatPartString(d,@"title",100000)?:u.host;NSMutableDictionary*r=[NSMutableDictionary dictionaryWithDictionary:@{@"title":[title substringToIndex:MIN(title.length,(NSUInteger)300)],@"url":url,@"host":u.host}];
 if(CGXChatPartString(d,@"id",128))r[@"id"]=d[@"id"];if(CGXChatPartString(d,@"matched_text",4096))r[@"matched_text"]=d[@"matched_text"];
 // For the Sources list: the publisher, a one-paragraph excerpt and the publication date.
 NSString*site=[CGXChatPartString(d,@"attribution",300) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];if(site.length)r[@"site"]=site;
 NSString*snippet=[[[CGXChatPartString(d,@"snippet",8192) componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]]componentsJoinedByString:@" "];
 if(snippet.length)r[@"snippet"]=snippet.length>400?[[snippet substringToIndex:399]stringByAppendingString:@"\u2026"]:snippet;
 NSNumber*published=CGXChatPublished(d[@"pub_date"]);if(published)r[@"published"]=published;return r;
}
static BOOL CGXChatFileID(id v){if(![v isKindOfClass:NSString.class]||![v length]||[v length]>128||!([v hasPrefix:@"file-"]||[v hasPrefix:@"file_"]))return NO;NSCharacterSet*bad=[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"]invertedSet];return[v rangeOfCharacterFromSet:bad].location==NSNotFound&&[v length]>5;}
// A suggested follow-up (followup_a, followup_memory_a, language_learning_followup): the
// prompt that goes into the draft, the one-line label shown for it, and where it goes:
// "inline" in place of its marker (inline and coherent_paragraph), else "list" under the answer.
static NSDictionary*CGXChatFollowUp(NSDictionary*d){
 if(![@[@"followup_a",@"followup_memory_a",@"language_learning_followup"]containsObject:d[@"type"]?:@""])return nil;
 NSString*prompt=[CGXChatPartString(d,@"prompt_text",4000) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];if(!prompt.length)return nil;
 NSMutableArray*words=[NSMutableArray array];for(NSString*w in [prompt componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet])if(w.length)[words addObject:w];
 NSString*label=[words componentsJoinedByString:@" "];if(label.length>300)label=[[label substringToIndex:299]stringByAppendingString:@"\u2026"];
 NSMutableDictionary*f=[NSMutableDictionary dictionaryWithDictionary:@{@"prompt":prompt,@"label":label,@"placement":[@[@"inline",@"coherent_paragraph"]containsObject:d[@"presentation_mode"]?:@""]?@"inline":@"list"}];
 NSString*marker=CGXChatPartString(d,@"matched_text",4096),*kind=CGXChatPartString(d,@"followup_kind",64);if(marker)f[@"marker"]=marker;if(kind)f[@"kind"]=kind;return f;
}
// Code Interpreter files an answer links as [name](sandbox:/mnt/data/<name>): a file row each,
// keyed "sandbox:<path>" (the path as the text has it), downloaded on request.
NSArray*CGXChatSandboxFiles(id text){
 if(![text isKindOfClass:NSString.class]||[text rangeOfString:@"sandbox:"].location==NSNotFound)return @[];
 static NSRegularExpression*re;if(!re)re=[[NSRegularExpression alloc]initWithPattern:@"\\]\\(\\s*<?sandbox:(/mnt/data/[^)>\\s]{1,500})>?\\s*\\)" options:0 error:NULL];
 NSMutableArray*files=[NSMutableArray array];NSMutableSet*seen=[NSMutableSet set];
 for(NSTextCheckingResult*m in [re matchesInString:text options:0 range:NSMakeRange(0,[text length])]){NSString*path=[text substringWithRange:[m rangeAtIndex:1]];
  if([seen containsObject:path]||files.count>=8||[path rangeOfString:@"/../"].location!=NSNotFound||[path hasSuffix:@"/"])continue;[seen addObject:path];
  NSString*name=[path.lastPathComponent stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding]?:path.lastPathComponent;
  [files addObject:@{@"fileId":[@"sandbox:"stringByAppendingString:path],@"name":name,@"sandboxPath":path}];}
 return files;
}
NSString*CGXChatPlacePartAfterLink(NSString*text,NSString*target,NSUInteger part){
 if(![text isKindOfClass:NSString.class]||![target length])return nil;
 NSRegularExpression*re=[NSRegularExpression regularExpressionWithPattern:[NSString stringWithFormat:@"\\]\\(\\s*<?%@>?\\s*\\)",[NSRegularExpression escapedPatternForString:target]]options:0 error:NULL];
 for(NSTextCheckingResult*m in [re matchesInString:text options:0 range:NSMakeRange(0,text.length)]){
  NSUInteger fences=0;for(NSString*line in [[text substringToIndex:m.range.location]componentsSeparatedByString:@"\n"])if([[line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]hasPrefix:@"```"])fences++;
  if(fences%2)continue; // inside a code block: not a link
  NSUInteger after=NSMaxRange(m.range);NSRange end=[text rangeOfString:@"\n\n" options:0 range:NSMakeRange(after,text.length-after)];NSUInteger at=end.location==NSNotFound?text.length:end.location;
  NSMutableString*out=[NSMutableString stringWithString:text];[out insertString:[NSString stringWithFormat:@"\n\n![](cgx-part:%lu)",(unsigned long)part]atIndex:at];return out;}
 return nil;
}
NSDictionary*CGXChatMessageExtras(id parts){
 NSMutableArray*followups=[NSMutableArray array];NSMutableArray*reasoning=[NSMutableArray array],*sources=[NSMutableArray array],*markers=[NSMutableArray array],*unsupported=[NSMutableArray array],*files=[NSMutableArray array],*images=[NSMutableArray array],*runs=[NSMutableArray array];NSMutableDictionary*context=[NSMutableDictionary dictionary];NSMutableSet*seen=[NSMutableSet set],*imageIDs=[NSMutableSet set],*fileIDs=[NSMutableSet set];
 if([parts isKindOfClass:NSArray.class])for(NSDictionary*p in parts){if(![p isKindOfClass:NSDictionary.class])continue;NSString*kind=p[@"kind"];NSDictionary*d=[p[@"data"]isKindOfClass:NSDictionary.class]?p[@"data"]:p;
  if([kind isEqual:@"context"]){for(NSString*key in @[@"researchReport",@"pendingQuestions",@"pendingAction",@"followupShelf"])if([d[key]isEqual:@YES])context[key]=@YES;NSString*mid=CGXChatPartString(d,@"pendingMessageId",128);if(mid)context[@"pendingMessageId"]=mid;
   NSDictionary*v=[d[@"variants"]isKindOfClass:NSDictionary.class]?d[@"variants"]:nil;NSArray*vn=[v[@"nodes"]isKindOfClass:NSArray.class]?v[@"nodes"]:nil;BOOL vok=vn.count>=2&&vn.count<=32&&[v[@"index"]isKindOfClass:NSNumber.class]&&[v[@"index"]unsignedIntegerValue]<vn.count;
   for(id n in vn)if(![n isKindOfClass:NSString.class]||![n length]||[n length]>128)vok=NO;
   if(vok)context[@"variants"]=@{@"index":v[@"index"],@"count":@(vn.count),@"nodes":vn};} // answer or prompt variants: the pager's leaves
  else if([kind isEqual:@"reasoning"]&&[p[@"type"]isEqual:@"recap"]){NSString*t=CGXChatPartString(p,@"text",240);if(t)context[@"reasoningRecap"]=t;} // kept by history: "Thought for 9s"
  else if([kind isEqual:@"reasoning"]){NSString*t=CGXChatPartString(p,@"text",240);if(t&&reasoning.count<32)[reasoning addObject:t];}
  else if([kind isEqual:@"citation"]&&CGXChatFollowUp(d)){NSDictionary*f=CGXChatFollowUp(d);BOOL dup=NO;for(NSDictionary*o in followups)if([o[@"label"]isEqual:f[@"label"]])dup=YES;if(!dup&&followups.count<8){[followups addObject:f];if([f[@"placement"]isEqual:@"inline"]&&f[@"marker"]&&markers.count<64)[markers addObject:@{@"matched_text":f[@"marker"],@"followup":@(followups.count-1),@"label":f[@"label"]}];}}
  else if([kind isEqual:@"citation"]){
   // A reference that stands for something in the text (pictures, a widget's fallback):
   // the text resolver puts it in place of its marker.
   NSString*marker=CGXChatPartString(d,@"matched_text",4096);
   if(marker&&markers.count<64&&([d[@"images"]isKindOfClass:NSArray.class]||[d[@"links"]isKindOfClass:NSArray.class]||CGXChatPartString(d,@"alt",8192))){NSMutableDictionary*m=[NSMutableDictionary dictionaryWithObject:marker forKey:@"matched_text"];for(NSString*k in @[@"type",@"alt",@"layout",@"images",@"links",@"title"])if(d[k])m[k]=d[k];[markers addObject:m];}
   if(sources.count>=64)continue;
   NSMutableDictionary*existing=nil;for(NSMutableDictionary*s in sources)if([s[@"url"]isEqual:d[@"url"]]){existing=s;break;}
   if(existing){NSMutableArray*aliases=[NSMutableArray arrayWithArray:existing[@"aliases"]?:@[]];for(NSString*k in @[@"id",@"matched_text"]){NSString*v=CGXChatPartString(d,k,4096);if(v&&![aliases containsObject:v]&&aliases.count<128)[aliases addObject:v];}existing[@"aliases"]=aliases;}
   else{NSDictionary*s=CGXChatSourceRow(d,seen);if(s)[sources addObject:s];}}
  else if([kind isEqual:@"asset"]){
   NSString*pointer=CGXChatPartString(d,@"asset_pointer",4096),*prefix=[pointer hasPrefix:@"sediment://"]?@"sediment://":[pointer hasPrefix:@"file-service://"]?@"file-service://":nil,*file=prefix?[pointer substringFromIndex:prefix.length]:nil;
   if(pointer&&CGXChatFileID(file)){if(![imageIDs containsObject:file]&&images.count<16){[imageIDs addObject:file];[images addObject:@{@"fileId":file}];}
    // A picture that has its place in the text (the wire's anchor): the resolver puts it there.
    NSString*anchor=CGXChatPartString(d,@"anchor",64);NSUInteger at=NSNotFound;for(NSUInteger k=0;k<images.count;k++)if([images[k][@"fileId"]isEqual:file])at=k;
    if([anchor hasPrefix:@"\uE200part\uE202"]&&at!=NSNotFound&&markers.count<64)[markers addObject:@{@"matched_text":anchor,@"image":@(at)}];}
   else if(!pointer&&CGXChatFileID(d[@"id"])){if(![fileIDs containsObject:d[@"id"]]&&files.count<16){[fileIDs addObject:d[@"id"]];[files addObject:@{@"fileId":d[@"id"],@"name":CGXChatPartString(d,@"name",240)?:@"",@"mediaType":CGXChatPartString(d,@"mime_type",128)?:@"application/octet-stream",@"bytes":[d[@"size"]isKindOfClass:NSNumber.class]?d[@"size"]:@0}];}}
   else if(unsupported.count<16)[unsupported addObject:@"image_asset_pointer"];
  }
  else if([kind isEqual:@"execution"]){if([d[@"code"]isKindOfClass:NSString.class]&&[d[@"output"]isKindOfClass:NSArray.class]&&runs.count<16)[runs addObject:d];
   if([d[@"images"]isKindOfClass:NSArray.class])for(NSString*file in d[@"images"])if(CGXChatFileID(file)&&![imageIDs containsObject:file]&&images.count<16){[imageIDs addObject:file];[images addObject:@{@"fileId":file}];}} // a code run the answer shows: a card under it
  else if([kind isEqual:@"visual"]){if([d[@"code"]isKindOfClass:NSString.class]&&[d[@"code"]length])context[@"visual"]=d;} // a visual answer's script: the card runs it (fallback Markdown otherwise)
  else if([kind isEqual:@"unsupported"]){NSString*type=CGXChatPartString(p,@"type",100000)?:CGXChatPartString(d,@"type",100000)?:@"unknown";if(unsupported.count<16)[unsupported addObject:[type substringToIndex:MIN(type.length,(NSUInteger)64)]];}
 }
 NSMutableArray*plain=[NSMutableArray array];for(NSDictionary*f in files)if(![imageIDs containsObject:f[@"fileId"]])[plain addObject:f]; // an image's attachment entry is the same file
 NSMutableDictionary*out=[NSMutableDictionary dictionaryWithDictionary:context];if(reasoning.count)out[@"reasoningSteps"]=reasoning;if(sources.count)out[@"sources"]=sources;if(markers.count)out[@"markers"]=markers;if(unsupported.count)out[@"unsupported"]=unsupported;if(plain.count)out[@"files"]=plain;if(images.count)out[@"images"]=images;if(followups.count)out[@"followups"]=followups;if(runs.count)out[@"runs"]=runs;return out;
}
// search.web Source DTOs → the same safe rows as history citations.
static NSArray*CGXChatSourceRows(id dtos){NSMutableArray*out=[NSMutableArray array];NSMutableSet*seen=[NSMutableSet set];if([dtos isKindOfClass:NSArray.class])for(NSDictionary*d in dtos){if(![d isKindOfClass:NSDictionary.class]||out.count>=100)continue;NSDictionary*s=CGXChatSourceRow(d,seen);if(s)[out addObject:s];}return out;}
@implementation CGXChatHistoryState
@synthesize nextToken=_nextToken,loaded=_loaded;
- (id)init{if((self=[super init])){_items=[NSMutableArray new];_tokens=[NSMutableSet new];}return self;}
- (NSArray*)items{return[[_items copy]autorelease];}
- (BOOL)updateTitle:(NSString*)title conversation:(NSString*)identifier{
 if(![title isKindOfClass:NSString.class]||title.length>2000||!String(identifier))return NO;
 for(NSUInteger n=0;n<_items.count;n++)if([_items[n][@"id"]isEqual:identifier]){NSMutableDictionary*r=[[_items[n]mutableCopy]autorelease];r[@"title"]=title;_items[n]=r;return YES;}return NO;
}
- (void)reset{[_items removeAllObjects];[_tokens removeAllObjects];[_nextToken release];_nextToken=nil;_loaded=NO;}
- (BOOL)acceptPage:(NSDictionary*)page token:(NSString*)token{
 if(![page isKindOfClass:NSDictionary.class]||![page[@"items"]isKindOfClass:NSArray.class]||(token&&![_nextToken isEqual:token])||(!token&&_loaded))return NO;
 id next=page[@"nextToken"];if(next!=NSNull.null&&!String(next))return NO;if(next!=NSNull.null&&([next isEqual:token]||[_tokens containsObject:next]))return NO;
 NSMutableArray*merged=[NSMutableArray arrayWithArray:_items];NSMutableSet*pageIDs=[NSMutableSet set];
 for(id row in page[@"items"]){if(![row isKindOfClass:NSDictionary.class]||!String(row[@"id"])||![row[@"title"]isKindOfClass:NSString.class]||[pageIDs containsObject:row[@"id"]])return NO;[pageIDs addObject:row[@"id"]];NSUInteger existing=NSNotFound;for(NSUInteger n=0;n<merged.count;n++)if([merged[n][@"id"]isEqual:row[@"id"]]){existing=n;break;}if(existing==NSNotFound)[merged addObject:row];else merged[existing]=row;}
 if(merged.count>1000||(next!=NSNull.null&&![page[@"items"]count]))return NO;
 [_items setArray:merged];if(token)[_tokens addObject:token];if(next!=NSNull.null)[_tokens addObject:next];[_nextToken release];_nextToken=next==NSNull.null?nil:[next copy];_loaded=YES;return YES;
}
- (BOOL)refreshFirstPage:(NSDictionary*)page{
 if(!_loaded)return[self acceptPage:page token:nil];
 if(![page isKindOfClass:NSDictionary.class]||![page[@"items"]isKindOfClass:NSArray.class])return NO;
 id next=page[@"nextToken"];if(next!=NSNull.null&&!String(next))return NO;if(next!=NSNull.null&&![page[@"items"]count])return NO;
 NSMutableArray*fresh=[NSMutableArray array];NSMutableSet*pageIDs=[NSMutableSet set];double oldest=INFINITY;
 for(id row in page[@"items"]){if(![row isKindOfClass:NSDictionary.class]||!String(row[@"id"])||![row[@"title"]isKindOfClass:NSString.class]||[pageIDs containsObject:row[@"id"]])return NO;[pageIDs addObject:row[@"id"]];[fresh addObject:row];
  if([row[@"updatedAt"]isKindOfClass:NSNumber.class])oldest=MIN(oldest,[row[@"updatedAt"]doubleValue]);}
 BOOL deeper=_tokens.count>1; // "Show more" was used: keep what it loaded below the fresh page
 if(deeper)for(NSDictionary*row in _items)if(![pageIDs containsObject:row[@"id"]]&&[row[@"updatedAt"]isKindOfClass:NSNumber.class]&&[row[@"updatedAt"]doubleValue]<oldest)[fresh addObject:row];
 if(fresh.count>1000)return NO;
 [_items setArray:fresh];
 if(!deeper){[_tokens removeAllObjects];if(next!=NSNull.null)[_tokens addObject:next];[_nextToken release];_nextToken=next==NSNull.null?nil:[next copy];}
 return YES;
}
- (void)dealloc{[_items release];[_tokens release];[_nextToken release];[super dealloc];}
@end
@implementation CGXChatConversationState
@synthesize conversationTitle=_conversationTitle,conversationId=_conversationId,operationId=_operationId,phase=_phase,sending=_sending,uncertain=_uncertain,loaded=_loaded,text=_text;
@synthesize optionsLocked=_optionsLocked,temporary=_temporary,modelId=_modelId,attachments=_attachments,sentAttachments=_sentAttachments,draftId=_draftId,kind=_kind,generationPhase=_generationPhase,rejectedRequest=_rejected;
- (id)initWithConversationId:(NSString*)identifier{if((self=[super init])){_messages=[NSMutableArray new];_conversationId=[identifier copy];_parentId=[CGXChatUUID()copy];_draftId=[CGXChatUUID()copy];_text=[@""copy];_phase=[(identifier?@"loading":@"ready")copy];_loaded=!identifier;_modelId=[@"web-current"copy];_kind=[@"send"copy];_attachments=[@[]copy];}return self;}
- (NSArray*)messages{return[[_messages copy]autorelease];}
- (void)setPhase:(NSString*)phase{[_phase release];_phase=[phase copy];}
- (void)setKind:(NSString*)kind{[_kind release];_kind=[kind copy];}
- (void)setGeneration:(NSString*)phase{[_generationPhase release];_generationPhase=[phase copy];}
// Setters copy before they release: callers may pass the state's own getters.
- (void)setModelId:(NSString*)modelId{if(_optionsLocked)return;if(!String(modelId))modelId=@"web-current";NSString*m=[modelId copy];if(![m isEqual:_modelId]){[_effort release];_effort=nil;}[_modelId release];_modelId=m;}
- (NSString*)thinkingEffort{return _effort;}
- (void)setModelId:(NSString*)modelId thinkingEffort:(NSString*)effort{if(_optionsLocked)return;NSString*e=String(effort)&&effort.length<=64?[effort copy]:nil;self.modelId=modelId;if([_modelId isEqual:@"web-current"]){[e release];e=nil;}[_effort release];_effort=e;}
// The chosen effort travels with the model in every generation request (and so in the journal); none: omitted.
- (NSDictionary*)withEffort:(NSDictionary*)p{if(!_effort)return p;NSMutableDictionary*m=[[p mutableCopy]autorelease];m[@"thinkingEffort"]=_effort;return m;}
- (void)setAttachments:(NSArray*)a{if(_optionsLocked)return;[_attachments release];_attachments=[([a isKindOfClass:NSArray.class]?a:@[])copy];}
- (BOOL)setTemporary:(BOOL)temporary{
 if(temporary==_temporary)return YES;if(_optionsLocked||_conversationId||_messages.count||_sending||_uncertain||_attachments.count)return NO;
 _temporary=temporary;[_draftId release];_draftId=[CGXChatUUID()copy];return YES; // a draft carries its temporary flag: start a new one
}
- (NSDictionary*)draftRequest{return[self withEffort:@{@"draftId":_draftId,@"parentMessageId":_parentId,@"modelId":_modelId,@"temporary":_temporary?@YES:@NO}];} // schema booleans as CFBoolean on every ABI
- (BOOL)remoteGenerationActive{return self.awaitingRemoteResponse&&![_messages.lastObject[@"waiting"]boolValue];}
- (BOOL)awaitingRemoteResponse{return !_sending&&[_messages.lastObject[@"pending"]boolValue];}
- (BOOL)acceptConversation:(NSDictionary*)conversation{
 if(_sending||_uncertain||!String(conversation[@"id"])||![_conversationId isEqual:conversation[@"id"]]||![conversation[@"messages"]isKindOfClass:NSArray.class]||!String(conversation[@"currentNode"])||[conversation[@"messages"]count]>2048)return NO;
 NSMutableArray*rows=[NSMutableArray array];for(NSDictionary*m in conversation[@"messages"]){if(![m isKindOfClass:NSDictionary.class]||!String(m[@"id"])||![m[@"text"]isKindOfClass:NSString.class]||![@[@"user",@"assistant"]containsObject:m[@"role"]])return NO;NSMutableDictionary*row=[NSMutableDictionary dictionaryWithDictionary:@{@"id":m[@"id"],@"role":m[@"role"],@"text":m[@"text"]}];[row addEntriesFromDictionary:CGXChatMessageExtras(m[@"parts"])];if([m[@"role"]isEqual:@"assistant"]){NSArray*sb=CGXChatSandboxFiles(m[@"text"]);if(sb.count)row[@"files"]=[(row[@"files"]?:@[])arrayByAddingObjectsFromArray:sb];}if(![row[@"pendingQuestions"]boolValue]&&![row[@"pendingAction"]boolValue]&&[m[@"role"]isEqual:@"assistant"]&&[m[@"status"]isEqual:@"in_progress"]&&![m[@"endTurn"]isEqual:@YES])row[@"pending"]=@YES;if([m[@"type"]isEqual:@"awaiting_response"]&&![row[@"pendingQuestions"]boolValue]&&![row[@"pendingAction"]boolValue]){row[@"pending"]=@YES;row[@"waiting"]=@YES;}if([m[@"role"]isEqual:@"assistant"]&&[m[@"status"]isEqual:@"finished_partial_completion"]&&!row[@"pending"])row[@"partial"]=@YES;[rows addObject:row];} // partial: the service ended the answer early (Continue may finish it)
 [_messages setArray:rows];[_parentId release];_parentId=[conversation[@"currentNode"]copy];_loaded=YES;[self setPhase:@"ready"];return YES;
}
- (void)begin:(NSString*)kind text:(NSString*)submitted{
 [_operationId release];_operationId=[CGXChatUUID()copy];[_submittedText release];_submittedText=[submitted copy];_sequence=0;_sending=YES;[self setPhase:@"dispatching"];[self setKind:kind];[self setGeneration:nil];[_rejected release];_rejected=nil;
}
- (NSDictionary*)beginSend{
 if(!_loaded||_sending||_uncertain||self.remoteGenerationActive||![_text isKindOfClass:NSString.class]||![_text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length||_text.length>16000)return nil;
 [self begin:@"send"text:_text];[_restore release];_restore=nil;
 NSMutableDictionary*user=[NSMutableDictionary dictionaryWithDictionary:@{@"id":[@"local-user-"stringByAppendingString:_operationId],@"role":@"user",@"text":_submittedText}];if(_sentAttachments.count)user[@"attachments"]=_sentAttachments;
 [_messages addObject:user];
 [_messages addObject:@{@"id":[@"local-assistant-"stringByAppendingString:_operationId],@"role":@"assistant",@"text":@""}];
 NSMutableDictionary*p=[NSMutableDictionary dictionaryWithDictionary:@{@"operationId":_operationId,@"draftId":_draftId,@"text":_submittedText,@"modelId":_modelId,@"parentMessageId":_parentId,@"temporary":_temporary?@YES:@NO,@"attachments":_attachments?:@[]}];if(_conversationId)p[@"conversationId"]=_conversationId;if(_effort)p[@"thinkingEffort"]=_effort;return p;
}
- (NSUInteger)indexOfMessage:(NSString*)identifier role:(NSString*)role{
 if(!String(identifier)||[identifier hasPrefix:@"local-"])return NSNotFound;
 for(NSUInteger i=0;i<_messages.count;i++){NSDictionary*m=_messages[i];if([m[@"id"]isEqual:identifier])return[m[@"role"]isEqual:role]?i:NSNotFound;}return NSNotFound;
}
- (BOOL)editable{return !_temporary&&String(_conversationId)&&_loaded&&!_sending&&!_uncertain&&!self.remoteGenerationActive;}
- (BOOL)branchEditable{return[self editable];}
- (BOOL)canEditMessage:(NSString*)identifier{return[self editable]&&[self indexOfMessage:identifier role:@"user"]!=NSNotFound;}
- (BOOL)canRegenerate:(NSString*)identifier{
 NSUInteger i=[self editable]?[self indexOfMessage:identifier role:@"assistant"]:NSNotFound;if(i==NSNotFound)return NO;
 for(NSUInteger k=0;k<i;k++)if([_messages[k][@"role"]isEqual:@"user"])return YES;return NO; // the variant's parent is the nearest user message
}
- (NSDictionary*)beginEditMessage:(NSString*)identifier text:(NSString*)text{
 NSUInteger i=[self canEditMessage:identifier]?[self indexOfMessage:identifier role:@"user"]:NSNotFound;
 if(i==NSNotFound||![text isKindOfClass:NSString.class]||![text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length||text.length>16000)return nil;
 NSDictionary*original=[[_messages[i]retain]autorelease];[_restore release];_restore=[_messages copy];[self begin:@"edit"text:nil];
 [_messages removeObjectsInRange:NSMakeRange(i,_messages.count-i)];
 // The service keeps the original's file references; the bubble keeps showing them.
 NSMutableDictionary*user=[NSMutableDictionary dictionaryWithDictionary:@{@"id":[@"local-user-"stringByAppendingString:_operationId],@"role":@"user",@"text":text,@"target":identifier}];for(NSString*k in @[@"files",@"images",@"attachments"])if(original[k])user[k]=original[k];
 [_messages addObject:user];[_messages addObject:@{@"id":[@"local-assistant-"stringByAppendingString:_operationId],@"role":@"assistant",@"text":@""}];
 return[self withEffort:@{@"operationId":_operationId,@"conversationId":_conversationId,@"messageId":identifier,@"text":text,@"modelId":_modelId}];
}
- (NSDictionary*)beginRegenerate:(NSString*)identifier{
 NSUInteger i=[self canRegenerate:identifier]?[self indexOfMessage:identifier role:@"assistant"]:NSNotFound;if(i==NSNotFound)return nil;
 [_restore release];_restore=[_messages copy];[self begin:@"regenerate"text:nil];
 [_messages removeObjectsInRange:NSMakeRange(i,_messages.count-i)];[_messages addObject:@{@"id":[@"local-assistant-"stringByAppendingString:_operationId],@"role":@"assistant",@"text":@"",@"target":identifier}];
 return[self withEffort:@{@"operationId":_operationId,@"conversationId":_conversationId,@"assistantMessageId":identifier,@"modelId":_modelId}];
}
- (NSDictionary*)beginRepeatRejected{
 NSDictionary*r=[[_rejected retain]autorelease];if(!r||_sending||_uncertain)return nil;
 if([r[@"operation"]isEqual:@"messages.edit"])return[self beginEditMessage:r[@"messageId"]text:r[@"text"]];
 if([r[@"operation"]isEqual:@"messages.regenerate"])return[self beginRegenerate:r[@"messageId"]];return nil;
}
- (NSDictionary*)beginWebSearch{
 if(!_loaded||_sending||_uncertain||self.remoteGenerationActive||_temporary||![_text isKindOfClass:NSString.class]||![_text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length||_text.length>16000)return nil;
 [self begin:@"search"text:_text];[_restore release];_restore=nil;
 [_messages addObject:@{@"id":[@"local-user-"stringByAppendingString:_operationId],@"role":@"user",@"text":_submittedText}];
 [_messages addObject:@{@"id":[@"local-assistant-"stringByAppendingString:_operationId],@"role":@"assistant",@"text":@""}];
 // Standalone: the search.web result carries no conversation/message IDs, so it must
 // not be generated inside this chat (that would move the service's branch away from
 // _parentId). The service runs it as its own conversation; this chat stays unchanged.
 // The chat's chosen model and effort apply to its search mode too; Default omits both (old DTO).
 NSMutableDictionary*p=[NSMutableDictionary dictionaryWithDictionary:@{@"operationId":_operationId,@"query":_submittedText,@"conversationId":NSNull.null}];
 if(![_modelId isEqual:@"web-current"])p[@"modelId"]=_modelId;return[self withEffort:p];
}
- (void)finishWebSearch:(NSDictionary*)r error:(NSError*)error{
 if(!_operationId||![_kind isEqual:@"search"]||_messages.count<2)return;_sending=NO;
 if(!error&&[r[@"operationId"]isEqual:_operationId]&&[r[@"text"]isKindOfClass:NSString.class]){
  NSMutableDictionary*m=[NSMutableDictionary dictionaryWithDictionary:_messages.lastObject];m[@"text"]=r[@"text"];m[@"search"]=@YES;NSArray*sources=CGXChatSourceRows(r[@"sources"]);if(sources.count)m[@"sources"]=sources;
  m[@"detached"]=@YES;_messages[_messages.count-1]=m; // a separate tool result: not part of this conversation
  if([_text isEqual:_submittedText])self.text=@"";[self setPhase:@"completed"];
 }else if(error&&[error.userInfo[@"dispatch"]isEqual:@"none"]){[_messages removeObjectsInRange:NSMakeRange(_messages.count-2,2)];[self setPhase:@"rejected"];}
 else{NSMutableDictionary*m=[NSMutableDictionary dictionaryWithDictionary:_messages.lastObject];m[@"search"]=@YES;m[@"interrupted"]=@YES;m[@"detached"]=@YES;_messages[_messages.count-1]=m;[self setPhase:@"completed"];} // unknown outcome: shown, never repeated automatically
 [_operationId release];_operationId=nil;[_submittedText release];_submittedText=nil;
}
- (BOOL)receiveEvent:(NSDictionary*)event{
 if(!_sending)return NO;NSDictionary*p=event[@"payload"];if(![p isKindOfClass:NSDictionary.class]||![p[@"operationId"]isEqual:_operationId])return NO;
 NSString*name=event[@"name"];
 if([name isEqual:@"message"]){NSUInteger sequence=[p[@"sequence"]unsignedIntegerValue];if(sequence<=_sequence||![p[@"text"]isKindOfClass:NSString.class]||[p[@"text"]length]>262144)return NO;if(String(p[@"conversationId"])){if(_conversationId&&![_conversationId isEqual:p[@"conversationId"]])return NO;[_conversationId release];_conversationId=[p[@"conversationId"]copy];}_sequence=sequence;NSMutableDictionary*m=[NSMutableDictionary dictionaryWithDictionary:_messages.lastObject];m[@"text"]=p[@"text"];if([p[@"text"]length]||[p[@"parts"]count])[m removeObjectForKey:@"makingImage"];if([p[@"parts"]isKindOfClass:NSArray.class]){for(NSString*k in @[@"sources",@"files",@"images",@"unsupported",@"researchReport",@"pendingQuestions",@"pendingAction",@"pendingMessageId",@"followups",@"visual",@"markers",@"reasoningSteps",@"reasoningRecap",@"runs",@"variants"])[m removeObjectForKey:k];/* every key CGXChatMessageExtras sets: a later snapshot (a readback after a cut stream) replaces them all, so a visual answer cut mid-stream does not outlive the full one */[m addEntriesFromDictionary:CGXChatMessageExtras(p[@"parts"])];}if([p[@"conversationTitle"]isKindOfClass:NSString.class]){[_conversationTitle release];_conversationTitle=[p[@"conversationTitle"]copy];}if(String(p[@"messageId"]))m[@"id"]=p[@"messageId"];_messages[_messages.count-1]=m;[self setPhase:@"streaming"];return YES;}
 if([name isEqual:@"state"]){if(String(p[@"conversationId"])){if(_conversationId&&![_conversationId isEqual:p[@"conversationId"]])return NO;[_conversationId release];_conversationId=[p[@"conversationId"]copy];}if([@[@"dispatching",@"streaming",@"reconciling"]containsObject:p[@"state"]])[self setPhase:p[@"state"]];return YES;}
 if([name isEqual:@"status"]){
  // GenerationStatus: queued/preparing happen before dispatch; terminal phases come with the receipt.
  NSString*phase=[p[@"phase"]isKindOfClass:NSString.class]?p[@"phase"]:nil;if(phase.length&&phase.length<=32)[self setGeneration:phase];
  NSString*label=p[@"label"];if([label isKindOfClass:NSString.class]&&label.length&&label.length<=240&&[phase isEqual:@"thinking"]){NSMutableDictionary*m=[[_messages.lastObject mutableCopy]autorelease];NSMutableArray*steps=[NSMutableArray arrayWithArray:m[@"reasoningSteps"]?:@[]];if(![steps.lastObject isEqual:label]){if(steps.count>=32)[steps removeObjectAtIndex:0];[steps addObject:label];}m[@"reasoningSteps"]=steps;_messages[_messages.count-1]=m;}

  // The turn's code runs as they happen: cards on the pending answer until the read-back brings its own.
  if([p[@"runs"]isKindOfClass:NSArray.class]&&[p[@"runs"]count]<=16&&[_messages.lastObject[@"role"]isEqual:@"assistant"]){NSMutableArray*runs=[NSMutableArray array];for(id r in p[@"runs"])if([r isKindOfClass:NSDictionary.class]&&[r[@"code"]isKindOfClass:NSString.class])[runs addObject:r];NSMutableDictionary*m=[[_messages.lastObject mutableCopy]autorelease];m[@"liveRuns"]=runs;_messages[_messages.count-1]=m;}
  // A tool turn is making an image: the pending answer shows it developing until history has it.
  if([phase isEqual:@"making_image"]&&[_messages.lastObject[@"role"]isEqual:@"assistant"]&&![_messages.lastObject[@"text"]length]){NSMutableDictionary*m=[[_messages.lastObject mutableCopy]autorelease];m[@"makingImage"]=@YES;_messages[_messages.count-1]=m;}
  if(![@[@"queued",@"preparing",@"complete",@"failed",@"interrupted",@"unknown"]containsObject:phase?:@""]&&!([phase isEqual:@"making_image"]&&[_phase isEqual:@"reconciling"]))[self setPhase:@"streaming"];return YES;}
 return NO;
}
- (void)finishReceipt:(NSDictionary*)receipt error:(NSError*)error{
 if(!_operationId)return;
 _sending=NO;BOOL ephemeral=_temporary&&[receipt[@"persisted"]isEqual:@NO]; // a completed temporary exchange is delivered, deliberately not saved
 BOOL complete=!error&&[receipt[@"operationId"]isEqual:_operationId]&&[receipt[@"state"]isEqual:@"completed"]&&([receipt[@"persisted"]boolValue]||ephemeral)&&String(receipt[@"conversationId"])&&String(receipt[@"userMessageId"])&&String(receipt[@"assistantMessageId"]);
 if(complete&&_conversationId&&![_conversationId isEqual:receipt[@"conversationId"]])complete=NO;
 if(complete){
  [_conversationId release];_conversationId=[receipt[@"conversationId"]copy];[_parentId release];_parentId=[receipt[@"assistantMessageId"]copy];
  // The local rows get their real IDs, so Edit/New answer work without a reload.
  NSUInteger n=_messages.count;if(n&&[_messages[n-1][@"role"]isEqual:@"assistant"]){NSMutableDictionary*m=[NSMutableDictionary dictionaryWithDictionary:_messages[n-1]];m[@"id"]=receipt[@"assistantMessageId"];[m removeObjectForKey:@"target"];_messages[n-1]=m;}
  if(n>1&&[_messages[n-2][@"role"]isEqual:@"user"]&&[_messages[n-2][@"id"]hasPrefix:@"local-"]){NSMutableDictionary*m=[NSMutableDictionary dictionaryWithDictionary:_messages[n-2]];m[@"id"]=receipt[@"userMessageId"];[m removeObjectForKey:@"target"];_messages[n-2]=m;}
  // The reserved draft was consumed (also by a Retry): the lock ends; a newer typed text stays.
  if([_kind isEqual:@"send"]){_optionsLocked=NO;[_draftId release];_draftId=[CGXChatUUID()copy];if([_text isEqual:_submittedText])self.text=@"";self.attachments=@[];self.sentAttachments=nil;}
  _uncertain=NO;[self setPhase:@"completed"];[_operationId release];_operationId=nil;[_submittedText release];_submittedText=nil;[_restore release];_restore=nil;return;
 }
 BOOL noDispatch=!_uncertain&&_sequence==0&&error&&[error.userInfo[@"dispatch"]isEqual:@"none"];
 if(noDispatch){
  if([_kind isEqual:@"send"]){if(_messages.count>=2)[_messages removeObjectsInRange:NSMakeRange(_messages.count-2,2)];}
  else{
   // Edit/regenerate: the original branch comes back; an explicit repeat is a new operation.
   NSDictionary*user=_messages.count>=2?_messages[_messages.count-2]:nil;NSString*target=_messages.lastObject[@"target"];
   // A service stop signal (challenge, rate limit, login) is never offered as a repeat.
   NSString*code=error.userInfo[@"code"];BOOL stop=[@[@"service_challenge",@"rate_limited",@"access_denied",@"not_authenticated",@"login_required",@"auth_failed",@"session_recovery",@"stale_context"]containsObject:code?:@""];
   [_rejected release];_rejected=stop?nil:[[_kind isEqual:@"edit"]?@{@"operation":@"messages.edit",@"messageId":user[@"target"]?:@"",@"text":user[@"text"]?:@""}:@{@"operation":@"messages.regenerate",@"messageId":target?:@""}retain];
   if(_restore)[_messages setArray:_restore];
  }
  _uncertain=NO;[self setPhase:@"rejected"];[_operationId release];_operationId=nil;[_submittedText release];_submittedText=nil;[_restore release];_restore=nil;
 }
 else{_uncertain=YES;[self setPhase:@"uncertain"];}
}
- (NSDictionary*)reconcileRequest{return _uncertain&&_operationId?@{@"operationId":_operationId}:nil;}
- (BOOL)restoreRecoverySnapshot:(NSDictionary*)s{
 NSDictionary*p=s[@"request"];id cid=s[@"conversationId"];BOOL completed=[s[@"completed"]boolValue];
 if(_messages.count||_sending||_text.length||![s[@"schema"]isEqual:@1]||![p isKindOfClass:NSDictionary.class]||!String(s[@"operationId"])||![p[@"operationId"]isEqual:s[@"operationId"]]||![p[@"text"]isKindOfClass:NSString.class]||![p[@"text"]length]||[p[@"text"]length]>16000||![s[@"text"]isKindOfClass:NSString.class]||[s[@"text"]length]>262144||!String(s[@"userMessageId"])||!String(p[@"parentMessageId"])||!String(p[@"draftId"])||(cid!=NSNull.null&&!String(cid))||(_conversationId&&![_conversationId isEqual:cid])||(completed&&(!String(cid)||!String(s[@"assistantMessageId"]))))return NO;
 [_conversationId release];_conversationId=cid==NSNull.null?nil:[cid copy];[_parentId release];_parentId=[(completed?s[@"assistantMessageId"]:p[@"parentMessageId"])copy];[_draftId release];_draftId=[p[@"draftId"]copy];
 _temporary=[p[@"temporary"]isEqual:@YES];if(String(p[@"modelId"]))[self setModelId:p[@"modelId"]thinkingEffort:p[@"thinkingEffort"]];[self setKind:@"send"];
 [_messages addObject:@{@"id":s[@"userMessageId"],@"role":@"user",@"text":p[@"text"]}];[_messages addObject:@{@"id":String(s[@"assistantMessageId"])?s[@"assistantMessageId"]:[@"local-assistant-"stringByAppendingString:s[@"operationId"]],@"role":@"assistant",@"text":s[@"text"]}];
 _loaded=YES;_uncertain=!completed;_sequence=0;if(!completed){_operationId=[s[@"operationId"]copy];_submittedText=[p[@"text"]copy];}[self setPhase:completed?@"completed":@"uncertain"];return YES;
}
- (NSDictionary*)beginRecovery{
 if(_sending||!_uncertain||!_operationId)return nil;_sending=YES;_sequence=0;[self setPhase:@"reconciling"];return @{@"operationId":_operationId};
}
- (NSString*)importDeploymentDraftAtPath:(NSString*)path{
 NSString*status=nil;NSDictionary*d=CGXChatReadDeploymentDraft(path,&status);if(!d)return status;
 id cid=d[@"conversationId"];BOOL match=cid==NSNull.null?_conversationId==nil:(_conversationId&&[_conversationId caseInsensitiveCompare:cid]==NSOrderedSame);
 if(!match)return @"other-conversation";
 if(!_loaded||_sending||_uncertain||self.remoteGenerationActive||_optionsLocked)return @"not-idle";
 if(_text.length)return @"draft-not-empty"; // the user's own text always wins
 self.text=d[@"text"];
 // Remove exactly the file that was read (same device/inode), only now that the text is restored.
 struct stat st;BOOL same=lstat(path.fileSystemRepresentation,&st)==0&&(long long)st.st_dev==[d[@"device"]longLongValue]&&(unsigned long long)st.st_ino==[d[@"inode"]unsignedLongLongValue];
 return same&&unlink(path.fileSystemRepresentation)==0?@"imported":@"imported-file-kept";
}
#ifdef CGX_PERF_PROBE
// Performance probe only (CGXChatPerfProbe.h): a local answer that grows like a stream; nothing is sent.
- (void)perfSetLastMessage:(NSDictionary*)message append:(BOOL)append{if(append||!_messages.count)[_messages addObject:message];else _messages[_messages.count-1]=message;}
#endif
- (NSDictionary*)diagnostics{return @{@"draftSHA256":_text.length?CGXChatDraftSHA256(_text):@"",@"phase":_phase,@"messageCount":@(_messages.count),@"sending":@(_sending),@"uncertain":@(_uncertain),@"loaded":@(_loaded),@"hasConversation":@(_conversationId!=nil),@"draftLength":@(_text.length),@"streamSequence":@(_sequence),@"temporary":@(_temporary),@"kind":_kind,@"generationPhase":_generationPhase?:@"",@"attachments":@(_attachments.count),@"customModel":@(![_modelId isEqual:@"web-current"]),@"customEffort":@(_effort!=nil),@"repeatAvailable":@(_rejected!=nil),@"optionsLocked":@(_optionsLocked)};}
- (void)dealloc{[_messages release];[_conversationId release];[_conversationTitle release];[_parentId release];[_draftId release];[_text release];[_operationId release];[_submittedText release];[_phase release];[_modelId release];[_effort release];[_kind release];[_generationPhase release];[_attachments release];[_sentAttachments release];[_restore release];[_rejected release];[super dealloc];}
@end
