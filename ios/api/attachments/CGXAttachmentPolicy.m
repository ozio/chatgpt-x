#import "CGXAttachmentPolicy.h"
#import "../CGXAPISchema.h"
#import "../../core/CGXContent.h"
#include <sys/stat.h>
#include <unistd.h>

static id AttachmentError(NSError **e, NSString *code) { if(e)*e=CGXAPIError(code,@"none");return nil; }
static BOOL BoundedString(id x,NSUInteger max) { return [x isKindOfClass:NSString.class]&&[x length]&&[x length]<=max; }

BOOL CGXInboxContainsDeliveredFile(NSURL*url,NSString*documents) {
 if(![url isKindOfClass:NSURL.class]||!url.isFileURL||url.query||url.fragment||url.user||url.password||url.port||
    (url.host.length&&![url.host isEqual:@"localhost"])||![documents isAbsolutePath])return NO;
 NSString*path=url.path,*inbox=[documents stringByAppendingPathComponent:@"Inbox"];
 if(![path isEqual:path.stringByStandardizingPath]||![path.stringByDeletingLastPathComponent isEqual:inbox]||[path.lastPathComponent hasPrefix:@"."]||
    [path rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)return NO;
 struct stat box,file;
 return !lstat(inbox.fileSystemRepresentation,&box)&&S_ISDIR(box.st_mode)&&box.st_uid==getuid()&&
        !lstat(path.fileSystemRepresentation,&file)&&S_ISREG(file.st_mode)&&file.st_uid==getuid()&&file.st_nlink==1&&file.st_size>0&&file.st_size<=8*1024*1024;
}

BOOL CGXIsRemoteFileID(id x) { return BoundedString(x,128)&&[[NSRegularExpression regularExpressionWithPattern:@"^file[-_][A-Za-z0-9_-]+$" options:0 error:NULL]numberOfMatchesInString:x options:0 range:NSMakeRange(0,[x length])]==1; }

NSDictionary *CGXAttachmentProcessingResult(NSData*bytes,NSString*file,BOOL final,NSError**error) {
 if(error)*error=nil;if(bytes.length>262144||!CGXIsRemoteFileID(file))return AttachmentError(error,@"invalid_response");
 const unsigned char*p=bytes.bytes;NSUInteger begin=0;NSDictionary*ready=nil;
 for(NSUInteger at=0;at<=bytes.length;at++)if((at<bytes.length&&p[at]=='\n')||(final&&at==bytes.length&&at>begin)){
  NSData*line=[bytes subdataWithRange:NSMakeRange(begin,at-begin)];begin=at+1;if(!line.length)continue;id v=[NSJSONSerialization JSONObjectWithData:line options:0 error:NULL];
  if(![v isKindOfClass:NSDictionary.class])return AttachmentError(error,@"unknown_wire_shape");id d=[v[@"data"]isKindOfClass:NSDictionary.class]?v[@"data"]:v;NSString*event=d[@"event"]?:v[@"event"];
  if(!BoundedString(event,128))return AttachmentError(error,@"unknown_wire_shape");if(d[@"file_id"]&&![d[@"file_id"]isEqual:file])return AttachmentError(error,@"invalid_response");
  if([event hasSuffix:@".error"]||[event hasSuffix:@".failed"]||[event hasSuffix:@".cancelled"]){NSString*code=[d[@"extra"]isKindOfClass:NSDictionary.class]?d[@"extra"][@"error_code"]:nil;return AttachmentError(error,[code isEqual:@"file_expired"]?@"expired":@"upstream_error");}
  if([event isEqual:@"file.processing.file_ready"]){if(![d[@"file_id"]isEqual:file])return AttachmentError(error,@"invalid_response");ready=@{@"file_id":file,@"ready":@YES};}
 }
 return ready;
}

BOOL CGXConversationMessageHasAttachment(NSDictionary*c,NSString*mid,NSString*fid) {
 if(!CGXIsRemoteFileID(fid))return NO;NSDictionary*m=CGXConversationMessageWithID(c,mid,nil);if(!m)return NO;
 for(NSDictionary*p in m[@"parts"]){NSDictionary*d=p[@"data"]?:p;if(([p[@"kind"]isEqual:@"asset"]&&[d[@"id"]isEqual:fid])||([d[@"asset_pointer"]isEqual:[@"sediment://"stringByAppendingString:fid]]||[d[@"asset_pointer"]isEqual:[@"file-service://"stringByAppendingString:fid]]))return YES;
  if([p[@"kind"]isEqual:@"execution"]&&[d[@"images"]isKindOfClass:NSArray.class]&&[d[@"images"]containsObject:fid])return YES;} // a picture one of its code runs drew
 return NO;
}

NSDictionary *CGXAttachmentRegistry(NSDictionary*base) {
 NSMutableDictionary*r=[[base mutableCopy]autorelease];NSMutableArray*ops=[[r[@"operations"]mutableCopy]autorelease];
 // Attachment selection is explicit. No upload silently mutates an arbitrary
 // draft; replace commits only after its replacement is ready for this owner.
 NSDictionary*idSchema=@{@"$ref":@"#/types/Identifier"};
 NSDictionary*upload=nil;for(NSDictionary*operation in ops)if([operation[@"id"]isEqual:@"assets.upload"])upload=operation;
 if(upload){NSMutableDictionary*resume=[[upload mutableCopy]autorelease];resume[@"id"]=@"assets.processing.resume";resume[@"transport"]=@"processing_only";[ops addObject:resume];}
 NSMutableDictionary*types=[[r[@"types"]mutableCopy]autorelease],*status=[[types[@"AssetStatus"]mutableCopy]autorelease],*properties=[[status[@"properties"]mutableCopy]autorelease];properties[@"processingResumable"]=@{@"type":@"boolean"};status[@"properties"]=properties;types[@"AssetStatus"]=status;r[@"types"]=types;
 [ops addObject:@{@"id":@"assets.attach",@"requestSchema":@{@"type":@"object",@"required":@[@"draftId",@"assetId",@"replaceAssetId"],@"properties":@{@"draftId":idSchema,@"assetId":idSchema,@"replaceAssetId":@{@"type":@[@"string",@"null"],@"maxLength":@128}},@"additionalProperties":@NO},@"responseSchema":@{@"$ref":@"#/types/Draft"},@"events":@[]}];r[@"operations"]=ops;return CGXAPIJSONSnapshot(r,4*1024*1024);
}
