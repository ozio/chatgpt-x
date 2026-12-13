#import "CGXAPIWire.h"
#import "CGXAPISchema.h"
#import <CoreFoundation/CoreFoundation.h>
#import <CommonCrypto/CommonDigest.h>
#include <math.h>
#include <string.h>

NSString *const CGXAPIWireErrorDomain=@"CGXAPIWire";
/* These limits apply before Foundation parses JSON and again after each patch.
 * Model UI code is never executed. Only bounded data fields are projected. */
/* A whole document may be as large as the HTTP client accepts (8 MB): a long chat
 * with several visual answers passes 2 MB and 32,768 values. One array or object
 * still holds at most WVALUES. */
/* One SSE frame may take 2 MB: a visual answer's whole script (at most WTEXT
 * characters, under 1.6 MB even fully escaped) arrives in one. A stream stays
 * within 8 MB, as a whole document does. */
static const NSUInteger WJSON=8388608, WFRAME=2097152, WSTREAM=8388608, WDOCVALUES=262144;
static const NSUInteger WDEPTH=32, WVALUES=32768, WNODES=2048, WTEXT=262144, WCONTEXTS=64;
static id WNull(void) { return [NSNull null]; }
static BOOL WDict(id x) { return [x isKindOfClass:[NSDictionary class]]; }
static BOOL WArray(id x) { return [x isKindOfClass:[NSArray class]]; }
static BOOL WString(id x,NSUInteger cap) { return [x isKindOfClass:[NSString class]] && [x length]<=cap; }
static BOOL WBool(id x) { return x && CFGetTypeID((CFTypeRef)x)==CFBooleanGetTypeID(); }
static BOOL WNumber(id x) { return [x isKindOfClass:[NSNumber class]] && !WBool(x) && isfinite([x doubleValue]); }
static BOOL WInteger(id x,NSUInteger cap) { return WNumber(x) && [x doubleValue]>=0 && [x doubleValue]<=cap && floor([x doubleValue])==[x doubleValue]; }
static BOOL WUUID(id x) {
    if (!WString(x,36) || [x length]!=36) return NO;
    for (NSUInteger i=0;i<36;i++) { unichar c=[x characterAtIndex:i];
        if (i==8 || i==13 || i==18 || i==23) {if(c!='-') return NO;}
        else if (!((c>='0'&&c<='9') || (c>='a'&&c<='f') || (c>='A'&&c<='F'))) return NO;
    } return YES;
}
static BOOL WNodeID(id x) { return WUUID(x) || [x isEqual:@"client-created-root"]; }
static BOOL WFileID(id x) {
    if(!WString(x,105)||![x hasPrefix:@"file_"]||[x length]<=5)return NO;
    for(NSUInteger i=5;i<[x length];i++){unichar c=[x characterAtIndex:i];if(!((c>='a'&&c<='z')||(c>='A'&&c<='Z')||(c>='0'&&c<='9')||c=='_'||c=='-'))return NO;}
    return YES;
}
/* The source line of the last check that rejected wire data: a number, never
 * content, so diagnostics can say which rule an unknown shape broke. */
static volatile int WLastFailureLine;
int CGXAPIWireLastFailureLine(void){return WLastFailureLine;}
static volatile int WVisualsDropped;
int CGXAPIWireVisualsDropped(void){return WVisualsDropped;}
#define WFail(error,code) WFailAt(error,code,__LINE__)
static id WFailAt(NSError **error,NSInteger code,int line) {
    WLastFailureLine=line;
    /* Fixed descriptions only: never attach JSON parser errors, paths, IDs,
     * upstream error objects, URLs or response data. */
    static NSString *const messages[]={@"Invalid wire data",@"Wire limit exceeded",@"Invalid conversation graph",@"Invalid stream data",@"Unsupported stream encoding",@"Upstream stream error",@"Incomplete stream",@"Wire identity mismatch"};
    if(error) *error=[NSError errorWithDomain:CGXAPIWireErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey:messages[(code>=1&&code<=8)?code-1:0]}];
    return nil;
}
/* Every high surrogate is followed by a low one and no low one stands alone.
 * The whole state is checked after each patch, so read in blocks, not per character. */
