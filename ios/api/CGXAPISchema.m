#import "CGXAPISchema.h"
#import <CommonCrypto/CommonDigest.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#include <math.h>
#include <limits.h>
#include <string.h>
NSString *const CGXAPIErrorDomain=@"CGXAPI";
NSError *CGXAPIError(NSString *code,NSString *dispatch){
 NSSet *codes=[NSSet setWithArray:@[@"invalid_request",@"invalid_response",@"stale_context",@"unavailable",@"capability_unverified",@"storage_failure",@"uncertain_outcome",@"cancelled",@"not_authenticated",@"access_denied",@"rate_limited",@"network_unavailable",@"timeout",@"duplicate_operation",@"invalid_operation_state",@"unknown_operation",@"schema_mismatch",@"not_implemented",@"capability_unavailable",@"login_required",@"auth_cancelled",@"auth_failed",@"session_recovery",@"owner_mismatch",@"network",@"tls",@"service_challenge",@"upstream_error",@"unknown_wire_shape",@"size_limit",@"conflict",@"uncertain",@"not_found",@"expired",@"unsupported_media",@"permission_denied",@"dependency_missing",@"device_key_unavailable"]];
 if(![code isKindOfClass:NSString.class]||![codes containsObject:code])code=@"invalid_response";
 if(![dispatch isKindOfClass:NSString.class]||![@[@"none",@"possible",@"confirmed"]containsObject:dispatch])dispatch=@"possible";
 return [NSError errorWithDomain:CGXAPIErrorDomain code:1 userInfo:@{@"code":[[code copy]autorelease],@"dispatch":[[dispatch copy]autorelease]}];
}
NSError *CGXAPIErrorSnapshot(NSError *error) {
 if (!error) return nil;
 if (![error isKindOfClass:NSError.class]) return CGXAPIError(@"invalid_response",@"possible");
 return CGXAPIErrorWithStage(error,error.userInfo[@"stage"]);
}
NSError *CGXAPIErrorWithStage(NSError *error,NSString *stage){
 NSError *safe=CGXAPIError(error.userInfo[@"code"],error.userInfo[@"dispatch"]);
 if(![stage isKindOfClass:NSString.class]||
    ![@[@"M1",@"M2",@"P1",@"S1",@"H1",@"H2",@"H3"]containsObject:stage])return safe;
 return [NSError errorWithDomain:safe.domain code:safe.code userInfo:@{@"code":safe.userInfo[@"code"],@"dispatch":safe.userInfo[@"dispatch"],@"stage":[[stage copy]autorelease]}];
}
NSString *CGXAPIDisplayText(id value,NSUInteger limit){
 if(!value||value==NSNull.null)return @"";
 if(![value isKindOfClass:NSString.class])return nil;
 if([value length]<=limit)return value;
 return [value substringToIndex:[value rangeOfComposedCharacterSequenceAtIndex:limit].location];
}
NSDictionary *CGXAPIErrorDTO(NSError *error,NSString *identifier){NSError*safe=CGXAPIError(error.userInfo[@"code"],error.userInfo[@"dispatch"]);return @{@"domain":@"CGXAPI",@"code":safe.userInfo[@"code"],@"operationId":[identifier isKindOfClass:NSString.class]&&identifier.length<=64?identifier:(id)NSNull.null,@"retryable":(id)kCFBooleanFalse,@"dispatched":[safe.userInfo[@"dispatch"]isEqual:@"none"]?(id)kCFBooleanFalse:(id)kCFBooleanTrue};}
// Launch composes about twenty registry layers. Each layer is a new dictionary built from the
// previous one, and re-serializing the whole ~1 MB tree for every layer took ~20 s on an
// iPhone 4 and tripped the launch watchdog. Registry-shaped values ({operations, types}) are
// therefore frozen by a direct deep copy that reuses subtrees frozen earlier. Frozen nodes are
// immutable objects created here, so sharing them is safe. Other values keep the JSON round trip.
static CFMutableDictionaryRef Frozen; // frozen container -> @[JSON length, node count]
static const void *FrozenRetain(CFAllocatorRef a,const void *v){(void)a;return CFRetain(v);}
static void FrozenRelease(CFAllocatorRef a,const void *v){(void)a;CFRelease(v);}
static NSArray *FrozenInfo(id v){
 if(![v isKindOfClass:NSDictionary.class]&&![v isKindOfClass:NSArray.class])return nil;
 @synchronized(NSObject.class){return Frozen?[[(id)CFDictionaryGetValue(Frozen,v)retain]autorelease]:nil;}
}
static NSUInteger StringJSONLength(NSString *s){
 NSUInteger n=[s lengthOfBytesUsingEncoding:NSUTF8StringEncoding]+2,count=s.length;unichar buffer[256];
 for(NSUInteger at=0;at<count;at+=256){NSUInteger take=MIN((NSUInteger)256,count-at);[s getCharacters:buffer range:NSMakeRange(at,take)];
  for(NSUInteger i=0;i<take;i++){unichar c=buffer[i];if(c=='"'||c=='\\'||c=='/'||c=='\b'||c=='\f'||c=='\n'||c=='\r'||c=='\t')n++;else if(c<0x20)n+=5;}}
 return n;
}
static id Freeze(id v,NSUInteger depth,NSUInteger *visited,unsigned long long *length,NSMutableArray *made){
 NSArray *info=FrozenInfo(v);
 if(info){*visited+=[info[1]unsignedIntegerValue];*length+=[info[0]unsignedLongLongValue];return *visited>131072?nil:v;}
 if(++*visited>131072||depth>32)return nil;
 if([v isKindOfClass:NSDictionary.class]||[v isKindOfClass:NSArray.class]){
  BOOL dict=[v isKindOfClass:NSDictionary.class];NSUInteger count=[v count];if(count>(dict?4096:32768))return nil;
  NSUInteger start=*visited;unsigned long long size=2+(count?count-1:0);
  id *keys=dict?calloc(count?count:1,sizeof(id)):NULL,*values=calloc(count?count:1,sizeof(id));NSUInteger i=0;id result=nil;BOOL ok=YES;
  for(id item in v){
   if(dict){if(![item isKindOfClass:NSString.class]||[item length]>4096){ok=NO;break;}keys[i]=[[item copy]autorelease];size+=StringJSONLength(item)+1;}
   id child=Freeze(dict?[v objectForKey:item]:item,depth+1,visited,&size,made);if(!child){ok=NO;break;}values[i++]=child;
  }
  if(ok)result=dict?[NSDictionary dictionaryWithObjects:values forKeys:keys count:i]:[NSArray arrayWithObjects:values count:i];
  free(keys);free(values);if(!result)return nil;
  *length+=size;[made addObject:@[result,@[@(size),@(*visited-start+1)]]];return result;
 }
 if([v isKindOfClass:NSString.class]){if([v length]>262144)return nil;*length+=StringJSONLength(v);return[[v copy]autorelease];}
 if([v isKindOfClass:NSNumber.class]){
  if(CFGetTypeID((CFTypeRef)v)==CFBooleanGetTypeID()){*length+=[v boolValue]?4:5;return v;}
  if(!isfinite([v doubleValue]))return nil;*length+=[[v stringValue]length];return v;
 }
 if(v==NSNull.null){*length+=4;return v;}
 return nil;
}
static BOOL RegistryShaped(id v){return[v isKindOfClass:NSDictionary.class]&&[v[@"operations"]isKindOfClass:NSArray.class]&&[v[@"types"]isKindOfClass:NSDictionary.class];}
// Other values used to take a full NSJSONSerialization write and parse. Stream events carry
// the whole answer text, dozens of times a second on the main thread, so the round trip is
// now computed instead of performed, with the same result: the same bounded walk (depth 32,
// 131072 values, 4096 string keys of at most 4096 characters, 32768 items, strings of at most
// 262144 characters, finite numbers, cycles stopped by the depth cap), the exact compact length
// NSJSONSerialization writes (it refuses lone surrogates, so they are refused here), and the
// values a parse would return. Numbers whose written form isn't plain integer digits (doubles,
// chars, huge unsigned values) still take a real one-number round trip.
static BOOL StringJSONSize(NSString *s,unsigned long long *length){
 NSUInteger count=s.length;unsigned long long n=2;unichar buffer[256];BOOL high=NO;
 for(NSUInteger at=0;at<count;at+=256){NSUInteger take=MIN((NSUInteger)256,count-at);[s getCharacters:buffer range:NSMakeRange(at,take)];
  for(NSUInteger i=0;i<take;i++){unichar c=buffer[i];
   if(high){if(c<0xDC00||c>0xDFFF)return NO;high=NO;n+=4;continue;}
   if(c<0x80){n+=(c=='"'||c=='\\'||c=='/'||c=='\b'||c=='\f'||c=='\n'||c=='\r'||c=='\t')?2:c<0x20?6:1;}
   else if(c<0x800)n+=2;else if(c>=0xD800&&c<=0xDBFF)high=YES;else if(c>=0xDC00&&c<=0xDFFF)return NO;else n+=3;}}
 if(high)return NO;*length+=n;return YES;
}
static NSUInteger DecimalLength(unsigned long long v){NSUInteger n=1;while(v>=10){v/=10;n++;}return n;}
static id NumberJSON(NSNumber *v,unsigned long long *length){
 if(CFGetTypeID((CFTypeRef)v)==CFBooleanGetTypeID()){*length+=[v boolValue]?4:5;return v;}
 if(!isfinite([v doubleValue]))return nil;
 const char *t=[v objCType];
 if(t&&t[0]&&!t[1]){
  if(strchr("islq",t[0])){long long x=[v longLongValue];*length+=x<0?1+DecimalLength(0ULL-(unsigned long long)x):DecimalLength((unsigned long long)x);return v;}
  if(strchr("ISLQ",t[0])){unsigned long long x=[v unsignedLongLongValue];if(x<=(unsigned long long)LLONG_MAX){*length+=DecimalLength(x);return v;}}
 }
 NSData *d=[NSJSONSerialization dataWithJSONObject:@[v] options:0 error:NULL];if(d.length<3)return nil;
 NSArray *back=[NSJSONSerialization JSONObjectWithData:d options:0 error:NULL];if(![back isKindOfClass:NSArray.class]||back.count!=1)return nil;
 *length+=d.length-2;return back[0];
}
// copy=NO only measures and returns a non-nil marker. Stops once the length passes max.
static id SnapshotCopy(id v,NSUInteger depth,NSUInteger *visited,unsigned long long *length,unsigned long long max,BOOL copy){
 if(++*visited>131072||depth>32)return nil;
 if([v isKindOfClass:NSDictionary.class]||[v isKindOfClass:NSArray.class]){
  BOOL dict=[v isKindOfClass:NSDictionary.class];NSUInteger count=[v count];if(count>(dict?4096:32768))return nil;
  *length+=2+(count?count-1:0);if(*length>max)return nil;
  id *keys=copy&&dict?calloc(count?count:1,sizeof(id)):NULL,*values=copy?calloc(count?count:1,sizeof(id)):NULL;NSUInteger i=0;BOOL ok=YES;
  for(id item in v){
   if(dict){if(![item isKindOfClass:NSString.class]||[item length]>4096||!StringJSONSize(item,length)){ok=NO;break;}*length+=1;if(copy)keys[i]=[[item copy]autorelease];}
   id child=SnapshotCopy(dict?[v objectForKey:item]:item,depth+1,visited,length,max,copy);if(!child){ok=NO;break;}if(copy)values[i]=child;i++;
  }
  id result=ok?(copy?(dict?[NSDictionary dictionaryWithObjects:values forKeys:keys count:i]:[NSArray arrayWithObjects:values count:i]):(id)kCFBooleanTrue):nil;
  free(keys);free(values);return result;
 }
 id result=nil;
 if([v isKindOfClass:NSString.class]){if([v length]>262144||!StringJSONSize(v,length))return nil;result=copy?[[v copy]autorelease]:(id)kCFBooleanTrue;}
 else if([v isKindOfClass:NSNumber.class])result=NumberJSON(v,length);
 else if(v==NSNull.null){*length+=4;result=v;}
 return *length>max?nil:result;
}
// The length NSJSONSerialization would write for value (compact), with no snapshot limits.
static BOOL WrittenLength(id v,NSUInteger depth,unsigned long long *length,unsigned long long max){
 if(depth>512)return NO;
 if([v isKindOfClass:NSDictionary.class]||[v isKindOfClass:NSArray.class]){
  BOOL dict=[v isKindOfClass:NSDictionary.class];NSUInteger count=[v count];*length+=2+(count?count-1:0);if(*length>max)return NO;
  for(id item in v){
   if(dict){if(![item isKindOfClass:NSString.class]||!StringJSONSize(item,length))return NO;*length+=1;}
   if(!WrittenLength(dict?[v objectForKey:item]:item,depth+1,length,max))return NO;
  }
  return YES;
 }
 if([v isKindOfClass:NSString.class]){if(!StringJSONSize(v,length))return NO;}
 else if([v isKindOfClass:NSNumber.class]){if(!NumberJSON(v,length))return NO;}
 else if(v==NSNull.null)*length+=4;
 else return NO;
 return *length<=max;
}
BOOL CGXAPIJSONWrittenLength(id value,unsigned long long max,unsigned long long *length){
 @try{
  if(![value isKindOfClass:NSDictionary.class]&&![value isKindOfClass:NSArray.class])return NO;
  unsigned long long n=0;if(!WrittenLength(value,0,&n,max))return NO;if(length)*length=n;return YES;
 }@catch(NSException*e){(void)e;return NO;}
}
// Snapshot roots made here are deep-immutable objects created by SnapshotCopy; their exact
// JSON length is attached so a later snapshot of the same root (Core after a provider, UI
// after Core) is a lookup. The association dies with the root, unlike the registry table.
static char SnapshotLengthKey;
static NSNumber *SnapshotLength(id v){return objc_getAssociatedObject(v,&SnapshotLengthKey);}
static BOOL JSONFits(id v,NSUInteger max){
 NSArray *info=FrozenInfo(v);if(info)return[info[0]unsignedLongLongValue]<=max;
 NSNumber *known=SnapshotLength(v);if(known)return[known unsignedLongLongValue]<=max;
 if(RegistryShaped(v))return CGXAPIJSONSnapshot(v,max)!=nil;
 NSUInteger visited=0;unsigned long long length=0;return SnapshotCopy(v,0,&visited,&length,max,NO)!=nil;
}
id CGXAPIJSONSnapshot(id value,NSUInteger max){
 @try{
  if(![value isKindOfClass:NSDictionary.class]&&![value isKindOfClass:NSArray.class])return nil;
  NSArray *info=FrozenInfo(value);
  if(info)return[info[0]unsignedLongLongValue]<=max?value:nil;
  NSNumber *known=SnapshotLength(value);
  if(known)return[known unsignedLongLongValue]<=max?value:nil;
  if(RegistryShaped(value)){
   NSUInteger visited=0;unsigned long long length=0;NSMutableArray *made=[NSMutableArray array];
   id copy=Freeze(value,0,&visited,&length,made);if(!copy||length>max)return nil;
   @synchronized(NSObject.class){
    if(!Frozen){CFDictionaryKeyCallBacks k={0,FrozenRetain,FrozenRelease,NULL,NULL,NULL};Frozen=CFDictionaryCreateMutable(NULL,0,&k,&kCFTypeDictionaryValueCallBacks);}
    for(NSArray *entry in made)CFDictionarySetValue(Frozen,entry[0],entry[1]);
   }
   return copy;
  }
  NSUInteger visited=0;unsigned long long length=0;id copy=SnapshotCopy(value,0,&visited,&length,max,YES);if(!copy)return nil;
  objc_setAssociatedObject(copy,&SnapshotLengthKey,[NSNumber numberWithUnsignedLongLong:length],OBJC_ASSOCIATION_RETAIN);
  return copy;
 }@catch(NSException*e){(void)e;return nil;}
}
static BOOL IsBool(id v){return[v isKindOfClass:NSNumber.class]&&CFGetTypeID((CFTypeRef)v)==CFBooleanGetTypeID();}
static BOOL IsNumber(id v){return[v isKindOfClass:NSNumber.class]&&!IsBool(v)&&isfinite([v doubleValue]);}
static BOOL Type(id v,NSString*t){
 if([t isEqual:@"null"])return v==NSNull.null;
 if([t isEqual:@"object"])return[v isKindOfClass:NSDictionary.class];
 if([t isEqual:@"array"])return[v isKindOfClass:NSArray.class];
 if([t isEqual:@"string"])return[v isKindOfClass:NSString.class];
 if([t isEqual:@"boolean"])return IsBool(v);
 if([t isEqual:@"number"])return IsNumber(v);
 if([t isEqual:@"integer"])return IsNumber(v)&&floor([v doubleValue])==[v doubleValue];
 return NO;
}
/* Where the last rejected value broke its schema, for diagnostics: the field
 * path (plain field names and indexes; any other key shows as "*") and the
 * rule, never a value. */
