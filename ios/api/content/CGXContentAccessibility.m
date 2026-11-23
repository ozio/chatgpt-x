#import "CGXContentAccessibility.h"
#import "../../localization/CGXLocalization.h"
#import "../CGXAPISchema.h"

static id Fail(NSError**e,NSString*code){if(e)*e=CGXAPIError(code,@"none");return nil;}
static BOOL Text(id v,NSUInteger n){return[v isKindOfClass:NSString.class]&&[v length]&&[v length]<=n&&[v rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound;}
NSArray*CGXAccessibleContent(NSDictionary*p,NSError**error){
 if(![p isKindOfClass:NSDictionary.class]||!Text(p[@"messageId"],96)||![p[@"blocks"]isKindOfClass:NSArray.class]||[p[@"blocks"]count]>2048)return Fail(error,@"invalid_request");NSMutableArray*out=[NSMutableArray array];NSUInteger n=0;
 for(id value in p[@"blocks"]){if(![value isKindOfClass:NSDictionary.class]||![value[@"text"]isKindOfClass:NSString.class]||[value[@"text"]length]>200000)return Fail(error,@"invalid_request");NSString*kind=value[@"kind"],*text=value[@"text"],*label=text,*hint=@"",*trait=@"text",*action=@"none";
  if([kind isEqual:@"link"]||[kind isEqual:@"citation"]){if(!Text(value[@"url"],4096))return Fail(error,@"invalid_request");NSURL*u=[NSURL URLWithString:value[@"url"]];if(![@[@"http",@"https"]containsObject:u.scheme.lowercaseString]||!u.host.length||u.user||u.password)return Fail(error,@"invalid_request");label=text.length?text:value[@"url"];trait=@"link";action=@"open";hint=CGXL(@"Open link");}
  else if([kind isEqual:@"image"]){label=text.length?text:CGXL(@"Image");trait=@"image";}
  else if([kind isEqual:@"code"]){label=text.length?text:CGXL(@"Empty code block");hint=CGXL(@"Code block");action=@"copy";}
  else if(![kind isEqual:@"paragraph"])return Fail(error,@"invalid_request");if(!label.length)continue;
  [out addObject:@{@"id":[NSString stringWithFormat:@"%@:part:%lu",p[@"messageId"],(unsigned long)n++],@"label":label,@"hint":hint,@"traits":@[trait],@"action":action}];
 }return[[out copy]autorelease];
}
NSDictionary*CGXAccessibleControl(NSString*identifier,NSString*label,NSString*hint,NSString*action,BOOL enabled,BOOL selected,NSError**error){
 if(!Text(identifier,128)||!Text(label,200000)||![hint isKindOfClass:NSString.class]||hint.length>2000||![@[@"activate",@"copy",@"open",@"remove",@"replace"]containsObject:action])return Fail(error,@"invalid_request");NSMutableArray*traits=[NSMutableArray arrayWithObject:@"button"];if(!enabled)[traits addObject:@"disabled"];if(selected)[traits addObject:@"selected"];return @{@"id":identifier,@"label":label,@"hint":hint,@"traits":traits,@"action":action};
}
