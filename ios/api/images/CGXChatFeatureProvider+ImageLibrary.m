#import "../chat-feature-extensions/CGXChatFeatureProviderPrivate.h"
#import "../skill-autocomplete/CGXSkillAutocompletePolicy.h"

@implementation CGXChatFeatureProvider (ImageLibrary)
- (void)images:(CGXChatFeatureCall *)c{[self next:@"library.browse" parameters:@{@"pageToken":c->p[@"pageToken"],@"directoryId":NSNull.null,@"query":@"",@"category":@"images",@"source":@"generated",@"includeHidden":@NO} call:c consume:^(NSDictionary *r,NSError *unused){(void)unused;if(![r[@"items"]isKindOfClass:NSArray.class]){[self finish:c result:nil error:CGXAPIError(@"invalid_response",@"none")];return;}for(NSDictionary *item in r[@"items"])if([item[@"kind"]isEqual:@"file"]&&[item[@"mediaType"]isKindOfClass:NSString.class]&&[item[@"mediaType"]hasPrefix:@"image/"]&&CGXIsFeatureServiceIdentifier(item[@"id"])){NSDictionary*old=_imageItems[item[@"id"]];if(old&&![old isEqual:item])[_imageByLibrary removeObjectForKey:item[@"id"]];_imageItems[item[@"id"]]=item;}[self finish:c result:r error:nil];}];}
// A vector picture (an SVG the model drew) arrives as text: keep it when the library
// says image/svg+xml and the bytes are a small UTF-8 SVG document; the app draws it.
static BOOL CGXLibrarySVG(NSDictionary *item,NSDictionary *asset,id bytes){
 if(![item[@"mediaType"]isEqual:@"image/svg+xml"]||![asset[@"mediaType"]isEqual:@"text/plain"]||![bytes isKindOfClass:NSData.class]||[bytes length]>512*1024)return NO;
 NSString *text=[[[NSString alloc]initWithData:bytes encoding:NSUTF8StringEncoding]autorelease];
 NSString *head=[[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]lowercaseString];
 if([head hasPrefix:@"\uFEFF"])head=[head substringFromIndex:1];
 return [head hasPrefix:@"<svg"]||([head hasPrefix:@"<?xml"]&&[head rangeOfString:@"<svg"].location!=NSNotFound);
}
- (NSDictionary *)import:(NSData *)bytes suffix:(NSString *)suffix error:(NSError **)error{if(!bytes.length||bytes.length>8*1024*1024){if(error)*error=CGXAPIError(@"size_limit",@"none");return nil;}NSString *path=[_inbox stringByAppendingPathComponent:[NSString stringWithFormat:@"library-image-%@.%@",CGXNewFeatureIdentifier(),suffix]];NSURL *url=[NSURL fileURLWithPath:path];if(![bytes writeToURL:url options:NSDataWritingAtomic error:NULL]){if(error)*error=CGXAPIError(@"storage_failure",@"none");return nil;}NSDictionary *a=[_vault importCacheURL:url error:error];[NSFileManager.defaultManager removeItemAtURL:url error:NULL];return a;} // library images: re-fetchable cache
- (CGXAssetDataReader)imagePreviewReaderForAsset:(NSString *)identifier {
 if(!NSThread.isMainThread||!_identity||![identifier isKindOfClass:NSString.class])return nil;
 NSString *assetID=_imageByLibrary[identifier]?:identifier;
 NSDictionary *asset=_imageAssets[assetID];
 return asset?[_vault verifiedDataReaderForAsset:assetID matching:asset]:nil;
}
- (NSData *)imagePreviewDataForAsset:(NSString *)identifier {
 CGXAssetDataReader read=[self imagePreviewReaderForAsset:identifier];
 return read ? read() : nil;
}
- (void)openImage:(CGXChatFeatureCall *)c{NSDictionary *item=_imageItems[c->p[@"libraryId"]];if(!item){[self finish:c result:nil error:CGXAPIError(@"not_found",@"none")];return;}NSString*cached=_imageByLibrary[c->p[@"libraryId"]];if(cached&&[self imagePreviewDataForAsset:cached]){[self finish:c result:@{@"assetId":cached,@"available":@YES}error:nil];return;}[self request:[self requestPath:[NSString stringWithFormat:@"/files/library/files/%@/content_url",c->p[@"libraryId"]]] call:c consume:^(id raw){NSString *value=[raw isKindOfClass:NSDictionary.class]?raw[@"content_url"]:nil;NSURL *url=[value isKindOfClass:NSString.class]?[[NSURL URLWithString:value relativeToURL:[NSURL URLWithString:@"https://chatgpt.com"]]absoluteURL]:nil;NSURLRequest *r=url?[NSURLRequest requestWithURL:url]:nil;if(![url.path isEqual:@"/backend-api/estuary/content"]||!CGXChatFeatureRequestAllowed(r)){[self finish:c result:nil error:CGXAPIError(@"capability_unavailable",@"none")];return;}[self request:r call:c consume:^(id bytes){NSError *e=nil;NSDictionary *asset=[self import:bytes suffix:@"image" error:&e];if(!asset||!([@[@"image/png",@"image/jpeg"]containsObject:asset[@"mediaType"]]||CGXLibrarySVG(item,asset,bytes))){[self finish:c result:nil error:CGXAPIError(e?@"storage_failure":@"unsupported_media",@"none")];return;}_imageAssets[asset[@"id"]]=asset;_imageByLibrary[c->p[@"libraryId"]]=asset[@"id"];[self finish:c result:@{@"assetId":asset[@"id"],@"available":@YES} error:nil];}];}];}
@end