static NSString *SchemaLastFailure;
NSString *CGXAPISchemaLastFailure(void){@synchronized([NSNull null]){return [[SchemaLastFailure retain]autorelease];}}
static NSString *SchemaPathPart(id key){if([key isKindOfClass:NSNumber.class])return[key stringValue];if(![key isKindOfClass:NSString.class]||[key length]>40)return @"*";for(NSUInteger i=0;i<[key length];i++){unichar c=[key characterAtIndex:i];if(!((c>='a'&&c<='z')||(c>='A'&&c<='Z')||(c>='0'&&c<='9')||c=='_'))return @"*";}return key;}
#define FAIL(rule) do{if(!*failed){*failed=YES;NSString*f=[NSString stringWithFormat:@"%@: %@",[path componentsJoinedByString:@"/"],rule];@synchronized([NSNull null]){[SchemaLastFailure release];SchemaLastFailure=[f copy];}}return NO;}while(0)
#define CHILD(value,schema,key) ({[path addObject:SchemaPathPart(key)];BOOL ok_=Check(value,schema,types,depth+1,budget,path,failed);if(ok_)[path removeLastObject];ok_;})
static BOOL Check(id v,NSDictionary*s,NSDictionary*types,NSUInteger depth,NSUInteger*budget,NSMutableArray*path,BOOL*failed){
 if(![s isKindOfClass:NSDictionary.class])FAIL(@"schema");if(depth>48)FAIL(@"depth");if(!*budget)FAIL(@"budget");--*budget;
 static NSSet*allowed;static dispatch_once_t once;dispatch_once(&once,^{allowed=[[NSSet alloc]initWithArray:@[@"type",@"enum",@"required",@"properties",@"additionalProperties",@"items",@"minLength",@"maxLength",@"minimum",@"maximum",@"minItems",@"maxItems",@"maxBytes",@"$ref",@"description",@"title"]];});
 for(id key in s)if(![key isKindOfClass:NSString.class]||![allowed containsObject:key])FAIL(@"schema");
 if(s[@"$ref"]){NSString*r=s[@"$ref"];if(![r isKindOfClass:NSString.class]||![r hasPrefix:@"#/types/"]||r.length<=8||s.count!=1)FAIL(@"schema");NSString*key=[r substringFromIndex:8];if([key rangeOfString:@"/"].location!=NSNotFound||!types[key])FAIL(@"schema");return Check(v,types[key],types,depth+1,budget,path,failed);}
 id type=s[@"type"];if(type){NSArray*ts=[type isKindOfClass:NSArray.class]?type:@[type];BOOL match=NO;for(id t in ts){if(![t isKindOfClass:NSString.class])FAIL(@"schema");if(Type(v,t))match=YES;}if(!match)FAIL(@"type");}
 if(s[@"enum"]){if(![s[@"enum"]isKindOfClass:NSArray.class])FAIL(@"schema");BOOL match=NO;for(id e in s[@"enum"]){if(IsBool(e)!=IsBool(v))continue;if([e isEqual:v])match=YES;}if(!match)FAIL(@"enum");}
 if([v isKindOfClass:NSString.class]){NSUInteger n=[v length];if(s[@"minLength"]&&n<[s[@"minLength"]unsignedIntegerValue])FAIL(@"minLength");if(s[@"maxLength"]&&n>[s[@"maxLength"]unsignedIntegerValue])FAIL(@"maxLength");}
 if(IsNumber(v)){if(s[@"minimum"]&&[v doubleValue]<[s[@"minimum"]doubleValue])FAIL(@"minimum");if(s[@"maximum"]&&[v doubleValue]>[s[@"maximum"]doubleValue])FAIL(@"maximum");}
 if([v isKindOfClass:NSArray.class]){
  NSUInteger n=[v count];if(n>32768||(s[@"minItems"]&&n<[s[@"minItems"]unsignedIntegerValue])||(s[@"maxItems"]&&n>[s[@"maxItems"]unsignedIntegerValue]))FAIL(@"items count");
  if(s[@"items"]){NSUInteger i=0;for(id x in v){if(!CHILD(x,s[@"items"],@(i)))return NO;i++;}}
 }
 if([v isKindOfClass:NSDictionary.class]){
  /* A free-form object takes 256 KB as compact JSON unless its schema sets maxBytes (at most 8 MB). */
  if(!s[@"properties"]&&!JSONFits(v,s[@"maxBytes"]?MIN([s[@"maxBytes"]unsignedIntegerValue],(NSUInteger)8388608):262144))FAIL(@"object size");
  if([v count]>4096)FAIL(@"object size");NSDictionary*props=s[@"properties"]?:@{};if(![props isKindOfClass:NSDictionary.class])FAIL(@"schema");
  NSArray*req=s[@"required"]?:@[];if(![req isKindOfClass:NSArray.class])FAIL(@"schema");for(id k in req)if(![k isKindOfClass:NSString.class]||!v[k])FAIL(([NSString stringWithFormat:@"required %@",SchemaPathPart(k)]));
  for(id k in v){if(![k isKindOfClass:NSString.class])FAIL(@"key");id p=props[k];if(p){if(!CHILD(v[k],p,k))return NO;}else if([s[@"additionalProperties"]isEqual:@NO])FAIL(([NSString stringWithFormat:@"extra %@",SchemaPathPart(k)]));}
 }
 return YES;
}
#undef FAIL
#undef CHILD
BOOL CGXAPISchemaCheck(id v,NSDictionary*s,NSDictionary*types){@try{NSUInteger budget=131072;BOOL failed=NO;NSMutableArray*path=[NSMutableArray array];return Check(v,s,types,0,&budget,path,&failed);}@catch(NSException*e){(void)e;return NO;}}