static BOOL WUnicode(NSString *s) {
    NSUInteger count=[s length];unichar buffer[256];BOOL high=NO;
    for(NSUInteger at=0;at<count;at+=256) {NSUInteger take=MIN((NSUInteger)256,count-at);[s getCharacters:buffer range:NSMakeRange(at,take)];
        for(NSUInteger i=0;i<take;i++) {unichar c=buffer[i];
            if(high) {if(!CFStringIsSurrogateLowCharacter(c)) return NO;high=NO;}
            else if(CFStringIsSurrogateHighCharacter(c)) high=YES;
            else if(CFStringIsSurrogateLowCharacter(c)) return NO;
        }
    } return !high;
}
static BOOL WTree(id x,NSUInteger depth,NSUInteger *count) {
    if(depth>WDEPTH || ++*count>WDOCVALUES) return NO;
    if([x isKindOfClass:[NSString class]]) return WString(x,WTEXT)&&WUnicode(x);
    if(x==WNull() || WBool(x) || WNumber(x)) return YES;
    if(WArray(x)) {if([x count]>WVALUES) return NO;for(id v in x) if(!WTree(v,depth+1,count)) return NO;return YES;}
    if(WDict(x)) {if([x count]>WVALUES) return NO;for(id k in x) if(!WString(k,512)||!WUnicode(k)||!WTree([x objectForKey:k],depth+1,count)) return NO;return YES;}
    return NO;
}
static BOOL WJSONBounds(NSData *data,NSUInteger cap) {
    if(![data isKindOfClass:[NSData class]] || ![data length] || [data length]>cap) return NO;
    NSString *text=[[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
    if(!text || !WUnicode(text)) return NO;
    const unsigned char *p=[data bytes];NSUInteger depth=0,keyStart=NSNotFound,containers=0;BOOL quoted=NO,escape=NO;
    NSMutableArray *keys=[NSMutableArray array],*expectKey=[NSMutableArray array];
    for(NSUInteger i=0;i<[data length];i++) {unsigned char c=p[i];
        if(quoted) {if(escape) escape=NO;else if(c=='\\') escape=YES;else if(c=='"') {
            quoted=NO;
            if(keyStart!=NSNotFound) {
                if(i-keyStart>4096)return NO;
                NSData *encoded=[NSData dataWithBytes:p+keyStart length:i-keyStart+1];
                id key=[NSJSONSerialization JSONObjectWithData:encoded options:NSJSONReadingAllowFragments error:NULL];
                NSMutableSet *seen=[keys lastObject];
                if(!WString(key,512)||!WUnicode(key)||[seen containsObject:key])return NO;
                [seen addObject:key];expectKey[[expectKey count]-1]=@NO;keyStart=NSNotFound;
            }
        }}
        else if(c=='"') {quoted=YES;if([keys count]&&[keys lastObject]!=WNull()&&[[expectKey lastObject]boolValue])keyStart=i;}
        else if(c=='[' || c=='{') {if(++depth>WDEPTH||++containers>WDOCVALUES) return NO;[keys addObject:c=='{'?[NSMutableSet set]:WNull()];[expectKey addObject:@(c=='{')];}
        else if(c==']' || c=='}') {if(!depth) return NO;depth--;[keys removeLastObject];[expectKey removeLastObject];}
        else if(c==','&&[keys count]&&[keys lastObject]!=WNull())expectKey[[expectKey count]-1]=@YES;
    } return !quoted&&!depth;
}
static id WJSONRead(NSData *data,NSUInteger cap,NSError **error) {
    if(![data isKindOfClass:[NSData class]])return WFail(error,1);
    if(!WJSONBounds(data,cap)) return WFail(error,[data length]>cap?2:1);
    id x=[NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers|NSJSONReadingAllowFragments error:NULL];
    NSUInteger count=0;if(!x || !WTree(x,0,&count)) return WFail(error,1);return x;
}
static id WOptional(id x) { return x?:WNull(); }
static BOOL WOptionalString(id x,NSUInteger cap) {return !x||x==WNull()||WString(x,cap);}
static BOOL WOptionalNumber(id x) {return !x||x==WNull()||WNumber(x);}
static BOOL WOptionalBool(id x) {return !x||x==WNull()||WBool(x);}
static NSInteger WDigits(const unichar *s,NSUInteger start,NSUInteger length) {
    NSInteger value=0;
    for(NSUInteger i=start;i<start+length;i++){if(s[i]<'0'||s[i]>'9')return -1;value=value*10+s[i]-'0';}
    return value;
}
/* History/search use both epoch numbers and RFC3339 strings. Parse the latter
 * without locale, date-formatter leniency or the 32-bit time_t range. Strings
 * require an explicit offset, Gregorian year1..9999 and at most9 fraction
 * digits; leap seconds are explicitly unsupported by this POSIX projection.
 * RFC3339 -00:00 still identifies UTC, with unknown original local offset. */
static id WTimestamp(id value) {
    if(!value||value==WNull())return WNull();if(WNumber(value))return value;
    if(!WString(value,35)||[value length]<20)return nil;
    NSUInteger length=[value length];unichar s[35];[value getCharacters:s range:NSMakeRange(0,length)];
    if(s[4]!='-'||s[7]!='-'||(s[10]!='T'&&s[10]!='t')||s[13]!=':'||s[16]!=':')return nil;
    NSInteger year=WDigits(s,0,4),month=WDigits(s,5,2),day=WDigits(s,8,2),hour=WDigits(s,11,2),minute=WDigits(s,14,2),second=WDigits(s,17,2);
    if(year<1||month<1||month>12||day<1||hour<0||hour>23||minute<0||minute>59||second<0||second>59)return nil;
    BOOL leap=year%4==0&&(year%100!=0||year%400==0);
    static const NSInteger monthDays[]={31,28,31,30,31,30,31,31,30,31,30,31};
    if(day>monthDays[month-1]+(month==2&&leap?1:0))return nil;
    NSUInteger cursor=19,digits=0;double fraction=0,scale=10;
    if(s[cursor]=='.'){
        cursor++;while(cursor<length&&s[cursor]>='0'&&s[cursor]<='9'){
            if(++digits>9)return nil;fraction+=(s[cursor++]-'0')/scale;scale*=10;
        }if(!digits)return nil;
    }
    NSInteger offset=0;
    if(cursor+1==length&&(s[cursor]=='Z'||s[cursor]=='z')){}
    else if(cursor+6==length&&(s[cursor]=='+'||s[cursor]=='-')&&s[cursor+3]==':'){
        NSInteger oh=WDigits(s,cursor+1,2),om=WDigits(s,cursor+4,2);
        if(oh<0||oh>23||om<0||om>59)return nil;
        offset=(oh*60+om)*60*(s[cursor]=='-'?-1:1);
    }else return nil;
    /* Proleptic Gregorian day arithmetic stays bounded and works on ARMv7. */
    long long prior=year-1;
    long long days=365LL*(year-1970)+(prior/4-prior/100+prior/400)-(1969/4-1969/100+1969/400)+day-1;
    for(NSInteger m=1;m<month;m++)days+=monthDays[m-1]+(m==2&&leap?1:0);
    double epoch=(double)(days*86400LL+hour*3600+minute*60+second-offset)+fraction;
    return isfinite(epoch)?@(epoch):nil;
}
static NSDictionary *WHistoryItem(id item,NSError **error) {
    if(!WDict(item)||!WUUID(item[@"id"])||!WString(item[@"title"],4096)||!WOptionalBool(item[@"is_archived"])||
       (item[@"current_node"]&&item[@"current_node"]!=WNull()&&!WNodeID(item[@"current_node"]))) return WFail(error,1);
    id updated=WTimestamp(item[@"update_time"]);if(!updated)return WFail(error,1);
    return @{@"id":item[@"id"],@"title":item[@"title"],@"updatedAt":updated,@"currentNode":WOptional(item[@"current_node"]),@"archived":@([item[@"is_archived"] isEqual:@YES])};
}
NSDictionary *CGXAPIWireHistory(NSData *data,NSUInteger offset,NSUInteger limit,NSError **error) {
    if(error)*error=nil;
    if(offset>10000||limit<1||limit>100)return WFail(error,1);
    id root=WJSONRead(data,WJSON,error);if(!root)return nil;
    if(!WDict(root)||!WArray(root[@"items"])||[root[@"items"] count]>limit||!WInteger(root[@"total"],1000000)||!WInteger(root[@"offset"],10000)||!WInteger(root[@"limit"],100)||
       [root[@"offset"] unsignedIntegerValue]!=offset||[root[@"limit"] unsignedIntegerValue]!=limit||([root[@"items"] count]&&[root[@"total"] unsignedIntegerValue]<offset+[root[@"items"] count]))return WFail(error,1);
    NSMutableArray *items=[NSMutableArray array];NSMutableSet *seen=[NSMutableSet set];
    for(id raw in root[@"items"]) {NSDictionary *item=WHistoryItem(raw,error);if(!item)return nil;NSString *identifier=[item[@"id"] lowercaseString];if([seen containsObject:identifier])return WFail(error,1);[seen addObject:identifier];[items addObject:item];}
    NSUInteger next=offset+[items count],total=[root[@"total"] unsignedIntegerValue];
    if(next<total && ![items count])return WFail(error,1);
    return @{@"items":items,@"offset":@(offset),@"limit":@(limit),@"total":@(total),@"nextToken":next<total?[NSString stringWithFormat:@"offset:%lu",(unsigned long)next]:WNull()};
}

/* A normalized part contains only inert data from a narrow allowlist. Unknown
 * content has an explicit marker; it cannot disappear or become executable UI. */
// A search picture of an image_v2 or image_group reference: its page, picture and
// thumbnail addresses, title and size. Anything else in it is left behind.
static NSDictionary *WImage(id raw) {
    if(WDict(raw)&&WDict(raw[@"image_result"]))raw=raw[@"image_result"];
    if(!WDict(raw))return nil;
    NSMutableDictionary *image=[NSMutableDictionary dictionary];
    for(NSString *key in @[@"url",@"content_url",@"thumbnail_url",@"title",@"attribution"])if(WString(raw[key],4096)&&[raw[key] length])image[key]=raw[key];
    for(NSString *key in @[@"content_size",@"thumbnail_size"]) {
        id size=raw[key];id w=nil,h=nil;
        if(WDict(size)){w=size[@"width"];h=size[@"height"];}else if(WArray(size)&&[size count]==2){w=size[0];h=size[1];}
        if(WInteger(w,100000)&&WInteger(h,100000)&&[w integerValue]>0&&[h integerValue]>0)image[[key isEqual:@"content_size"]?@"width":@"thumbnail_width"]=w,image[[key isEqual:@"content_size"]?@"height":@"thumbnail_height"]=h;
    }
    return image[@"content_url"]||image[@"thumbnail_url"]?image:nil;
}
// One reference. A field of the wrong type or size is left out, and a reference
// that cannot stand (a file reference without a file ID) returns nil: the caller
// drops it alone and keeps the message, so one odd reference never hides an answer.
static NSDictionary *WReference(id raw,NSString *kind,NSError **error) {
    if(!WDict(raw))return WFail(error,1);
    if([kind isEqual:@"asset"]&&raw[@"id"]&&!WFileID(raw[@"id"]))return WFail(error,1);
    NSMutableDictionary *result=[NSMutableDictionary dictionary];
    // A suggested follow-up (followup_a and its kin) keeps its prompt, kind and placement.
    for(NSString *key in @[@"id",@"title",@"url",@"name",@"mime_type",@"asset_pointer",@"matched_text",@"type",@"content_type",@"reference_id",@"alt",@"layout",@"attribution",@"prompt_text",@"followup_kind",@"presentation_mode"]) {
        id value=raw[key];if(!value||value==WNull())continue;
        if(WString(value,[key isEqual:@"matched_text"]||[key isEqual:@"alt"]?WTEXT:4096))result[key]=value;
    }
    for(NSString *key in @[@"start_idx",@"end_idx",@"size",@"width",@"height"]) {id v=raw[key];if(v&&v!=WNull()&&WInteger(v,1073741824))result[key]=v;}
    // A page's excerpt and publication date (seconds since 1970 or an ISO date) for Sources.
    if(WString(raw[@"snippet"],8192)&&[raw[@"snippet"] length])result[@"snippet"]=raw[@"snippet"];
    id published=raw[@"pub_date"];
    if([published isKindOfClass:NSNumber.class]&&CFGetTypeID((CFTypeRef)published)!=CFBooleanGetTypeID()&&[published doubleValue]>0&&[published doubleValue]<4102444800.0)result[@"pub_date"]=published;
    else if(WString(published,64)&&[published length])result[@"pub_date"]=published;
    if(result[@"start_idx"]&&result[@"end_idx"]&&[result[@"end_idx"] unsignedIntegerValue]<[result[@"start_idx"] unsignedIntegerValue]){[result removeObjectForKey:@"start_idx"];[result removeObjectForKey:@"end_idx"];}
    if(WArray(raw[@"images"])) {
        NSMutableArray *images=[NSMutableArray array];
        for(id item in raw[@"images"]){if(images.count>=24)break;NSDictionary *image=WImage(item);if(image)[images addObject:image];}
        if(images.count)result[@"images"]=images;
    }
    // A list of links (nav_list: news and pages) or one link preview (tldr): their titles,
    // addresses, sites and snippets, for a readable list in place of the marker.
    if([raw[@"type"]isEqual:@"nav_list"]||[raw[@"type"]isEqual:@"tldr"]) {
        NSArray *rows=[raw[@"type"]isEqual:@"tldr"]?@[raw]:(WArray(raw[@"items"])?raw[@"items"]:@[]);NSMutableArray *links=[NSMutableArray array];
        for(id item in rows){if(links.count>=12)break;if(!WDict(item))continue;NSMutableDictionary *link=[NSMutableDictionary dictionary];
            for(NSString *key in @[@"title",@"display_title",@"page_title",@"url",@"attribution",@"snippet",@"pub_date"]){id v=item[key];if(WString(v,[key isEqual:@"snippet"]?2000:4096)&&[v length])link[key]=v;}
            if(!link[@"title"])link[@"title"]=link[@"display_title"]?:link[@"page_title"];[link removeObjectForKey:@"display_title"];[link removeObjectForKey:@"page_title"];
            if(link[@"url"]||link[@"title"])[links addObject:link];}
        if(links.count)result[@"links"]=links;
    }
    id ref=raw[@"ref_id"];
    if(WString(ref,128))result[@"id"]=ref;
    else if(WDict(ref)&&WInteger(ref[@"turn_index"],1000000000)&&WInteger(ref[@"ref_index"],1000000000)&&[@[@"search",@"view",@"news"]containsObject:ref[@"ref_type"]])result[@"id"]=[NSString stringWithFormat:@"turn%@%@%@",ref[@"turn_index"],ref[@"ref_type"],ref[@"ref_index"]];
    if(!result[@"id"]&&result[@"reference_id"])result[@"id"]=result[@"reference_id"];
    return @{@"kind":kind,@"data":result};
}
static BOOL WPublicImageMessage(NSDictionary *m);
// Menu hints contain presence/identity only, never question bodies or tool parameters.
// The authoritative history branch decides whether a request is still pending.
static BOOL WPendingQuestions(NSDictionary *m) {
    if(!WDict(m)||!WPublicImageMessage(m)||![m[@"author"][@"role"]isEqual:@"assistant"])return NO;
    NSDictionary *meta=WDict(m[@"metadata"])?m[@"metadata"]:nil;
    NSDictionary *q=WDict(meta[@"codex_request_user_input_async"])?meta[@"codex_request_user_input_async"]:nil;
    if(q) {
        if(!WString(q[@"item_id"],128)||![q[@"item_id"]length]||!WArray(q[@"questions"])||![q[@"questions"]count]||[q[@"questions"]count]>20)return NO;
        for(id row in q[@"questions"]) { if(!WDict(row)||!WString(row[@"title"],4000)||![row[@"title"]length])return NO;id options=row[@"options"];if(options&&(!WArray(options)||[options count]>20))return NO;for(id option in options)if(!WString(option,1000)||![option length])return NO; }
        return YES;
    }
    if(meta[@"codex_request_user_input"]||meta[@"codex_request_user_input_async"]||![m[@"status"]isEqual:@"finished_successfully"]||![@[@"text",@"multimodal_text"]containsObject:m[@"content"][@"content_type"]])return NO;
    NSArray *refs=meta[@"content_references"];if(!WArray(refs)||refs.count>128)return NO;NSUInteger widgets=0;
    for(id ref in refs) {
        if(!WDict(ref)||![ref[@"type"]isEqual:@"client_defined_widget"]||![ref[@"category"]isEqual:@"ask_user_input"])continue;
        if(++widgets>1||!WDict(ref[@"data"]))return NO;NSDictionary *data=ref[@"data"];NSArray *questions=data[@"questions"];
        if(data[@"codex_request_user_input"]||data[@"widget_variant"]||!WArray(questions)||!questions.count||questions.count>20)return NO;
        for(id question in questions) {
            if(!WDict(question)||!WString(question[@"question"],4000)||![question[@"question"]length]||![@[@"single_select",@"multi_select"]containsObject:question[@"type"]]||!WOptionalBool(question[@"allow_custom_text"]))return NO;
            id options=question[@"options"];if(!WArray(options)||[options count]<2||[options count]>10)return NO;NSMutableSet *seen=[NSMutableSet set];
            for(id option in options){if(!WString(option,1000)||![option length]||[seen containsObject:option])return NO;[seen addObject:option];}
        }
    }
    return widgets==1;
}
static BOOL WPendingApproval(NSDictionary *m) {
    if(!WDict(m)||!WPublicImageMessage(m))return NO;
    NSDictionary *meta=WDict(m[@"metadata"])?m[@"metadata"]:nil,*plugin=WDict(meta[@"jit_plugin_data"])?meta[@"jit_plugin_data"]:nil;
    if(!plugin){NSDictionary *e=WDict(meta[@"elicitation_metadata"])?meta[@"elicitation_metadata"]:nil;plugin=WDict(e[@"plugin_data"])?e[@"plugin_data"]:nil;}
    NSDictionary *request=WDict(plugin[@"from_server"])?plugin[@"from_server"]:nil,*body=WDict(request[@"body"])?request[@"body"]:nil;
    if(![m[@"author"][@"role"]isEqual:@"tool"]||![@[@"confirm_action",@"approve_tool_in_context_scope"]containsObject:request[@"type"]?:@""]||body[@"codex_mcp_elicitation"]||!WArray(body[@"actions"])||[body[@"actions"]count]>32)return NO;
    BOOL actionable=NO;for(id action in body[@"actions"]){if(!WDict(action))return NO;for(NSString *key in @[@"allow_once",@"allow",@"deny"]){id v=action[key];if(!WDict(v))continue;id target=v[@"target_message_id"];if(target&&!WUUID(target))return NO;if(WUUID(target)&&(![action[@"name"]isEqual:@"approve_for_me"]||[key isEqual:@"deny"]))actionable=YES;}}
    return actionable;
}
static BOOL WResearchReport(NSDictionary *m) {
    NSDictionary *meta=WDict(m[@"metadata"])?m[@"metadata"]:nil;
    // A research mode or ordinary citations do not prove that a report exists.
    if([m[@"content"][@"content_type"]isEqual:@"deep_research_report"]||[meta[@"library_artifact_type"]isEqual:@"deep_research_report"])return YES;
    id attachments=meta[@"attachments"];if(!WArray(attachments)||[attachments count]>256)return NO;
    for(id file in attachments)if(WDict(file)&&[file[@"library_artifact_type"]isEqual:@"deep_research_report"])return YES;
    return NO;
}
static void WAddMenuContext(NSMutableArray *rows,NSUInteger index,NSDictionary *context) {
    if([rows[index][@"parts"]count]>=1000)return;
    NSMutableDictionary *row=[[rows[index]mutableCopy]autorelease];
    row[@"parts"]=[row[@"parts"]arrayByAddingObject:@{@"kind":@"context",@"data":context}];rows[index]=row;
}
static NSString *WReasoningSummary(NSDictionary *m);
// The readable Markdown of a content type that is not text: nil when it has none.
static NSString *WReadableContent(NSDictionary *content,NSString *type) {
    NSString *(^field)(NSString *)=^NSString *(NSString *k){id v=content[k];return WString(v,WTEXT)&&[[v stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]length]?v:nil;};
    if([type isEqual:@"code"]&&field(@"text")) {
        NSString *language=WString(content[@"language"],64)&&![content[@"language"] isEqual:@"unknown"]?content[@"language"]:@"";
        NSString *fence=@"```";while([field(@"text") rangeOfString:fence].location!=NSNotFound)fence=[fence stringByAppendingString:@"`"];
        return [NSString stringWithFormat:@"%@%@\n%@\n%@",fence,[language stringByReplacingOccurrencesOfString:@"`" withString:@""],field(@"text"),fence];
    }
    if([type isEqual:@"system_error"]&&field(@"text"))return field(@"text");
    if([type isEqual:@"tether_quote"]&&field(@"text")) {
        NSMutableString *q=[NSMutableString string];
        for(NSString *line in [field(@"text") componentsSeparatedByString:@"\n"])[q appendFormat:@"> %@\n",line];
        NSString *title=field(@"title")?:field(@"domain");if(title)[q appendFormat:@"\n— %@",title];
        return q;
    }
    if([type isEqual:@"tether_browsing_display"])return field(@"summary")?:field(@"result");
    return nil;
}
static NSDictionary *WMessage(id message,NSString *nodeID,NSError **error) {
    if(!WDict(message)||!WUUID(message[@"id"])||!WDict(message[@"author"])||!WString(message[@"author"][@"role"],64)||!WDict(message[@"content"])||
       !WString(message[@"content"][@"content_type"],128)||!WOptionalString(message[@"recipient"],256)||!WOptionalString(message[@"channel"],64)||!WOptionalString(message[@"status"],128)||!WOptionalBool(message[@"end_turn"])||!WOptionalNumber(message[@"create_time"]))return WFail(error,1);
    id metadata=message[@"metadata"];if(metadata&&metadata!=WNull()&&!WDict(metadata))return WFail(error,1);
    if(metadata==WNull()||!metadata)metadata=@{};
    if(!WOptionalBool(metadata[@"is_visually_hidden_from_conversation"])||!WOptionalString(metadata[@"model_slug"],256))return WFail(error,1);
    NSString *role=message[@"author"][@"role"],*channel=message[@"channel"],*type=message[@"content"][@"content_type"];
    if(([role isEqual:@"assistant"]&&[message[@"recipient"]isKindOfClass:NSString.class]&&[message[@"recipient"]length]&&![message[@"recipient"]isEqual:@"all"])||!([role isEqual:@"user"]||[role isEqual:@"assistant"]) || (channel&&channel!=(id)WNull()&&![channel isEqual:@"final"]) || [metadata[@"is_visually_hidden_from_conversation"] isEqual:@YES] ||
       [@[@"reasoning_recap",@"reasoning",@"model_editable_context",@"thoughts"] containsObject:type]) return @{};
    NSMutableArray *parts=[NSMutableArray array];NSMutableString *text=[NSMutableString string];id values=message[@"content"][@"parts"];
    if([type isEqual:@"text"]||[type isEqual:@"multimodal_text"]) {
        if(!WArray(values)||[values count]>512)return WFail(error,1);
        // A picture between an assistant's paragraphs keeps its place: the text gets a private
        // marker (\uE200part\uE202<n>\uE201) and the picture's part names it as its anchor.
        BOOL anchors=NO;if([role isEqual:@"assistant"])for(id value in values)if(WString(value,WTEXT)&&[[value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]length])anchors=YES;
        for(id value in values) {
            if(WString(value,WTEXT)) {if([text length]+[value length]>WTEXT)return WFail(error,2);[text appendString:value];[parts addObject:@{@"kind":@"text",@"text":value}];}
            else if(WDict(value)) {
                NSString *contentType=value[@"content_type"];if(!WString(contentType,128))return WFail(error,1);
                NSDictionary *part=nil;
                if([contentType isEqual:@"image_asset_pointer"]) {if(!WString(value[@"asset_pointer"],4096)||![value[@"asset_pointer"] length])return WFail(error,1);part=WReference(value,@"asset",error);
                    if(part&&anchors&&text.length+16<WTEXT){NSString *anchor=[NSString stringWithFormat:@"\uE200part\uE202%lu\uE201",(unsigned long)parts.count];[text appendString:anchor];NSMutableDictionary *anchored=[[part mutableCopy]autorelease],*data=[[part[@"data"] mutableCopy]autorelease];data[@"anchor"]=anchor;anchored[@"data"]=data;part=anchored;}}
                else if([contentType isEqual:@"audio_transcription"]) {NSString*spoken=value[@"text"];if(!WString(spoken,WTEXT))return WFail(error,1);if(text.length+spoken.length>WTEXT)return WFail(error,2);[text appendString:spoken];part=@{@"kind":@"text",@"text":spoken};}
                else part=@{@"kind":@"unsupported",@"type":contentType};
                if(!part)return nil;[parts addObject:part];
            } else return WFail(error,1);
        }
    } else {
        // Other content types with a safe readable form: code, a public error, a quoted page,
        // a browsing summary. Anything else stays a bounded placeholder.
        NSString *readable=WReadableContent(message[@"content"],type);
        if(readable.length){[text appendString:readable];[parts addObject:@{@"kind":@"text",@"text":readable}];}
        else [parts addObject:@{@"kind":@"unsupported",@"type":type}];
    }
    for(NSString *key in @[@"citations",@"content_references",@"attachments"]) {
        id references=metadata[key];if(!references||references==WNull())continue;
        if(!WArray(references))return WFail(error,1);
        if([references count]>256)references=[references subarrayWithRange:NSMakeRange(0,256)];
        for(id raw in references) {if(!WDict(raw))continue;NSString *kind=([key isEqual:@"attachments"]||[raw[@"type"] isEqual:@"file"])?@"asset":@"citation";
            NSDictionary *part=WReference(raw,kind,NULL);if(!part)continue; // this reference alone is dropped
            // A group of pages (grouped_webpages, nav lists) and the footnote's source list:
            // one citation per page, each keeping the marker it belongs to.
            NSArray *items=WArray(raw[@"items"])?raw[@"items"]:[raw[@"type"] isEqual:@"sources_footnote"]&&WArray(raw[@"sources"])?raw[@"sources"]:nil;
            if([kind isEqual:@"citation"]&&items) {
                for(id item in items){if(!WDict(item)||parts.count>=1024)continue;NSMutableDictionary *source=[[item mutableCopy]autorelease];source[@"matched_text"]=raw[@"matched_text"]?:@"";if(!WString(source[@"type"],64))source[@"type"]=raw[@"type"]?:@"webpage";NSDictionary *nested=WReference(source,kind,NULL);if(nested)[parts addObject:nested];}
                if(part[@"alt"]||part[@"images"]||part[@"data"][@"links"])[parts addObject:part]; // the group itself: a list of links goes in place of its marker
            }else [parts addObject:part];}
    }
    // "Visual" answers: their layout arrives as a compiled DIL script (metadata.model_dil_v2.code)
    // that iOS 6 cannot run, so the text holds raw layout and template markup. The server also
    // sends the same answer as Markdown for such clients; it replaces the text parts.
    NSDictionary *dil=WDict(metadata[@"model_dil_v2"])?metadata[@"model_dil_v2"]:nil;id fallback=dil[@"fallbackMarkdown"];
    if([role isEqual:@"assistant"]&&text.length&&WString(fallback,WTEXT)&&[fallback length]&&(!dil[@"fallbackMarkdownVersion"]||[dil[@"fallbackMarkdownVersion"]isEqual:@1])) {
        NSMutableArray *kept=[NSMutableArray array];BOOL put=NO;
        for(NSDictionary *p in parts){if([p[@"kind"]isEqual:@"text"]){if(!put)[kept addObject:@{@"kind":@"text",@"text":fallback}];put=YES;}else [kept addObject:p];}
        [parts setArray:kept];[text setString:fallback];
    }
    // The script itself goes along as a "visual" part: the kit runs it natively (CGXDILScript) and
    // shows the fallback above when it cannot. Charts it embeds are content references
    // (clientDefinedWidgets[id].refIndex → content_references[refIndex].data).
    if([role isEqual:@"assistant"]&&WString(dil[@"code"],400000)&&[dil[@"code"] length]) {
        NSMutableDictionary *visual=[NSMutableDictionary dictionaryWithObject:dil[@"code"] forKey:@"code"];
        if(WDict(dil[@"constants"])&&[dil[@"constants"] count]<=20000)visual[@"constants"]=dil[@"constants"];
        if(WDict(dil[@"appData"]))visual[@"appData"]=dil[@"appData"];
        NSArray *references=WArray(metadata[@"content_references"])?metadata[@"content_references"]:nil;NSMutableDictionary *widgets=[NSMutableDictionary dictionary];
        if(WDict(dil[@"clientDefinedWidgets"]))for(id key in dil[@"clientDefinedWidgets"]){NSDictionary *w=WDict(dil[@"clientDefinedWidgets"][key])?dil[@"clientDefinedWidgets"][key]:nil;id index=w[@"refIndex"];
            if(!WString(key,128)||![index isKindOfClass:NSNumber.class]||[index integerValue]<0||(NSUInteger)[index integerValue]>=references.count||widgets.count>=32)continue;
            NSDictionary *reference=references[(NSUInteger)[index integerValue]];if(WDict(reference)&&[reference[@"type"] isEqual:@"client_defined_widget"]&&WDict(reference[@"data"]))widgets[key]=reference[@"data"];}
        if(widgets.count)visual[@"widgets"]=widgets;
        /* Its free-form members are checked as objects of at most 2 MB each (contract
         * MessagePart.data maxBytes), as large as one stream frame: image results make
         * appData large. A larger one would reject the whole conversation, so the answer
         * keeps its fallback text instead, and the drop is counted. */
        BOOL fits=YES;for(NSString *key in @[@"constants",@"appData",@"widgets"]){unsigned long long n=0;if(visual[key]&&!CGXAPIJSONWrittenLength(visual[key],WFRAME,&n))fits=NO;}
        if(fits)[parts addObject:@{@"kind":@"visual",@"data":visual}];else WVisualsDropped++;
    }
    if(parts.count>1000)return WFail(error,2);
    NSMutableDictionary *out=[NSMutableDictionary dictionaryWithDictionary:@{@"id":message[@"id"],@"role":role,@"type":type,@"text":text,@"parts":parts,
        @"status":WOptional(message[@"status"]),@"endTurn":WOptional(message[@"end_turn"]),@"finished":@([message[@"status"] isEqual:@"finished_successfully"]),
        @"createdAt":WOptional(message[@"create_time"]),@"model":WOptional(metadata[@"model_slug"])}];
    if(nodeID)out[@"nodeId"]=nodeID;return out;
}
static BOOL WPublicImageMessage(NSDictionary *m) {
    NSDictionary *meta=WDict(m[@"metadata"])?m[@"metadata"]:nil;
    for(NSString *k in @[@"is_visually_hidden_from_conversation",@"is_visually_hidden_reasoning",@"is_visually_hidden_reasoning_group"])
        if(meta[k] && meta[k]!=WNull() && (![meta[k]isEqual:@NO] || !WBool(meta[k])))return NO;
    return YES;
}
/* A visible tool image is an answer artifact, not tool text. Project ONLY its
 * image pointers into the existing answer DTO. The reciprocal, acyclic graph is
 * validated first; the immediate call and nearest user bind the artifact. SSE
 * cannot make this projection because it has no authoritative parent graph. */
static NSDictionary *WToolImage(NSDictionary *mapping,NSString *key,NSError **error) {
    NSDictionary *node=mapping[key],*m=WDict(node[@"message"])?node[@"message"]:nil,*author=m[@"author"];
    if(!WDict(m)||![author[@"role"]isEqual:@"tool"]||!WString(author[@"name"],128)||![author[@"name"]length]||
       !WPublicImageMessage(m)||![m[@"status"]isEqual:@"finished_successfully"]||
       ![m[@"content"][@"content_type"]isEqual:@"multimodal_text"]||
       (m[@"channel"]&&m[@"channel"]!=WNull()&&![m[@"channel"]isEqual:@"commentary"]&&![m[@"channel"]isEqual:@"final"]))return @{};
    NSDictionary *callNode=mapping[node[@"parent"]],*call=callNode[@"message"];
    BOOL directUser=WDict(call)&&[call[@"author"][@"role"]isEqual:@"user"]&&WPublicImageMessage(call)&&[m[@"channel"]isEqual:@"final"];
    if(!directUser&&(!WDict(call)||![call[@"author"][@"role"]isEqual:@"assistant"]||!WPublicImageMessage(call)||
       ![call[@"channel"]isEqual:@"commentary"]||![call[@"recipient"]isEqual:author[@"name"]]||
       ![@[@"code",@"text"]containsObject:call[@"content"][@"content_type"]]))return @{};
    id cursor=directUser?node[@"parent"]:callNode[@"parent"];BOOL user=NO;
    for(NSUInteger n=0;cursor&&cursor!=WNull()&&n<WNODES;n++){
        NSDictionary *ancestor=mapping[cursor],*message=ancestor[@"message"];
        if([message isKindOfClass:NSDictionary.class]&&[message[@"author"][@"role"]isEqual:@"user"]){user=WPublicImageMessage(message);break;}
        cursor=ancestor[@"parent"];
    }
    if(!user)return @{};
    id values=m[@"content"][@"parts"];if(!WArray(values)||[values count]>16)return WFail(error,1);
    NSMutableArray *parts=[NSMutableArray array];NSMutableSet *files=[NSMutableSet set];
    for(id value in values){
        if(WString(value,WTEXT))continue; // never publish accompanying tool text
        if(!WDict(value)||![value[@"content_type"]isEqual:@"image_asset_pointer"])return @{};
        NSString *pointer=value[@"asset_pointer"],*file=nil;
        if(!WString(pointer,128))return WFail(error,1);
        for(NSString *prefix in @[@"sediment://",@"file-service://"])if([pointer hasPrefix:prefix])file=[pointer substringFromIndex:prefix.length];
        if(!file||!WFileID(file)||[files containsObject:file])return WFail(error,1);
        for(NSString *dimension in @[@"width",@"height"])if(value[dimension]&&!WInteger(value[dimension],100000))return WFail(error,1);
        NSDictionary *part=WReference(value,@"asset",error);if(!part)return nil;
        [files addObject:file];[parts addObject:part];
    }
    if(!parts.count)return @{};
    return @{@"id":m[@"id"],@"nodeId":key,@"role":@"assistant",@"type":@"generated_image",@"text":@"",@"parts":parts,
        @"status":m[@"status"],@"endTurn":WOptional(m[@"end_turn"]),@"finished":@YES,
        @"createdAt":WOptional(m[@"create_time"]),@"model":WNull()};
}
// A code run the answer made with the Python tool and shows: its source and what it printed,
// the same shape as tools.dataAnalysis.result's executions. Private (chain-of-thought) runs and
// hidden messages never count. nil: not a visible run.
static BOOL WPythonName(id s){if(!WString(s,128)||![s length])return NO;NSString*base=[[s componentsSeparatedByString:@"."]objectAtIndex:0];return[@[@"python",@"python_user_visible",@"python_caas",@"python_caas_user_visible"]containsObject:base];}
static BOOL WHiddenRun(NSDictionary *m){NSDictionary*meta=WDict(m[@"metadata"])?m[@"metadata"]:nil;for(NSString*k in @[@"is_visually_hidden_from_conversation",@"is_visually_hidden_reasoning_group",@"is_visually_hidden_reasoning"])if([meta[k]isEqual:@YES])return YES;return NO;}
static NSString *WRunText(id v,NSUInteger max){if(!WString(v,WTEXT))return nil;NSString*s=v;return s.length>max?[[s substringToIndex:max]stringByAppendingString:@"…"]:s;}
static NSMutableDictionary *WRunCall(NSDictionary *m){
    if(!WDict(m)||![m[@"author"][@"role"]isEqual:@"assistant"]||!WPythonName(m[@"recipient"])||WHiddenRun(m))return nil;
    NSDictionary*c=WDict(m[@"content"])?m[@"content"]:@{};NSString*code=nil;
    if([c[@"content_type"]isEqual:@"code"])code=WRunText(c[@"text"],16000);
    else if([c[@"content_type"]isEqual:@"text"]&&WArray(c[@"parts"])&&[c[@"parts"]count]==1)code=WRunText(c[@"parts"][0],16000);
    if(![[code stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]length])return nil;
    return [NSMutableDictionary dictionaryWithDictionary:@{@"id":WUUID(m[@"id"])?m[@"id"]:@"",@"code":code,@"status":@"running",@"output":@[],@"visualizations":@[]}];
}
static void WRunResult(NSMutableDictionary *run,NSDictionary *m){
    NSDictionary*meta=WDict(m[@"metadata"])?m[@"metadata"]:@{},*a=WDict(meta[@"aggregate_result"])?meta[@"aggregate_result"]:nil,*c=WDict(m[@"content"])?m[@"content"]:@{};
    NSMutableArray*out=[NSMutableArray array],*images=[NSMutableArray array];BOOL failed=NO;NSUInteger pictures=0;
    void(^add)(NSString*,id)=^(NSString*kind,id v){NSString*t=WRunText(v,16000);if(t.length&&out.count<32)[out addObject:@{@"kind":kind,@"text":t}];};
    if(a){
        if(WArray(a[@"messages"]))for(id x in a[@"messages"]){if(!WDict(x))continue;
            if([x[@"message_type"]isEqual:@"stream"]&&[@[@"stdout",@"stderr"]containsObject:x[@"stream_name"]?:@""])add(x[@"stream_name"],x[@"text"]);
            else if([x[@"message_type"]isEqual:@"image"]||x[@"image_url"]){pictures++;
                // The picture a run drew: a file of the account, downloaded like an answer's image.
                NSString*u=WString(x[@"image_url"],512)?x[@"image_url"]:nil;NSString*fid=nil;
                for(NSString*scheme in @[@"file-service://",@"sediment://"])if([u hasPrefix:scheme])fid=[u substringFromIndex:scheme.length];
                if(fid.length&&fid.length<=128&&[fid rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_"]invertedSet]].location==NSNotFound&&![images containsObject:fid]&&images.count<16)[images addObject:fid];}}
        add(@"result",a[@"final_expression_output"]);
        for(NSString*k in @[@"in_kernel_exception",@"system_exception"]){NSDictionary*e=WDict(a[k])?a[k]:nil;if(!e)continue;failed=YES;NSMutableString*t=[NSMutableString string];if(WArray(e[@"traceback"]))for(id line in e[@"traceback"])if(WString(line,16000)&&t.length<16000)[t appendString:line];add(@"error",t.length?t:e[@"name"]);}
        NSString*st=WString(a[@"status"],64)?a[@"status"]:@"";if([st hasPrefix:@"failed"])failed=YES;
        run[@"status"]=failed?@"error":[st isEqual:@"running"]?@"running":[st isEqual:@"cancelled"]?@"paused":@"completed";
    }else{
        BOOL err=[@[@"error",@"system_error"]containsObject:c[@"content_type"]?:@""]||[meta[@"is_error"]isEqual:@YES];
        if(err)add(@"error",c[@"traceback"]?:c[@"text"]?:c[@"name"]);else if([c[@"content_type"]isEqual:@"execution_output"])add(@"result",c[@"text"]);
        run[@"status"]=err?@"error":[m[@"status"]isEqual:@"in_progress"]?@"running":@"completed";
    }
    if(WArray(meta[@"ada_visualizations"]))for(id v in meta[@"ada_visualizations"])if(WDict(v)&&[v[@"type"]isEqual:@"chart"]&&[run[@"visualizations"]count]<16)
        run[@"visualizations"]=[run[@"visualizations"]arrayByAddingObject:@{@"type":@"chart",@"title":WString(v[@"title"],240)?v[@"title"]:WNull(),@"artifactId":WNull(),@"data":WNull(),@"available":@NO}];
    run[@"output"]=out;if(pictures)run[@"pictures"]=@(pictures);if(images.count)run[@"images"]=images;
}
// The children of parent (of one role, when given) as variants {index,count,nodes}:
// nil below two. Each variant opens at its newest leaf (the last child each step).
static NSDictionary *WVariants(NSDictionary *mapping,id parent,NSString *onPath,NSString *role) {
    if(!WNodeID(parent)||!WDict(mapping[parent])||!WArray(mapping[parent][@"children"]))return nil;
    NSMutableArray*nodes=[NSMutableArray array];NSUInteger index=NSNotFound;
    for(NSString*child in mapping[parent][@"children"]){NSDictionary*m=mapping[child][@"message"];
        if(role&&(!WDict(m)||![m[@"author"][@"role"]isEqual:role]))continue;if(nodes.count>=32)break;
        if([child isEqual:onPath])index=nodes.count;
        id leaf=child;NSUInteger g=0;while(WArray(mapping[leaf][@"children"])&&[mapping[leaf][@"children"]count]&&g++<WNODES)leaf=[mapping[leaf][@"children"]lastObject];
        [nodes addObject:leaf];}
    if(nodes.count<2||index==NSNotFound)return nil;
    return @{@"index":@(index),@"count":@(nodes.count),@"nodes":nodes};
}
NSDictionary *CGXAPIWireConversation(NSData *data,NSString *expectedID,NSError **error) { return CGXAPIWireConversationAt(data,expectedID,nil,error); }
NSDictionary *CGXAPIWireConversationAt(NSData *data,NSString *expectedID,NSString *chosen,NSError **error) {
    if(error)*error=nil;if(!WUUID(expectedID))return WFail(error,1);
    id root=WJSONRead(data,WJSON,error);if(!root)return nil;
    if(!WDict(root)||!WUUID(root[@"conversation_id"]))return WFail(error,1);
    if([root[@"conversation_id"] caseInsensitiveCompare:expectedID]!=NSOrderedSame)return WFail(error,8);
    id mapping=root[@"mapping"];
    if(!WDict(mapping)||![mapping count]||[mapping count]>WNODES||!WNodeID(root[@"current_node"])||!mapping[root[@"current_node"]]||!WString(root[@"title"],4096)||!WOptionalBool(root[@"is_archived"]))return WFail(error,3);
    NSMutableArray *nodes=[NSMutableArray array];NSMutableDictionary *visible=[NSMutableDictionary dictionary];NSMutableSet *messageIDs=[NSMutableSet set],*nodeIDs=[NSMutableSet set];
    for(NSString *key in [[mapping allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
        id node=mapping[key];if(!WDict(node))return WFail(error,3);
        id parent=node[@"parent"],children=node[@"children"],message=node[@"message"];
        if(!WNodeID(key)||[nodeIDs containsObject:[key lowercaseString]]||![node[@"id"] isEqual:key]||!parent||!(parent==WNull()||WNodeID(parent))||!WArray(children)||[children count]>WNODES||
           (parent!=WNull()&&!mapping[parent]))return WFail(error,3);
        [nodeIDs addObject:[key lowercaseString]];
        if([key isEqual:@"client-created-root"]&&(parent!=WNull()||(message&&message!=WNull())))return WFail(error,3);
        NSMutableSet *childIDs=[NSMutableSet set];
        for(id child in children) {if(!WNodeID(child)||[childIDs containsObject:child]||!WDict(mapping[child])||![mapping[child][@"parent"] isEqual:key])return WFail(error,3);[childIDs addObject:child];}
        if(parent!=WNull()&&(!WDict(mapping[parent])||!WArray(mapping[parent][@"children"])||![mapping[parent][@"children"] containsObject:key]))return WFail(error,3);
        NSString *messageID=nil;
        if(message&&message!=WNull()) {NSDictionary *dto=WMessage(message,key,error);if(!dto)return nil;messageID=message[@"id"];NSString *lower=[messageID lowercaseString];if([messageIDs containsObject:lower])return WFail(error,3);[messageIDs addObject:lower];if([dto count])visible[key]=dto;}
        [nodes addObject:@{@"id":key,@"parent":parent,@"children":children,@"messageId":WOptional(messageID)}];
    }
    /* Check every component, not just the visible branch. */
    NSMutableSet *checked=[NSMutableSet set];
    for(NSString *key in mapping) {NSMutableSet *walk=[NSMutableSet set];id cursor=key;
        while(cursor!=WNull()&&![checked containsObject:cursor]) {if([walk containsObject:cursor]||[walk count]>=WNODES)return WFail(error,3);[walk addObject:cursor];cursor=mapping[cursor][@"parent"];}
        [checked unionSet:walk];
    }
    /* The reader may show another answer variant: a node of this mapping they
     * picked. The server's own head wins once it is newer, that is when the
     * picked node is on its path (a message sent on the picked branch). */
    id head=root[@"current_node"];
    if(chosen&&WNodeID(chosen)&&WDict(mapping[chosen])&&![chosen isEqual:head]){BOOL newer=NO;id c=head;NSUInteger g=0;
        while(c!=WNull()&&g++<WNODES){if([c isEqual:chosen]){newer=YES;break;}c=mapping[c][@"parent"];}
        if(!newer)head=chosen;}
    NSMutableArray *branch=[NSMutableArray array];id current=head;
    while(current!=WNull()) {
        NSDictionary *message=visible[current]?:WToolImage(mapping,current,error);if(!message)return nil;
        if(message.count)[branch addObject:message];current=mapping[current][@"parent"];
    }
    NSMutableArray*ordered=[NSMutableArray arrayWithArray:[[branch reverseObjectEnumerator]allObjects]],*summaries=[NSMutableArray array],*path=[NSMutableArray array];current=head;
    while(current!=WNull()){[path insertObject:current atIndex:0];current=mapping[current][@"parent"];}
    NSMutableDictionary*indexes=[NSMutableDictionary dictionary];for(NSUInteger n=0;n<ordered.count;n++)indexes[ordered[n][@"nodeId"]]=@(n);
    for(NSString*key in path){NSDictionary*m=mapping[key][@"message"];if(!WDict(m))continue;if([m[@"author"][@"role"]isEqual:@"user"])[summaries removeAllObjects];NSString*summary=WReasoningSummary(m);if(summary.length&&summaries.count<32)[summaries addObject:[m[@"content"][@"content_type"]isEqual:@"reasoning_recap"]?@{@"kind":@"reasoning",@"type":@"recap",@"text":summary}:@{@"kind":@"reasoning",@"text":summary}]; // the recap ("Thought for 9s") titles the summary
        if(summaries.count&&indexes[key]){NSUInteger n=[indexes[key]unsignedIntegerValue];if([ordered[n][@"role"]isEqual:@"assistant"]){NSMutableDictionary*row=[[ordered[n]mutableCopy]autorelease];row[@"parts"]=[row[@"parts"]arrayByAddingObjectsFromArray:summaries];ordered[n]=row;}}
    }
    // Code runs go with the next answer of the same turn: an inline card under it.
    {NSMutableArray*runs=[NSMutableArray array];NSMutableDictionary*open=nil;
     for(NSString*key in path){NSDictionary*m=mapping[key][@"message"];if(!WDict(m))continue;NSString*role=m[@"author"][@"role"];
        if([role isEqual:@"user"]){[runs removeAllObjects];open=nil;continue;}
        NSMutableDictionary*call=WRunCall(m);if(call){if(runs.count<16){[runs addObject:call];open=call;}continue;}
        if([role isEqual:@"tool"]&&WPythonName(m[@"author"][@"name"])){if(open&&!WHiddenRun(m))WRunResult(open,m);open=nil;continue;}
        NSNumber*at=indexes[key];if(runs.count&&at&&[ordered[at.unsignedIntegerValue][@"role"]isEqual:@"assistant"]){
            NSMutableDictionary*row=[[ordered[at.unsignedIntegerValue]mutableCopy]autorelease];NSMutableArray*parts=[NSMutableArray arrayWithArray:row[@"parts"]];
            for(NSDictionary*r in runs)if(parts.count<1000)[parts addObject:@{@"kind":@"execution",@"data":[[r copy]autorelease]}];
            row[@"parts"]=parts;ordered[at.unsignedIntegerValue]=row;[runs removeAllObjects];open=nil;}
     }}
    NSDictionary*active=mapping[head][@"message"];
    if(WDict(active)&&[active[@"author"][@"role"]isEqual:@"assistant"]&&[active[@"status"]isEqual:@"in_progress"]&&![active[@"end_turn"]isEqual:@YES]&&
       ([active[@"channel"]isEqual:@"analysis"]||[@[@"reasoning_recap",@"thoughts"]containsObject:active[@"content"][@"content_type"]])&&(!ordered.count||![ordered.lastObject[@"role"]isEqual:@"assistant"])) {
        [ordered addObject:@{@"id":[@"pending:"stringByAppendingString:root[@"conversation_id"]],@"nodeId":head,@"role":@"assistant",@"type":@"generation_status",@"text":@"",@"parts":summaries,@"status":@"in_progress",@"endTurn":WNull(),@"finished":@NO,@"createdAt":WNull(),@"model":WNull()}];
    }
    BOOL terminalAssistant=WDict(active)&&[active[@"author"][@"role"]isEqual:@"assistant"]&&[active[@"status"]isEqual:@"finished_successfully"]&&[active[@"end_turn"]isEqual:@YES];
    if([ordered.lastObject[@"role"]isEqual:@"user"]&&!terminalAssistant){
        [ordered addObject:@{@"id":[@"pending:"stringByAppendingString:root[@"conversation_id"]],@"nodeId":head,@"role":@"assistant",@"type":@"awaiting_response",@"text":@"",@"parts":@[],@"status":@"waiting",@"endTurn":WNull(),@"finished":@NO,@"createdAt":WNull(),@"model":WNull()}];
    }
    for(NSString *key in path){NSDictionary *m=mapping[key][@"message"];if(!WDict(m))continue;
        NSNumber *index=indexes[key];if(!index||![ordered[index.unsignedIntegerValue][@"role"]isEqual:@"assistant"])continue;
        BOOL report=WResearchReport(m);
        if(report&&WPublicImageMessage(m)&&[m[@"status"]isEqual:@"finished_successfully"]&&[m[@"end_turn"]isEqual:@YES]&&!WPendingQuestions(m))WAddMenuContext(ordered,index.unsignedIntegerValue,@{@"researchReport":@YES});
        // The answer may have a follow-up shelf (a request of its own, chat.followupShelf.get).
        if(WDict(m[@"metadata"])&&[m[@"metadata"][@"conversation_followup_suggestions_eligible"]isEqual:@YES]&&[m[@"status"]isEqual:@"finished_successfully"]&&WUUID(m[@"id"]))WAddMenuContext(ordered,index.unsignedIntegerValue,@{@"followupShelf":@YES});
    }
    BOOL questions=WPendingQuestions(active),approval=WPendingApproval(active);
    if((questions||approval)&&WUUID(active[@"id"])){
        for(NSUInteger n=0;n<ordered.count;n++)if([ordered[n][@"nodeId"]isEqual:head]&&[ordered[n][@"role"]isEqual:@"assistant"]){WAddMenuContext(ordered,n,@{@"pendingQuestions":@(questions),@"pendingAction":@(approval),@"pendingMessageId":active[@"id"]});break;}
    }
    // A finished empty final envelope often closes a generated-image turn. It
    // remains a real graph node/send parent, but is not a second answer card.
    // Do this after reasoning/menu context projection; all meaningful parts and
    // in-progress placeholders survive. SSE snapshots keep their status events.
    for (NSUInteger n=ordered.count;n>0;n--) {
        NSDictionary *m=ordered[n-1];
        if (![m[@"role"]isEqual:@"assistant"] || ![m[@"finished"]isEqual:@YES] ||
            ![m[@"endTurn"]isEqual:@YES] || [[m[@"text"]stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]length]) continue;
        BOOL meaningful=NO;
        for (NSDictionary *part in m[@"parts"]) if (![part[@"kind"]isEqual:@"text"] ||
            [[part[@"text"]stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]length]) { meaningful=YES;break; }
        if (!meaningful) [ordered removeObjectAtIndex:n-1];
    }
    // Variants: the other children of a branching node, each shown by its newest leaf.
    {NSMutableDictionary*at=[NSMutableDictionary dictionary];for(NSUInteger n=0;n<ordered.count;n++)if(ordered[n][@"nodeId"])at[ordered[n][@"nodeId"]]=@(n);
     for(NSUInteger i=0;i<path.count;i++){NSString*key=path[i];NSDictionary*m=mapping[key][@"message"];if(!WDict(m)||![m[@"author"][@"role"]isEqual:@"user"]||!at[key])continue;
        NSUInteger u=[at[key]unsignedIntegerValue];
        NSDictionary*edits=WVariants(mapping,mapping[key][@"parent"],key,@"user");if(edits)WAddMenuContext(ordered,u,@{@"variants":edits});
        if(i+1>=path.count)continue;NSDictionary*answers=WVariants(mapping,key,path[i+1],nil);if(!answers)continue;
        NSUInteger last=NSNotFound;for(NSUInteger n=u+1;n<ordered.count&&![ordered[n][@"role"]isEqual:@"user"];n++)if([ordered[n][@"role"]isEqual:@"assistant"]&&![ordered[n][@"id"]hasPrefix:@"pending:"])last=n;
        if(last!=NSNotFound)WAddMenuContext(ordered,last,@{@"variants":answers});
     }}
    return @{@"id":root[@"conversation_id"],@"title":root[@"title"],@"archived":@([root[@"is_archived"] isEqual:@YES]),@"currentNode":head,@"nodes":nodes,@"messages":ordered};
}
/* Require a public model in an active version and ordinary-chat category.
 * Availability flags are optional, as in CGXModelConfiguration. */
static BOOL WModelText(id x,NSUInteger cap) { return WString(x,cap)&&[x length]>0; }
static BOOL WModelPublic(NSDictionary *m,NSSet *excluded) {
    return m && WOptionalBool(m[@"is_work_mode_model"]) && ![m[@"is_work_mode_model"] isEqual:@YES] &&
        WArray(m[@"tags"]) && ![m[@"tags"] containsObject:@"hidden"] && ![excluded containsObject:m[@"slug"]];
}
static NSDictionary *WModelCategory(NSArray *categories,NSString *slug,NSString *lane) {
    for(id c in categories) if(WDict(c)&&[c[@"default_model"] isEqual:slug]&&
        [c[@"model_lane"] isEqual:lane]&&WArray(c[@"supported_models"])&&
        [c[@"supported_models"] containsObject:slug]&&WModelText(c[@"human_category_name"],240)) return c;
    return nil;
}
NSDictionary *CGXAPIWireModels(NSData *data,NSError **error) {
    if(error)*error=nil;id root=WJSONRead(data,WJSON,error);if(!root)return nil;
    if(!WDict(root)||!WArray(root[@"models"])||[root[@"models"] count]>128)return WFail(error,1);
    NSMutableDictionary *models=[NSMutableDictionary dictionary];
    for(id m in root[@"models"]) {
        if(!WDict(m)||!WModelText(m[@"slug"],128)||!WModelText(m[@"title"],240)||models[m[@"slug"]])return WFail(error,1);
        models[m[@"slug"]]=m;
    }
    NSArray *versions=root[@"versions"],*categories=root[@"categories"];
    // Older/unknown catalogs are safe to read, but do not confer picker admission.
    if(!versions&&!categories)return @{@"items":@[],@"selectedModelId":WNull()};
    if(!WArray(versions)||versions.count>32||!WArray(categories)||categories.count>128)return WFail(error,1);
    NSMutableSet *excluded=[NSMutableSet set];
    for(id c in categories)if(WDict(c)){
        if(!WOptionalBool(c[@"disabled_by_admin"]))return WFail(error,1);
        if([c[@"disabled_by_admin"] isEqual:@YES]){
            if(WModelText(c[@"default_model"],128))[excluded addObject:c[@"default_model"]];
            if(WArray(c[@"supported_models"]))for(id slug in c[@"supported_models"])if(WModelText(slug,128))[excluded addObject:slug];
        }
    }
    NSString *def=WModelText(root[@"default_model_slug"],128)?root[@"default_model_slug"]:nil;
    id groups=root[@"internal_groups"];
    if(groups){
        if(!WArray(groups)||[groups count]>32)return WFail(error,1);
        for(id g in groups){if(!WDict(g)||!WArray(g[@"model_ids"])||[g[@"model_ids"] count]>128)return WFail(error,1);
            for(id slug in g[@"model_ids"]){if(!WModelText(slug,128))return WFail(error,1);[excluded addObject:slug];}}
    }
    NSMutableArray *items=[NSMutableArray array];NSMutableSet *seen=[NSMutableSet set],*families=[NSMutableSet set];
    for(id v in versions){
        if(!WDict(v)||!WModelText(v[@"id"],128)||[families containsObject:v[@"id"]])return WFail(error,1);
        [families addObject:v[@"id"]];
        if(!WOptionalBool(v[@"enabled"])||!WOptionalBool(v[@"disabled"]))return WFail(error,1);
        if([v[@"enabled"] isEqual:@NO]||[v[@"disabled"] isEqual:@YES])continue;
        NSString *family=nil;
        for(NSString *key in @[@"display_text_for_intelligence",@"display_text_full",@"display_text",@"id"]){
            if(WModelText(v[key],240)){family=v[key];break;}
        }
        NSArray *slugs=v[@"slugs"],*presets=v[@"intelligence_presets"];
        if(!presets||presets==WNull())presets=@[];
        if(!WModelText(family,240)||!WArray(slugs)||slugs.count>128||!WArray(presets)||presets.count>64)return WFail(error,1);
        for(id slug in slugs)if(!WModelText(slug,128))return WFail(error,1);
        // Without presets only the server's explicit default can be used.
        // Never infer availability from a raw model or an unavailable preset.
        if(!presets.count&&def&&[slugs containsObject:def]&&WModelPublic(models[def],excluded)){
            for(NSString *lane in @[@"auto",@"instant",@"thinking",@"thinking_mini",@"pro"]){
                NSDictionary *category=WModelCategory(categories,def,lane);
                if(!category)continue;
                presets=@[@{@"model_slug":def,@"lane":lane,@"title":category[@"human_category_name"]}];
                break;
            }
        }
        NSMutableDictionary *modes=[NSMutableDictionary dictionary];NSMutableArray *modeOrder=[NSMutableArray array];
        for(id preset in presets){
            if(!WDict(preset))return WFail(error,1);
            id kind=preset[@"preset_type"];
            if(kind&&kind!=WNull()&&![kind isEqual:@"available"])continue;
            NSString *slug=preset[@"model_slug"],*lane=preset[@"lane"],*effort=preset[@"thinking_effort"];
            if(!WModelText(slug,128)||!WModelText(lane,128))return WFail(error,1);
            if(![slugs containsObject:slug]||!WModelPublic(models[slug],excluded))continue;
            NSDictionary *category=WModelCategory(categories,slug,lane);if(!category)continue;
            // The observed frontend maps the current family's Instant preset to
            // its server-default auto route when that route is explicitly grouped.
            if(def&&[lane isEqual:@"instant"]&&[slugs containsObject:def]&&WModelPublic(models[def],excluded)&&WModelCategory(categories,def,@"auto"))slug=def;
            NSMutableDictionary *mode=modes[lane];
            if(mode&&![mode[@"id"] isEqual:slug])return WFail(error,1);
            if(effort&&effort!=WNull()){
                if(!WModelText(effort,64)||!WModelText(preset[@"title"],240)||![models[slug][@"configurable_thinking_effort"] isEqual:@YES])continue;
                BOOL admitted=NO;id efforts=models[slug][@"thinking_efforts"];
                if(!WArray(efforts)||[efforts count]>32)return WFail(error,1);
                for(id e in efforts)if(WDict(e)&&[e[@"thinking_effort"] isEqual:effort])admitted=YES;
                if(!admitted)continue;
            }
            if(!mode){mode=[NSMutableDictionary dictionaryWithDictionary:@{@"id":slug,@"title":models[slug][@"title"],@"capabilities":@[],@"familyId":v[@"id"],@"familyTitle":family,@"modeId":lane,@"modeTitle":category[@"human_category_name"],@"efforts":[NSMutableArray array],@"defaultEffort":WNull()}];modes[lane]=mode;[modeOrder addObject:lane];}
            if(effort&&effort!=WNull()){
                NSMutableArray *efforts=mode[@"efforts"];BOOL duplicate=NO;
                for(NSDictionary *e in efforts)if([e[@"id"] isEqual:effort])duplicate=YES;
                if(!duplicate)[efforts addObject:@{@"id":effort,@"title":preset[@"title"]}];
            }
        }
        for(NSString *lane in modeOrder){NSDictionary *mode=modes[lane];if([seen containsObject:mode[@"id"]])continue;[seen addObject:mode[@"id"]];[items addObject:mode];}
    }
    if(items.count>100)return WFail(error,1);
    return @{@"items":items,@"selectedModelId":def&&[seen containsObject:def]?def:WNull()};
}
NSDictionary *CGXAPIWireSearch(NSData *data,NSString *previousCursor,NSError **error) {
    if(error)*error=nil;if(previousCursor&&!WString(previousCursor,4096))return WFail(error,1);
    id root=WJSONRead(data,WJSON,error);if(!root)return nil;
    if(!WDict(root)||!WArray(root[@"items"])||[root[@"items"] count]>100||!(root[@"cursor"]==WNull()||(WString(root[@"cursor"],4096)&&[root[@"cursor"] length])))return WFail(error,1);
    if(previousCursor&&[root[@"cursor"] isEqual:previousCursor])return WFail(error,1);
    NSMutableArray *items=[NSMutableArray array];NSMutableSet *seen=[NSMutableSet set];
    for(id raw in root[@"items"]) {if(!WDict(raw)||!WString(raw[@"source_type"],128))return WFail(error,1);if(![raw[@"source_type"] isEqual:@"conversation"])continue;
        id payload=raw[@"payload"];if(!WDict(payload)||!WString(payload[@"kind"],128))return WFail(error,1);if(![payload[@"kind"] isEqual:@"conversation"])continue;
        if(!WUUID(payload[@"conversation_id"])||!WString(raw[@"title"],4096)||!WOptionalBool(payload[@"is_archived"])||!WOptionalString(raw[@"snippet"],WTEXT))return WFail(error,1);
        id updated=WTimestamp(raw[@"update_time"]);if(!updated)return WFail(error,1);
        NSString *identifier=payload[@"conversation_id"];if([seen containsObject:[identifier lowercaseString]])continue;[seen addObject:[identifier lowercaseString]];
        [items addObject:@{@"id":identifier,@"title":raw[@"title"],@"updatedAt":updated,@"archived":@([payload[@"is_archived"] isEqual:@YES]),@"snippet":(raw[@"snippet"]&&raw[@"snippet"]!=WNull())?raw[@"snippet"]:@""}];
    }return @{@"items":items,@"nextToken":root[@"cursor"]};
}

/* Safe JSON Pointer and patch subset, with canonical decimal array indices. */
static NSArray *WPath(id path) {
    if(!WString(path,4096))return nil;if(![path length])return @[];if(![path hasPrefix:@"/"])return nil;
    NSArray *raw=[[path substringFromIndex:1] componentsSeparatedByString:@"/"];if([raw count]>WDEPTH)return nil;NSMutableArray *parts=[NSMutableArray array];
    for(NSString *part in raw) {NSMutableString *key=[NSMutableString string];
        for(NSUInteger i=0;i<[part length];i++) {unichar c=[part characterAtIndex:i];if(c=='~'){if(++i==[part length])return nil;unichar next=[part characterAtIndex:i];if(next!='0'&&next!='1')return nil;[key appendString:next=='0'?@"~":@"/"];}
            else [key appendFormat:@"%C",c];}
        if([@[@"__proto__",@"constructor",@"prototype"] containsObject:key])return nil;[parts addObject:key];
    }return parts;
}
static BOOL WIndex(NSString *key,NSUInteger count,BOOL insertion,NSUInteger *index) {
    if(insertion&&[key isEqual:@"-"]){*index=count;return YES;}if(![key length]||[key length]>8||([key length]>1&&[key characterAtIndex:0]=='0'))return NO;
    NSUInteger n=0;for(NSUInteger i=0;i<[key length];i++){unichar c=[key characterAtIndex:i];if(c<'0'||c>'9')return NO;n=n*10+(c-'0');if(n>WVALUES)return NO;}
    if(insertion?n>count:n>=count)return NO;*index=n;return YES;
}
static id WClone(id value) {
    if(WDict(value)){NSMutableDictionary *out=[NSMutableDictionary dictionary];for(id key in value)out[key]=WClone(value[key]);return out;}
    if(WArray(value)){NSMutableArray *out=[NSMutableArray array];for(id x in value)[out addObject:WClone(x)];return out;}
    return [[value copy] autorelease];
}
/* Copy on write: state containers are never changed in place once a delta is
 * accepted. Events may hold them (DTO visual data) and the previous state stays
 * intact for identity checks. state itself is a fresh shallow copy of the root;
 * each container on the patch path is copied before it changes, the rest is shared. */
static NSString *WShapeType(id v);
static BOOL WPatchWhy(const char **why,const char *reason){if(why)*why=reason;return NO;}
static BOOL WPatch(NSMutableDictionary *state,NSString *path,NSString *operation,id value,BOOL tree,const char **why) {
    NSArray *parts=WPath(path);if(!parts||!WString(operation,32)||![@[@"add",@"replace",@"remove",@"append",@"truncate"] containsObject:operation])return WPatchWhy(why,"operation");
    if(![parts count]) {if(!([operation isEqual:@"add"]||[operation isEqual:@"replace"])||!WDict(value))return WPatchWhy(why,"root");[state setDictionary:WClone(value)];return YES;}
    id parent=state;
    for(NSUInteger i=0;i+1<[parts count];i++){NSString *key=parts[i];id child=nil;NSUInteger index=0;
        if(WDict(parent))child=parent[key];else if(WArray(parent)){if(!WIndex(key,[parent count],NO,&index))return WPatchWhy(why,"parent_index");child=parent[index];}else return WPatchWhy(why,"parent_type");if(!child)return WPatchWhy(why,"parent_missing");
        if(WDict(child)||WArray(child)){child=[[child mutableCopy]autorelease];if(WDict(parent))parent[key]=child;else parent[index]=child;}
        parent=child;}
    NSString *key=[parts lastObject];BOOL add=[operation isEqual:@"add"],remove=[operation isEqual:@"remove"];NSUInteger index=0;id old=nil;
    if(WDict(parent))old=parent[key];else if(WArray(parent)){if(!WIndex(key,[parent count],add,&index))return WPatchWhy(why,"target_index");if(index<[parent count])old=parent[index];}else return WPatchWhy(why,"target_parent_type");
    if(!add&&!old)return WPatchWhy(why,"target_missing");
    if([operation isEqual:@"append"]) {
        if(WString(old,WTEXT)&&WString(value,WTEXT)) {if([old length]+[value length]>WTEXT)return WPatchWhy(why,"text_bound");value=[old stringByAppendingString:value];}
        else if(WArray(old)&&WArray(value)){if([old count]+[value count]>WVALUES)return WPatchWhy(why,"array_bound");NSMutableArray *joined=[[old mutableCopy]autorelease];[joined addObjectsFromArray:WClone(value)];value=joined;}
        else if(WDict(old)&&WDict(value)){NSMutableDictionary *joined=[[old mutableCopy]autorelease];for(NSString *member in value){if(!WPath([@"/" stringByAppendingString:member]))return WPatchWhy(why,"member_name");joined[member]=WClone(value[member]);}value=joined;}
        else return WPatchWhy(why,"append_types");
    } else if([operation isEqual:@"truncate"]) {
        /* Shortens a list or text to its first v items or UTF-16 units, as the
         * service does when it settles a list it streamed longer (safe_urls). */
        if(!WInteger(value,WTEXT))return WPatchWhy(why,"truncate_length");NSUInteger n=[value unsignedIntegerValue];
        if(WArray(old)){if(n>[old count])return WPatchWhy(why,"truncate_length");value=[old subarrayWithRange:NSMakeRange(0,n)];}
        else if(WString(old,WTEXT)){if(n>[old length])return WPatchWhy(why,"truncate_length");value=[old substringToIndex:n];if(!WUnicode(value))return WPatchWhy(why,"truncate_length");}
        else return WPatchWhy(why,"truncate_types");
    } else if(!remove) {if(!value)return WPatchWhy(why,"value_missing");value=WClone(value);}
    if(WDict(parent)){if(remove)[parent removeObjectForKey:key];else parent[key]=value;}
    else {if(remove)[parent removeObjectAtIndex:index];else if(add)[parent insertObject:value atIndex:index];else parent[index]=value;}
    if(!tree)return YES;NSUInteger count=0;return WTree(state,0,&count)?YES:WPatchWhy(why,"tree_bound");
}
/* The type of each node a failed patch path reaches in the state, for diagnostics only. */
static NSString *WPathShape(NSDictionary *state,NSString *path){
    NSArray *parts=WPath(path);if(!parts)return @"invalid";NSMutableArray *out=[NSMutableArray array];id node=state;
    for(NSString *key in parts){id child=nil;if(WDict(node))child=node[key];else if(WArray(node)){NSUInteger index=0;if(WIndex(key,[node count],NO,&index))child=node[index];}
        if(!child){[out addObject:WArray(node)?[NSString stringWithFormat:@"missing(of %lu)",(unsigned long)[node count]]:@"missing"];break;}
        [out addObject:WShapeType(child)];node=child;}
    return [out componentsJoinedByString:@">"];
}
/* A visual answer streams its script, constants and app data as metadata of the
 * message. A patch there that this client cannot apply must not end the whole
 * answer: the member it targets (/message/metadata/<member>) becomes null, later
 * patches inside it are absorbed the same way, and the text keeps streaming. The
 * readback after the stream brings the canonical message. Anything else fails. */
static NSString *WPatchOrDropMetadata(NSMutableDictionary *state,NSString *path,NSString *operation,id value,BOOL tree,const char **why) {
    *why=NULL;if(WPatch(state,path,operation,value,tree,why))return @"";
    NSArray *parts=WPath(path);if([parts count]<3||![parts[0] isEqual:@"message"]||![parts[1] isEqual:@"metadata"])return nil;
    NSMutableDictionary *message=WDict(state[@"message"])?[[state[@"message"] mutableCopy]autorelease]:nil,*metadata=message&&WDict(message[@"metadata"])?[[message[@"metadata"] mutableCopy]autorelease]:nil;if(!metadata)return nil;
    metadata[parts[2]]=WNull();message[@"metadata"]=metadata;state[@"message"]=message;NSUInteger count=0;return !tree||WTree(state,0,&count)?parts[2]:nil;
}

// Protocol tag fingerprints never include data fields or server error messages.
static NSString *WTagHash(id value){
    if(!WString(value,128))return nil;NSData*d=[value dataUsingEncoding:NSUTF8StringEncoding];unsigned char bytes[CC_SHA256_DIGEST_LENGTH];CC_SHA256(d.bytes,(CC_LONG)d.length,bytes);NSMutableString*s=[NSMutableString string];for(NSUInteger i=0;i<sizeof(bytes);i++)[s appendFormat:@"%02x",bytes[i]];return s;
}
static BOOL WActiveError(id value){return value&&value!=WNull()&&![value isEqual:@NO]&&![value isEqual:@""];}
static NSString *WServerIssue(id payload){
    NSDictionary*p=WDict(payload)?payload:@{},*e=WDict(p[@"error"])?p[@"error"]:p;
    NSArray*values=@[e[@"code"]?:WNull(),e[@"type"]?:WNull(),p[@"error_code"]?:WNull(),p[@"code"]?:WNull()];
    NSDictionary*groups=@{@"rate_limited":@[@"rate_limit_exceeded",@"rate_limit_error",@"rate_limited",@"too_many_requests",@"model_cap_exceeded",@"usage_limit_reached"],@"not_authenticated":@[@"unauthorized",@"invalid_token",@"token_expired",@"authentication_error"],@"access_denied":@[@"access_denied",@"permission_denied",@"forbidden",@"content_policy_violation"],@"timeout":@[@"timeout",@"request_timeout",@"upstream_timeout",@"gateway_timeout"]};
    for(id value in values)if(WString(value,128))for(NSString*issue in groups)if([groups[issue]containsObject:[value lowercaseString]])return issue;
    id status=e[@"status"]?:e[@"status_code"]?:p[@"status"];if(WInteger(status,599)){NSInteger n=[status integerValue];if(n==401)return @"not_authenticated";if(n==403)return @"access_denied";if(n==429)return @"rate_limited";if(n==408||n==504)return @"timeout";}
    return @"upstream_error";
}

static NSString *WReasoningSummary(NSDictionary *m) {
    NSString*type=m[@"content"][@"content_type"];
    if(![m[@"author"][@"role"]isEqual:@"assistant"]||![@[@"reasoning_recap",@"thoughts"]containsObject:type]||!WPublicImageMessage(m)||
       (m[@"recipient"]&&m[@"recipient"]!=WNull()&&![m[@"recipient"]isEqual:@"all"]))return nil;
    id parts=m[@"content"][@"parts"];
    if([type isEqual:@"reasoning_recap"]&&WString(m[@"content"][@"content"],WTEXT))parts=@[m[@"content"][@"content"]];
    if([type isEqual:@"thoughts"]){id thoughts=m[@"content"][@"thoughts"];if(!WArray(thoughts)||[thoughts count]>64)return nil;NSMutableArray*safe=[NSMutableArray array];for(id thought in thoughts){if(!WDict(thought)||!WString(thought[@"summary"],WTEXT))return nil;[safe addObject:thought[@"summary"]];}parts=safe;}
    if(!WArray(parts)||[parts count]>64)return nil;NSMutableString *s=[NSMutableString string];
    for(id value in parts){if(!WString(value,WTEXT))return nil;if(s.length)[s appendString:@" "];[s appendString:value];if(s.length>=240)break;}
    if(s.length>240){NSUInteger n=240;if(CFStringIsSurrogateHighCharacter([s characterAtIndex:n-1]))n--;return[s substringToIndex:n];}return s;
}

@interface CGXAPIDeltaDecoder ()
- (BOOL)block:(NSData *)block events:(NSMutableArray *)events error:(NSError **)error;
- (NSArray *)fail:(NSError **)error code:(NSInteger)code;
- (BOOL)reject:(NSInteger)code reason:(NSString *)reason error:(NSError **)error;
- (void)failure:(NSInteger)code reason:(NSString *)reason;
@end
// The shape of a rejected delta frame, for diagnosis: protocol words only
// (letters, digits, _ - / and bounded), never a value's contents.
static NSString *WShapeWord(id v,NSUInteger limit){if(![v isKindOfClass:NSString.class]||[v length]>limit)return @"?";for(NSUInteger i=0;i<[v length];i++){unichar c=[v characterAtIndex:i];if(!((c>='a'&&c<='z')||(c>='A'&&c<='Z')||(c>='0'&&c<='9')||c=='_'||c=='-'||c=='/'))return @"?";}return v;}
/* A hidden message of a tool turn that makes an image: the tool's own message (pictures in
 * multimodal content, image-generation metadata) or the assistant's call to that tool. */
static BOOL WImageToolName(id name){if(![name isKindOfClass:NSString.class])return NO;NSString *n=[name lowercaseString];
    for(NSString *k in @[@"t2uay3k",@"image_gen",@"imagegen",@"dalle",@"text2im"])if([n rangeOfString:k].location!=NSNotFound)return YES;return NO;}
static BOOL WImageTool(NSDictionary *m){
    NSDictionary *author=WDict(m[@"author"])?m[@"author"]:nil,*content=WDict(m[@"content"])?m[@"content"]:nil,*meta=WDict(m[@"metadata"])?m[@"metadata"]:nil;
    if([author[@"role"]isEqual:@"assistant"])return WImageToolName(m[@"recipient"]);
    if(![author[@"role"]isEqual:@"tool"])return NO;
    if(WImageToolName(author[@"name"]))return YES;
    for(NSString *k in meta)if([k isKindOfClass:NSString.class]&&[k rangeOfString:@"image_gen"].location!=NSNotFound)return YES;
    if(WArray(content[@"parts"]))for(id part in content[@"parts"])if(WDict(part)&&[part[@"content_type"]isEqual:@"image_asset_pointer"])return YES;
    return NO;}
static NSString *WShapeName(id v){if(![v isKindOfClass:NSString.class])return @"?";return WShapeWord([v stringByReplacingOccurrencesOfString:@"." withString:@"/"],64);}
/* The keys of a tool call's JSON arguments (never their values), or its content type. */
static NSDictionary *WCallShape(NSDictionary *m){NSDictionary *content=WDict(m[@"content"])?m[@"content"]:@{};NSMutableArray *keys=[NSMutableArray array];
    NSString *raw=[content[@"text"]isKindOfClass:NSString.class]?content[@"text"]:([content[@"parts"]isKindOfClass:NSArray.class]&&[content[@"parts"]count]&&[content[@"parts"][0]isKindOfClass:NSString.class]?content[@"parts"][0]:nil);
    id json=raw.length&&raw.length<65536?[NSJSONSerialization JSONObjectWithData:[raw dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL]:nil;
    if([json isKindOfClass:NSDictionary.class])for(id k in [[json allKeys]sortedArrayUsingSelector:@selector(compare:)]){if(keys.count>=24)break;[keys addObject:WShapeWord(k,64)];}
    return @{@"recipient":WShapeName(m[@"recipient"]),@"channel":WShapeWord(m[@"channel"],32),@"status":WShapeWord(m[@"status"],32),@"contentType":WShapeWord(content[@"content_type"],64),@"argumentKeys":keys};}
/* The shape of a hidden tool message for diagnostics: names and types, never values. */
static NSDictionary *WToolShape(NSDictionary *m){
    NSDictionary *content=WDict(m[@"content"])?m[@"content"]:@{},*meta=WDict(m[@"metadata"])?m[@"metadata"]:@{};
    NSMutableArray *keys=[NSMutableArray array];for(id k in [[meta allKeys]sortedArrayUsingSelector:@selector(compare:)]){if(keys.count>=40)break;[keys addObject:WShapeWord(k,64)];}
    NSMutableArray *parts=[NSMutableArray array];if(WArray(content[@"parts"]))for(id part in content[@"parts"]){if(parts.count>=8)break;
        if(WDict(part)){NSMutableArray *pk=[NSMutableArray array];for(id k in [[part allKeys]sortedArrayUsingSelector:@selector(compare:)])[pk addObject:WShapeWord(k,64)];
            NSDictionary *pm=WDict(part[@"metadata"])?part[@"metadata"]:@{};NSMutableArray *mk=[NSMutableArray array];for(id k in [[pm allKeys]sortedArrayUsingSelector:@selector(compare:)])[mk addObject:WShapeWord(k,64)];
            [parts addObject:@{@"type":WShapeWord(part[@"content_type"],64),@"keys":pk,@"metadata":mk}];}
        else [parts addObject:@{@"type":[part isKindOfClass:NSString.class]?@"string":@"other"}];}
    return @{@"role":WShapeWord(m[@"author"][@"role"],32),@"name":WShapeName(m[@"author"][@"name"]),@"recipient":WShapeName(m[@"recipient"]),@"status":WShapeWord(m[@"status"],32),
             @"channel":WShapeWord(m[@"channel"],32),@"contentType":WShapeWord(content[@"content_type"],64),@"metadata":keys,@"parts":parts};}
static NSString *WShapeType(id v){if(!v)return @"absent";if(v==WNull())return @"null";if(WDict(v))return [NSString stringWithFormat:@"object:%lu",(unsigned long)[v count]];if(WArray(v))return [NSString stringWithFormat:@"array:%lu",(unsigned long)[v count]];if([v isKindOfClass:NSString.class])return [NSString stringWithFormat:@"string:%lu",(unsigned long)[v length]];if([v isKindOfClass:NSNumber.class])return @"number";return @"other";}
static NSDictionary *WDeltaShape(NSDictionary *payload){
    NSMutableArray *keys=[NSMutableArray array];for(id key in [[payload allKeys]sortedArrayUsingSelector:@selector(compare:)]){if([keys count]==12)break;[keys addObject:WShapeWord(key,32)];}
    NSMutableDictionary *d=[NSMutableDictionary dictionaryWithDictionary:@{@"keys":keys,@"v":WShapeType(payload[@"v"])}];
    if(payload[@"o"])d[@"o"]=WShapeWord(payload[@"o"],32);if(payload[@"p"])d[@"p"]=WShapeWord(payload[@"p"],160);if([payload[@"c"] isKindOfClass:NSNumber.class])d[@"c"]=payload[@"c"];
    if(WArray(payload[@"v"])){NSMutableArray *ops=[NSMutableArray array];for(id patch in payload[@"v"]){if([ops count]==8)break;[ops addObject:WDict(patch)?WDeltaShape(patch):@{@"v":WShapeType(patch)}];}d[@"patches"]=ops;}
    return d;
}
@implementation CGXAPIDeltaDecoder
- (id)init {if((self=[super init])){_pending=[[NSMutableData alloc]init];_state=[[NSMutableDictionary alloc]init];_path=[@"" copy];_operation=[@"add" copy];}return self;}
- (BOOL)done{return _done;}
- (BOOL)complete{return _complete;}
- (void)failure:(NSInteger)code reason:(NSString *)reason {
    if(_failureInfo)return;NSMutableDictionary*d=[NSMutableDictionary dictionaryWithDictionary:_frameInfo?:@{}];d[@"frame"]=@(_blocks);d[@"dataFrame"]=@(_events);d[@"wireCode"]=@(code);d[@"reason"]=reason;if(_deltaPayload)d[@"delta"]=WDeltaShape(_deltaPayload);
    NSString*issue=_failureIssue?:code==6?@"upstream_error":code==2?@"size_limit":code==7?@"uncertain_outcome":@"unknown_wire_shape";d[@"issue"]=issue;_failureInfo=[d copy];if(!_failureIssue)_failureIssue=[issue copy];
}
- (BOOL)reject:(NSInteger)code reason:(NSString *)reason error:(NSError **)error{[self failure:code reason:reason];WFail(error,code);return NO;}
- (NSArray *)fail:(NSError **)error code:(NSInteger)code { [self failure:code reason:code==7?@"incomplete_stream":@"stream_limit"];_failed=YES;[_pending setLength:0];[_state removeAllObjects];return WFail(error,code); }
- (void)noteDrop:(NSString *)member index:(NSUInteger)index patch:(NSDictionary *)patch reason:(const char *)why before:(NSDictionary *)before {
    if(_metadataDrops++)return;NSMutableDictionary *d=[NSMutableDictionary dictionaryWithDictionary:WDeltaShape(patch)];d[@"member"]=WShapeWord(member,64);d[@"reason"]=[NSString stringWithUTF8String:why?:"unknown"];d[@"frame"]=@(_blocks);d[@"dataFrame"]=@(_events);
    if(index!=NSNotFound)d[@"patchIndex"]=@(index);if(before)d[@"reached"]=WPathShape(before,patch[@"p"]);_firstDrop=[d copy];
}
- (NSString *)failureIssue{return _failureIssue;}
- (NSArray *)takeFailureEvents{NSArray*r=[[_failureEvents retain]autorelease];[_failureEvents release];_failureEvents=nil;return r?:@[];}
- (BOOL)block:(NSData *)block events:(NSMutableArray *)events error:(NSError **)error {
    _blocks++;[_deltaPayload release];_deltaPayload=nil;[_frameInfo release];_frameInfo=[NSMutableDictionary new];_frameInfo[@"event"]=@"message";_frameInfo[@"frameBytes"]=@(block.length);
    NSString *text=[[[NSString alloc]initWithData:block encoding:NSUTF8StringEncoding]autorelease];if(!text||!WUnicode(text))return[self reject:4 reason:@"invalid_utf8"error:error];
    NSMutableArray *lines=[NSMutableArray array];NSString *event=@"message";BOOL eventSeen=NO;
    for(NSString *raw in [text componentsSeparatedByString:@"\n"]) {
        NSString *line=[raw hasSuffix:@"\r"]?[raw substringToIndex:[raw length]-1]:raw;
        if([line rangeOfString:@"\r"].location!=NSNotFound){return[self reject:4 reason:@"invalid_frame"error:error];}
        if([line hasPrefix:@":"]||![line length])continue;
        NSRange colon=[line rangeOfString:@":"];NSString *field=colon.location==NSNotFound?line:[line substringToIndex:colon.location];NSString *value=colon.location==NSNotFound?@"":[line substringFromIndex:colon.location+1];if([value hasPrefix:@" "])value=[value substringFromIndex:1];
        if([field isEqual:@"event"]){if(eventSeen||![value length]||[value length]>128){return[self reject:4 reason:@"invalid_frame"error:error];}event=value;eventSeen=YES;}
        else if([field isEqual:@"data"])[lines addObject:value];
        else if(![field isEqual:@"id"]&&![field isEqual:@"retry"]){return[self reject:4 reason:@"invalid_frame"error:error];}
    }
    NSArray*knownEvents=@[@"message",@"delta",@"delta_encoding",@"error"];
    _frameInfo[@"event"]=[knownEvents containsObject:event]?event:@"other";if(![knownEvents containsObject:event]){NSString*h=WTagHash(event);if(h)_frameInfo[@"eventTagSHA256"]=h;}
    if(![lines count])return YES;
    if(_done){return[self reject:4 reason:@"invalid_frame"error:error];}
    if(++_events>8192){return[self reject:2 reason:@"frame_limit"error:error];}
    NSString *body=[lines componentsJoinedByString:@"\n"];
    if([body isEqual:@"[DONE]"]&&[event isEqual:@"error"]){_failureIssue=[@"upstream_error"copy];return[self reject:6 reason:@"error_event"error:error];}
    if([body isEqual:@"[DONE]"]){_done=YES;[events addObject:@{@"type":@"done",@"complete":@(_complete)}];return YES;}
    id payload=WJSONRead([body dataUsingEncoding:NSUTF8StringEncoding],WFRAME,error);
    if(!payload){if([event isEqual:@"error"]){_failureIssue=[@"upstream_error"copy];return[self reject:6 reason:@"error_event_non_json"error:error];}[self failure:(error&&*error)?(*error).code:4 reason:@"invalid_json"];return NO;}
    if(WDict(payload)){
        NSArray*keys=@[@"error",@"error_code",@"type",@"code",@"message",@"detail",@"status"];NSUInteger mask=0;for(NSUInteger n=0;n<keys.count;n++)if(payload[keys[n]])mask|=(1u<<n);_frameInfo[@"rootKeyMask"]=@(mask);
        id kind=payload[@"type"];NSArray*known=@[@"error",@"message_stream_error",@"message_stream_complete",@"resume_conversation_token",@"input_message",@"title_generation",@"message_marker",@"server_ste_metadata",@"conversation_detail_metadata"];
        if(kind){_frameInfo[@"control"]=[known containsObject:kind]?kind:@"other";if(![known containsObject:kind]){NSString*h=WTagHash(kind);if(h)_frameInfo[@"controlTagSHA256"]=h;}}
        id value=payload[@"error"];_frameInfo[@"errorShape"]=!value||value==WNull()?@"none":WDict(value)?@"object":WString(value,WFRAME)?@"string":[value isKindOfClass:NSNumber.class]?@"number":@"other";
        NSDictionary*err=WDict(payload[@"error"])?payload[@"error"]:payload;id code=err[@"code"]?:payload[@"error_code"]?:err[@"type"];
        NSArray*knownCodes=@[@"error",@"server_error",@"internal_server_error",@"internal_error",@"upstream_error",@"rate_limit_exceeded",@"rate_limit_error",@"rate_limited",@"too_many_requests",@"model_cap_exceeded",@"usage_limit_reached",@"unauthorized",@"invalid_token",@"token_expired",@"authentication_error",@"access_denied",@"permission_denied",@"forbidden",@"content_policy_violation",@"timeout",@"request_timeout",@"upstream_timeout",@"gateway_timeout",@"engine_overloaded",@"model_not_found",@"context_length_exceeded"];
        _frameInfo[@"serverCode"]=!code||code==WNull()?@"none":[knownCodes containsObject:code]?code:@"other";
        if(code&&code!=WNull()&&![knownCodes containsObject:code]){NSString*h=WTagHash(code);if(h)_frameInfo[@"serverCodeTagSHA256"]=h;}

    }
    BOOL envelope=WDict(payload)&&(WActiveError(payload[@"error"])||WActiveError(payload[@"error_code"])||[payload[@"type"]isEqual:@"error"]||[payload[@"type"]isEqual:@"message_stream_error"]);
    if([event isEqual:@"error"]||envelope){_failureIssue=[WServerIssue(payload)copy];return[self reject:6 reason:[event isEqual:@"error"]?@"error_event":@"error_envelope"error:error];}
    if([event isEqual:@"delta_encoding"]){if(_encodingSeen||![payload isEqual:@"v1"]){return[self reject:5 reason:@"unsupported_encoding"error:error];}_encodingSeen=YES;return YES;}
    if(!WDict(payload)){return[self reject:4 reason:@"invalid_frame"error:error];}
    if(![event isEqual:@"delta"]) {
        // Newer informational events (unknown names or control types) are skipped, not fatal:
        // they carry no answer text and the message itself still arrives through delta patches.
        if(![event isEqual:@"message"])return YES;
        NSString *kind=payload[@"type"];if(!WString(kind,128))return[self reject:4 reason:@"invalid_frame"error:error];
        if([kind isEqual:@"message_stream_complete"]){if(_complete){return[self reject:4 reason:@"invalid_frame"error:error];}_complete=YES;[events addObject:@{@"type":@"complete"}];return YES;}
        if(![@[@"resume_conversation_token",@"input_message",@"title_generation",@"message_marker",@"server_ste_metadata",@"conversation_detail_metadata"] containsObject:kind])return YES;
        if([kind isEqual:@"title_generation"]&&WUUID(payload[@"conversation_id"])&&WString(payload[@"title"],2000)) {
            if(_state[@"conversation_id"]&&[_state[@"conversation_id"]caseInsensitiveCompare:payload[@"conversation_id"]]!=NSOrderedSame)return[self reject:8 reason:@"identity_mismatch"error:error];
            [events addObject:@{@"type":@"title",@"conversationId":payload[@"conversation_id"],@"title":payload[@"title"]}];
        }else [events addObject:@{@"type":@"status",@"status":kind}];return YES;
    }
    if(!_encodingSeen){return[self reject:5 reason:@"unsupported_encoding"error:error];}
    // Informational delta frames (for example reasoning status) carry none of the patch keys;
    // they change no message state and are skipped. Partial or mixed patch frames stay invalid.
    if(!payload[@"p"]&&!payload[@"o"]&&!payload[@"c"]&&!payload[@"v"])return YES;
    _deltaPayload=[payload retain];
    if(_complete){return[self reject:4 reason:@"invalid_frame"error:error];}
    for(NSString *key in payload)if(![@[@"p",@"o",@"c",@"v"] containsObject:key]){return[self reject:4 reason:@"invalid_frame"error:error];}
    id context=(payload[@"c"]&&payload[@"c"]!=WNull())?payload[@"c"]:_context;
    if(context&&context!=WNull()&&!WInteger(context,2147483647)){return[self reject:4 reason:@"invalid_frame"error:error];}
    BOOL contextChanged=!(context==_context||[context isEqual:_context]);
    NSString *path=(payload[@"p"]&&payload[@"p"]!=WNull())?payload[@"p"]:_path,*operation=(payload[@"o"]&&payload[@"o"]!=WNull())?payload[@"o"]:_operation;
    if(contextChanged) {
        /* One stream can interleave messages, for example a hidden search step and the
         * visible answer, and return to one opened earlier: each context keeps its own
         * message state. Path and operation are not per context: a frame leaves out the
         * ones of the frame just before it, whichever message that was. A context opens
         * with an add or replace of the root; any other change needs one opened before. */
        BOOL opens=[path isEqual:@""]&&([operation isEqual:@"add"]||[operation isEqual:@"replace"]);
        NSDictionary *saved=_contexts[context?:WNull()];id current=_context?:WNull();
        if(!opens&&!saved){return[self reject:4 reason:@"invalid_frame"error:error];}
        if(!_contexts[current]&&[_contexts count]>=WCONTEXTS){return[self reject:4 reason:@"invalid_frame"error:error];}
        if(!_contexts)_contexts=[[NSMutableDictionary alloc]init];
        _contexts[current]=@{@"state":[[_state copy]autorelease],@"visible":@(_visibleMessage)};
        if(!opens){[_state setDictionary:saved[@"state"]];_visibleMessage=[saved[@"visible"]boolValue];}
    }
    if(!WPath(path)||!WString(operation,32)||![@[@"add",@"replace",@"remove",@"append",@"truncate",@"patch"] containsObject:operation]){return[self reject:4 reason:@"invalid_frame"error:error];}
    NSMutableDictionary *next=[[_state mutableCopy]autorelease];BOOL applied=YES;
    /* One frame can carry hundreds of patches when a visual answer settles (696 seen); the frame bound limits them. */
    if([operation isEqual:@"patch"]){if(!WArray(payload[@"v"])||[payload[@"v"] count]>WNODES*4){return[self reject:4 reason:@"invalid_frame"error:error];}
        for(id patch in payload[@"v"]){if(!WDict(patch)||[patch count]<2||[patch count]>3){applied=NO;break;}for(NSString *key in patch)if(![@[@"p",@"o",@"v"] containsObject:key])applied=NO;
            if(!applied){break;}NSDictionary *before=_metadataDrops?nil:[[next copy]autorelease];const char *why=NULL;NSString *dropped=WPatchOrDropMetadata(next,patch[@"p"],patch[@"o"],patch[@"v"],NO,&why);
            if(!dropped){applied=NO;break;}if([dropped length])[self noteDrop:dropped index:[payload[@"v"] indexOfObjectIdenticalTo:patch] patch:patch reason:why before:before];}
        /* The bounds of the whole message are checked once per frame, not after each of its patches. */
        NSUInteger count=0;if(applied&&!WTree(next,0,&count))applied=NO;
    }else{NSDictionary *before=_metadataDrops?nil:[[next copy]autorelease];const char *why=NULL;NSString *dropped=WPatchOrDropMetadata(next,path,operation,payload[@"v"],YES,&why);applied=dropped!=nil;
        if([dropped length])[self noteDrop:dropped index:NSNotFound patch:@{@"p":path,@"o":operation,@"v":payload[@"v"]?:WNull()} reason:why before:before];}
    if(!applied)return[self reject:4 reason:@"invalid_patch"error:error];
    if(WActiveError(next[@"error"])||WActiveError(next[@"error_code"])){_failureIssue=[WServerIssue(next)copy];return[self reject:6 reason:@"delta_error_state"error:error];}
    id conversationID=next[@"conversation_id"],oldConversation=_state[@"conversation_id"],message=next[@"message"];
    if(conversationID&&!WUUID(conversationID)){return[self reject:4 reason:@"invalid_frame"error:error];}
    if(oldConversation&&conversationID&&[oldConversation caseInsensitiveCompare:conversationID]!=NSOrderedSame){return[self reject:8 reason:@"identity_mismatch"error:error];}
    if(oldConversation&&!conversationID){return[self reject:8 reason:@"identity_mismatch"error:error];}
    NSDictionary *dto=nil;if(message&&message!=WNull()){if(!conversationID){return[self reject:8 reason:@"identity_mismatch"error:error];}dto=WMessage(message,nil,error);if(!dto){[self failure:(error&&*error)?(*error).code:1 reason:@"invalid_message"];return NO;}}
    id priorMessage=_state[@"message"];
    if(WDict(priorMessage)&&WDict(message)&&![priorMessage[@"id"] isEqual:message[@"id"]]&& !([path isEqual:@""]&&([operation isEqual:@"add"]||[operation isEqual:@"replace"]))) {return[self reject:8 reason:@"identity_mismatch"error:error];}
    /* Every new identity is emitted before its snapshot; hidden messages do not
     * leak their IDs/content into presentation events. */
    if([dto count]) {
        /* _visibleMessage is [WMessage(_state[@"message"]) count]>0, kept from the
         * delta that stored that message instead of projecting it again. */
        id oldMessage=_state[@"message"];
        if(![oldConversation isEqual:conversationID]||!_visibleMessage||![oldMessage[@"id"] isEqual:message[@"id"]])
            [events addObject:@{@"type":@"identity",@"conversationId":conversationID,@"messageId":message[@"id"]}];
        [events addObject:@{@"type":@"messageSnapshot",@"conversationId":conversationID,@"message":dto}];
        if(message[@"status"]&&message[@"status"]!=WNull())[events addObject:@{@"type":@"status",@"status":message[@"status"],@"conversationId":conversationID,@"messageId":message[@"id"]}];
    }
    if(!dto.count&&WDict(message)&&[message[@"author"][@"role"]isEqual:@"assistant"]&&([message[@"channel"]isEqual:@"analysis"]||[@[@"reasoning_recap",@"thoughts"]containsObject:message[@"content"][@"content_type"]])&&[message[@"status"]isEqual:@"in_progress"]){
        NSString *summary=WReasoningSummary(message);
        [events addObject:@{@"type":@"status",@"status":@"in_progress",@"phase":@"thinking",@"label":summary?:@""}];
    }
    if(!dto.count&&WDict(message)){BOOL image=WImageTool(message);
        if([message[@"author"][@"role"]isEqual:@"assistant"]&&[message[@"recipient"]isKindOfClass:NSString.class]&&![message[@"recipient"]isEqual:@"all"]&&!_callShape)_callShape=[WCallShape(message)copy];
        if([message[@"author"][@"role"]isEqual:@"tool"]||image){_toolFrames++;if(!_toolShape||image){[_toolShape release];_toolShape=[WToolShape(message)copy];}}
        /* Once per message: the answer shows an image being made while the tool works. */
        if(image&&WString(message[@"id"],128)&&![message[@"id"]isEqual:_imageToolMessage]){[_imageToolMessage release];_imageToolMessage=[message[@"id"]copy];
            [events addObject:@{@"type":@"status",@"status":@"in_progress",@"phase":@"making_image",@"label":@""}];}
        /* A visible Python run of this turn: its card shows while it runs and the answer
         * streams (the read-back after the answer replaces it). A status carries every run
         * when one starts, ends or prints, not on each character of its code. */
        NSMutableDictionary *call=WRunCall(message);BOOL tool=[message[@"author"][@"role"]isEqual:@"tool"]&&WPythonName(message[@"author"][@"name"]);
        if(call||tool){
            if(!_runs)_runs=[[NSMutableArray alloc]init];
            if(call){NSMutableDictionary *run=nil;for(NSMutableDictionary *r in _runs)if([r[@"id"]length]&&[r[@"id"]isEqual:call[@"id"]])run=r;
                if(run)run[@"code"]=call[@"code"];else if(_runs.count<16){[_runs addObject:call];run=call;}
                _openRun=run;}
            else if(_openRun&&!WHiddenRun(message))WRunResult(_openRun,message);
            NSMutableString *sig=[NSMutableString string];for(NSDictionary *r in _runs){NSString *first=[[r[@"code"]componentsSeparatedByString:@"\n"]objectAtIndex:0];[sig appendFormat:@"%@|%@|%lu|%lu|%@;",r[@"id"],r[@"status"],(unsigned long)[r[@"output"]count],(unsigned long)[[r[@"output"]lastObject][@"text"]length],first.length>8?@"code":@""];}
            if(![sig isEqual:_runsSignature]){[_runsSignature release];_runsSignature=[sig copy];
                NSMutableArray *copies=[NSMutableArray array];for(NSDictionary *r in _runs)[copies addObject:[[r copy]autorelease]];
                [events addObject:@{@"type":@"status",@"status":@"in_progress",@"runs":copies}];}
        }}
    _deltaFrames++;
    if(WDict(message)&&[message[@"author"][@"role"]isEqual:@"assistant"]){
        if([message[@"channel"]isEqual:@"analysis"])_analysisFrames++;
        if([dto count])_visibleAssistantFrames++;else _hiddenAssistantFrames++;
    }
    NSString *nextPath=[path copy],*nextOperation=[operation copy];id nextContext=[context copy];
    [_state setDictionary:next];_visibleMessage=[dto count]>0;[_path release];_path=nextPath;[_operation release];_operation=nextOperation;[_context release];_context=nextContext;return YES;
}
- (NSDictionary *)diagnostics{return @{@"bytes":@(_bytes),@"frames":@(_events),@"deltaFrames":@(_deltaFrames),@"analysisFrames":@(_analysisFrames),@"hiddenAssistantFrames":@(_hiddenAssistantFrames),@"visibleAssistantFrames":@(_visibleAssistantFrames),@"pendingFrameBytes":@(_pending.length),@"metadataDrops":@(_metadataDrops),@"toolFrames":@(_toolFrames),@"toolShape":_toolShape?:@{},@"callShape":_callShape?:@{},@"firstMetadataDrop":_firstDrop?:@{},@"failure":_failureInfo?:@{}};}
- (NSArray *)feed:(NSData *)bytes final:(BOOL)final error:(NSError **)error {
    if(error)*error=nil;if(_failed)return WFail(error,4);
    if(![bytes isKindOfClass:[NSData class]]||[bytes length]>WSTREAM-_bytes)return [self fail:error code:2];_bytes+=[bytes length];
    NSMutableArray *events=[NSMutableArray array];const unsigned char *input=[bytes bytes];NSUInteger queuedBytes=0,length=[bytes length],i=0;
    /* Append line by line, never past the frame bound, so a large caller chunk
     * cannot bypass it or force an equally large temporary copy. A frame that
     * outgrows WFRAME fails with WFRAME+1 pending bytes, as when bytes were
     * appended one at a time. UTF8 is decoded per full frame. */
    while(i<length) {
        const unsigned char *newline=memchr(input+i,'\n',length-i);NSUInteger take=newline?(NSUInteger)(newline-(input+i))+1:length-i;
        if([_pending length]+take>WFRAME){[_pending appendBytes:input+i length:WFRAME+1-[_pending length]];[_frameInfo release];_frameInfo=[@{@"event":@"unparsed",@"frameBytes":@(_pending.length)}mutableCopy];_blocks++;[_failureEvents release];_failureEvents=[events copy];return [self fail:error code:2];}
        [_pending appendBytes:input+i length:take];i+=take;
        if(!newline)break;NSUInteger n=[_pending length];const unsigned char *p=[_pending bytes];NSUInteger end=n-1;if(end&&p[end-1]=='\r')end--;
        BOOL boundary=end==0||p[end-1]=='\n';if(!boundary)continue;
        /* A caller may feed thousands of tiny chunks inside one outer pool.
         * Drain patch clones and JSON temporaries per complete frame. */
        NSAutoreleasePool *pool=[[NSAutoreleasePool alloc]init];NSError *blockError=nil;NSUInteger before=[events count];
        NSData *block=[NSData dataWithBytes:p length:end];BOOL valid=[self block:block events:events error:&blockError];[blockError retain];
        BOOL overflow=[events count]>256;
        /* The exact compact JSON length of each event, computed without writing it. */
        if(valid&&!overflow)for(NSUInteger e=before;e<[events count];e++) {
            unsigned long long encoded=0;
            if(!CGXAPIJSONWrittenLength(events[e],WJSON-queuedBytes,&encoded)){overflow=YES;break;}queuedBytes+=(NSUInteger)encoded;
        }
        [pool drain];[_pending setLength:0];
        if(!valid){[self failure:blockError.code reason:@"invalid_frame"];[_failureEvents release];_failureEvents=[[events subarrayWithRange:NSMakeRange(0,before)]copy];_failed=YES;[_state removeAllObjects];if(error)*error=[blockError autorelease];else[blockError release];return nil;}
        [blockError release];if(overflow){[_failureEvents release];_failureEvents=[[events subarrayWithRange:NSMakeRange(0,before)]copy];return [self fail:error code:2];}
    }
    if(final&&[_pending length]){[_frameInfo release];_frameInfo=[@{@"event":@"eof",@"pendingBytes":@(_pending.length)}mutableCopy];[_failureEvents release];_failureEvents=[events copy];return [self fail:error code:7];}
    if(final&&!_done){[_frameInfo release];_frameInfo=[@{@"event":@"eof",@"pendingBytes":@0}mutableCopy];[_failureEvents release];_failureEvents=[events copy];return [self fail:error code:7];}
    return events;
}
- (void)dealloc {[_runs release];[_runsSignature release];[_toolShape release];[_callShape release];[_imageToolMessage release];[_firstDrop release];[_contexts release];[_deltaPayload release];[_frameInfo release];[_failureInfo release];[_failureEvents release];[_failureIssue release];[_pending release];[_state release];[_path release];[_operation release];[_context release];[super dealloc];}
@end