// Shared by stream validation and native history recovery. No regex compilation
// or temporary strings in the per-message path.
BOOL CGXIsUUIDString(id value) {
    if (![value isKindOfClass:NSString.class] || [value length] != 36) return NO;
    unichar characters[36];
    [value getCharacters:characters range:NSMakeRange(0,36)];
    for (NSUInteger i=0; i<36; i++) {
        unichar c=characters[i];
        if (i==8 || i==13 || i==18 || i==23) {
            if (c!='-') return NO;
        } else if (!((c>='0' && c<='9') || (c>='a' && c<='f') || (c>='A' && c<='F'))) return NO;
    }
    return YES;
}

static NSString *CanonicalJSON(id v) {
    if ([v isKindOfClass:NSDictionary.class]) {
        NSMutableArray *rows=[NSMutableArray array];
        for (NSString *k in [[v allKeys] sortedArrayUsingSelector:@selector(compare:)]) [rows addObject:[NSString stringWithFormat:@"%@:%@",CanonicalJSON(k),CanonicalJSON(v[k])]];
        return [NSString stringWithFormat:@"{%@}",[rows componentsJoinedByString:@","]];
    }
    if ([v isKindOfClass:NSArray.class]) { NSMutableArray *a=[NSMutableArray array]; for (id item in v) [a addObject:CanonicalJSON(item)]; return [NSString stringWithFormat:@"[%@]",[a componentsJoinedByString:@","]]; }
    NSData *d=[NSJSONSerialization dataWithJSONObject:@[v] options:0 error:NULL]; NSString *s=[[[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] autorelease];
    return s.length>=2?[s substringWithRange:NSMakeRange(1,s.length-2)]:nil;
}
NSString *CGXJSONDigest(id value) {
    if (!CGXAPIJSONSnapshot(value,1024*1024)) return nil;
    NSData *data=[CanonicalJSON(value) dataUsingEncoding:NSUTF8StringEncoding]; if (!data) return nil;
    unsigned char bytes[CC_SHA256_DIGEST_LENGTH]; CC_SHA256(data.bytes,(CC_LONG)data.length,bytes); NSMutableString *s=[NSMutableString string];
    for (NSUInteger i=0;i<sizeof(bytes);i++) [s appendFormat:@"%02x",bytes[i]]; return s;
}
