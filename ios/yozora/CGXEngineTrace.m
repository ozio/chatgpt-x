#import "CGXEngineTrace.h"
#include <mach/mach_time.h>

// A read-only sample of the top document. Resource Timing entries represent
// completed fetches. Requests still in flight can be absent when this runs.
NSString *const CGXTraceSampleScript =
@"(function(){"
 "if(window!==window.top)return '';"
 "var t=window.__cgxBrowserTrace;"
 "if(!t){"
 "t=window.__cgxBrowserTrace={id:Date.now().toString(36)+Math.random().toString(36).slice(2),n:0,errors:[]};"
 "var append=function(type,error,url,line,column){"
 "var name=error&&error.name||'';"
 "if(!/^(Error|TypeError|SyntaxError|ReferenceError|RangeError|URIError|EvalError|AggregateError|DOMException)$/.test(name))name='';"
 "var symbol='',m;"
 "if(name==='ReferenceError'&&typeof error.message==='string'&&error.message.length<=128){"
 "m=/^Can't find variable: ([A-Za-z_$][A-Za-z0-9_$]{0,47})$/.exec(error.message)||"
 "/^([A-Za-z_$][A-Za-z0-9_$]{0,47}) is not defined$/.exec(error.message);"
 "if(m)symbol=m[1];}"
 "if(error){"
 "url=url||error.sourceURL||error.fileName;"
 "line=line||error.line||error.lineNumber;"
 "column=column||error.column||error.columnNumber;"
 "if((!url||!line)&&typeof error.stack==='string'){"
 "m=/(https?:\\/\\/[^\\s()]+):(\\d{1,7}):(\\d{1,7})\\)?$/m.exec(error.stack.slice(0,4096));"
 "if(m){url=m[1];line=Number(m[2]);column=Number(m[3]);}}}"
 "t.errors.push({sequence:++t.n,type:type,errorClass:name,symbol:symbol,url:typeof url==='string'?url.slice(0,512):'',line:line||0,column:column||0});"
 "if(t.errors.length>24)t.errors.shift();};"
 "window.addEventListener('error',function(e){"
 "var target=e.target;"
 "if(target&&target!==window&&(target.src||target.href))append('resource',null,target.src||target.href);"
 "else append('exception',e.error,e.filename,e.lineno,e.colno);},true);"
 "window.addEventListener('unhandledrejection',function(e){append('rejection',e.reason);});"
 "}"
 "var title=(document.title||'').toLowerCase(),stop=null;"
 "var nav=window.performance&&performance.getEntriesByType?performance.getEntriesByType('navigation'):[],"
 "status=nav.length&&nav[0].responseStatus||0;"
 "if(status===429||status===403)stop={kind:'http_status',status:status,source:'navigation_timing',main:true};"
 "var titles=['just a moment','attention required','access denied','too many requests','unusual activity'];"
 "var markers=['challenge-form','cf-challenge-running','cf-error-details'];"
 "var j;"
 "for(j=0;!stop&&j<titles.length;j++)if(title.indexOf(titles[j])!==-1)stop={kind:'title',marker:titles[j],source:'page_dom'};"
 "for(j=0;!stop&&j<markers.length;j++)if(document.getElementById(markers[j]))stop={kind:'dom_marker',marker:markers[j],source:'page_dom'};"
 "var visible=function(el){var r=el.getBoundingClientRect(),s=getComputedStyle(el);return r.width>0&&r.height>0&&r.bottom>0&&r.right>0&&r.top<innerHeight&&r.left<innerWidth&&s.visibility!=='hidden'&&s.display!=='none'&&Number(s.opacity)>0;};"
 "var a=document.querySelectorAll('button,a,input,[role=button]'),keys={},i,el,v;"
 "for(i=0;i<a.length&&i<250;i++){el=a[i];if(!visible(el))continue;"
 "v=[el.textContent,el.getAttribute('aria-label'),el.getAttribute('href'),el.getAttribute('type'),el.getAttribute('name')].join(' ').toLowerCase();"
 "if(/google/.test(v))keys.google=true;"
 "if(/microsoft/.test(v))keys.microsoft=true;"
 "if(/apple/.test(v))keys.apple=true;"
 "if(/email|e-mail|электронн/.test(v))keys.email=true;"
 "if(/phone|телефон/.test(v))keys.phone=true;"
 "}"
 "var p=window.performance,e=p&&p.getEntriesByType?p.getEntriesByType('resource'):null,ty={};"
 "if(e)for(i=0;i<e.length;i++){v=e[i].initiatorType||'other';ty[v]=(ty[v]||0)+1;}"
 "return JSON.stringify({host:location.hostname,https:location.protocol==='https:',"
 "status:status,stop:!!stop,stopReason:stop,documentId:t.id,jsErrors:t.errors,choices:Object.keys(keys),resources:e?e.length:null,types:ty,"
 "timingNow:p&&p.now?Math.round(p.now()):null,viewport:[innerWidth,innerHeight],"
 "fixture:document.documentElement.getAttribute('data-comparison-ready')==='true'});"
 "})()";

static NSMutableArray *Events;
static NSMutableSet *Documents;
static NSMutableDictionary *LastPageSequence;
static NSDictionary *HTTPStop;
static BOOL Registered;
static NSUInteger Dropped;
static uint64_t Started;

static NSString *SafeURL(NSURL *url) {
    NSString *scheme = url.scheme.lowercaseString, *host = url.host.lowercaseString;
    if (!host.length || host.length > 255 || ![@[@"http", @"https"] containsObject:scheme]) return nil;
    NSString *origin = [NSString stringWithFormat:@"%@://%@", scheme, host];
    NSString *path = url.path ?: @"/";
    BOOL fixture = [host isEqual:@"localhost"] && [url.port integerValue] == 19443;
    if (fixture && path.length < 100) return [origin stringByAppendingString:path];
    if ([host isEqual:@"chatgpt.com"] && path.length <= 150 &&
        [path rangeOfString:@"^/cdn/assets/[A-Za-z0-9_-][A-Za-z0-9_.-]{0,127}\\.m?js$"
                    options:NSRegularExpressionSearch].location != NSNotFound)
        return [origin stringByAppendingString:path];
    if ([@[@"/", @"/auth/login", @"/log-in", @"/auth/callback", @"/api/auth/callback"] containsObject:path])
        return [origin stringByAppendingString:path];
    return origin;
}

static NSString *DocumentKey(NSURL *url) {
    // Only kept in process. Query and fragment never enter the exported trace.
    return SafeURL(url) ? [url.absoluteString componentsSeparatedByString:@"#"][0] : nil;
}

static void Append(NSMutableDictionary *event, NSURL *url) {
    if (Events.count >= 240) { ++Dropped; return; }
    mach_timebase_info_data_t timebase;
    mach_timebase_info(&timebase);
    event[@"ms"] = @((double)(mach_absolute_time() - Started) * timebase.numer / timebase.denom / 1e6);
    if (url) event[@"url"] = SafeURL(url) ?: @"";
    [Events addObject:event];
}

static void Network(NSString *kind, NSURL *url, NSURL *target, NSInteger code, NSString *source, NSString *domain) {
    @synchronized([NSURLProtocol class]) {
        if (!Events) return;
        NSString *key = DocumentKey(url);
        BOOL main = key && [Documents containsObject:key];
        NSMutableDictionary *event = [NSMutableDictionary dictionaryWithDictionary:
            @{@"kind":kind, @"source":source, @"main":@(main)}];
        if (target) event[@"target"] = SafeURL(target) ?: @"";
        if ([kind isEqual:@"load_error"]) {
            event[@"code"] = @(code);
            event[@"domain"] = domain ?: @"";
        } else {
            event[@"status"] = @(code);
        }
        if (main && [kind isEqual:@"redirect"] && DocumentKey(target)) [Documents addObject:DocumentKey(target)];
        if ([kind isEqual:@"response"] && (code == 429 || (main && code == 403)) && !HTTPStop)
            HTTPStop = [@{@"kind":@"http_status", @"status":@(code), @"source":source, @"main":@(main)} retain];
        Append(event,url);
    }
}

void CGXComparisonYozoraNetwork(const char *kind, const char *url, const char *target, int value, const char *domain) {
    @autoreleasepool {
        NSURL *from = url && *url ? [NSURL URLWithString:[NSString stringWithUTF8String:url]] : nil;
        NSURL *to = target && *target ? [NSURL URLWithString:[NSString stringWithUTF8String:target]] : nil;
        Network([NSString stringWithUTF8String:kind],from,to,value,@"yozora_loader",
                domain ? [NSString stringWithUTF8String:domain] : nil);
    }
}

#ifndef CGX_USE_YOZORA
@interface CGXTraceProtocol : NSURLProtocol <NSURLConnectionDataDelegate>
@end

@implementation CGXTraceProtocol {
    NSURLConnection *_connection;
    BOOL _terminal;
}

static NSString *const TraceForwarded = @"CGXComparisonForwarded";

+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
    @synchronized([NSURLProtocol class]) {
        return Events && SafeURL(request.URL) && ![NSURLProtocol propertyForKey:TraceForwarded inRequest:request];
    }
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request { return request; }

- (void)startLoading {
    NSMutableURLRequest *request = [[self.request mutableCopy] autorelease];
    [NSURLProtocol setProperty:@YES forKey:TraceForwarded inRequest:request];
    _connection = [[NSURLConnection alloc] initWithRequest:request delegate:self startImmediately:NO];
    [_connection scheduleInRunLoop:[NSRunLoop currentRunLoop] forMode:NSRunLoopCommonModes];
    [_connection start];
}

- (NSURLRequest *)connection:(NSURLConnection *)connection willSendRequest:(NSURLRequest *)request
            redirectResponse:(NSURLResponse *)response {
    if (!response || _terminal) return request;
    if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
        Network(@"redirect",response.URL,request.URL,[(NSHTTPURLResponse *)response statusCode],
                @"webport_urlprotocol",nil);
    }
    NSMutableURLRequest *redirect = [[request mutableCopy] autorelease];
    [NSURLProtocol removePropertyForKey:TraceForwarded inRequest:redirect];
    _terminal = YES;
    [self.client URLProtocol:self wasRedirectedToRequest:redirect redirectResponse:response];
    [connection cancel];
    return nil;
}

- (void)connection:(NSURLConnection *)connection didReceiveResponse:(NSURLResponse *)response {
    (void)connection;
    if (_terminal) return;
    if ([response isKindOfClass:[NSHTTPURLResponse class]])
        Network(@"response",response.URL,nil,[(NSHTTPURLResponse *)response statusCode],@"webport_urlprotocol",nil);
    [self.client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];
}

- (void)connection:(NSURLConnection *)connection didReceiveData:(NSData *)data {
    (void)connection;
    if (!_terminal) [self.client URLProtocol:self didLoadData:data];
}

- (void)connectionDidFinishLoading:(NSURLConnection *)connection {
    (void)connection;
    if (_terminal) return;
    _terminal = YES;
    [self.client URLProtocolDidFinishLoading:self];
}

- (void)connection:(NSURLConnection *)connection didFailWithError:(NSError *)error {
    (void)connection;
    if (_terminal) return;
    _terminal = YES;
    CGXTraceLoadError(self.request.URL,error,@"webport_urlprotocol");
    [self.client URLProtocol:self didFailWithError:error];
}

- (void)stopLoading { _terminal = YES; [_connection cancel]; }
- (void)dealloc { [_connection cancel]; [_connection release]; [super dealloc]; }
@end
#endif

void CGXTraceBegin(NSURL *initialURL) {
    @synchronized([NSURLProtocol class]) {
        Events = [NSMutableArray new];
        Documents = [NSMutableSet new];
        LastPageSequence = [NSMutableDictionary new];
        if (DocumentKey(initialURL)) [Documents addObject:DocumentKey(initialURL)];
        Started = mach_absolute_time();
        Dropped = 0;
#ifndef CGX_USE_YOZORA
        Registered = [NSURLProtocol registerClass:[CGXTraceProtocol class]];
#endif
    }
}

NSDictionary *CGXTraceHTTPStop(void) {
    @synchronized([NSURLProtocol class]) { return [[HTTPStop retain] autorelease]; }
}

NSDictionary *CGXTraceEnd(void) {
    @synchronized([NSURLProtocol class]) {
#ifndef CGX_USE_YOZORA
        if (Registered) [NSURLProtocol unregisterClass:[CGXTraceProtocol class]];
#endif
#ifdef CGX_USE_YOZORA
        NSString *httpLayer = @"engine_loader";
#else
        NSString *httpLayer = @"url_loading_system";
#endif
        NSDictionary *report = @{@"events":[NSArray arrayWithArray:Events ?: @[]],
                                 @"dropped":@(Dropped), @"urlProtocolRegistered":@(Registered),
                                 @"httpLayer":httpLayer};
        [Events release]; Events = nil;
        [Documents release]; Documents = nil;
        [LastPageSequence release]; LastPageSequence = nil;
        [HTTPStop release]; HTTPStop = nil;
        Registered = NO;
        return report;
    }
}

void CGXTraceNavigation(NSURL *url, BOOL main, BOOL allowed) {
    @synchronized([NSURLProtocol class]) {
        if (!Events) return;
        if (main && allowed && DocumentKey(url)) [Documents addObject:DocumentKey(url)];
        Append([NSMutableDictionary dictionaryWithDictionary:@{@"kind":@"navigation",
            @"source":@"webport_delegate", @"main":@(main), @"allowed":@(allowed)}],url);
    }
}

void CGXTraceLoadError(NSURL *url, NSError *error, NSString *source) {
    if (error.code == NSURLErrorCancelled) return;
    NSURL *failing = error.userInfo[NSURLErrorFailingURLErrorKey];
    if (![failing isKindOfClass:[NSURL class]]) failing = url;
    Network(@"load_error",failing,nil,error.code,source,error.domain);
}

static NSString *ReferenceSymbol(id value) {
    if (![value isKindOfClass:NSString.class] || [value length] > 48) return nil;
    return [value rangeOfString:@"^[A-Za-z_$][A-Za-z0-9_$]*$"
                        options:NSRegularExpressionSearch].location == NSNotFound ? nil : value;
}

void CGXTracePageErrors(NSArray *errors, NSString *document, NSString *host) {
    if (![errors isKindOfClass:[NSArray class]] || ![document isKindOfClass:[NSString class]] ||
        document.length > 64 || ![host isKindOfClass:[NSString class]] || host.length > 255) return;
    @synchronized([NSURLProtocol class]) {
        if (!Events) return;
        NSUInteger last = [LastPageSequence[document] unsignedIntegerValue];
        for (NSDictionary *event in errors) {
            if (![event isKindOfClass:[NSDictionary class]]) continue;
            if (![event[@"sequence"] isKindOfClass:[NSNumber class]]) continue;
            NSUInteger sequence = [event[@"sequence"] unsignedIntegerValue];
            if (sequence <= last || ![@[@"exception",@"rejection",@"resource"] containsObject:event[@"type"]]) continue;
            NSURL *url = [event[@"url"] isKindOfClass:[NSString class]] ? [NSURL URLWithString:event[@"url"]] : nil;
            NSString *code = event[@"errorClass"];
            if (![@[@"Error",@"TypeError",@"SyntaxError",@"ReferenceError",@"RangeError",@"URIError",
                    @"EvalError",@"AggregateError",@"DOMException"] containsObject:code]) code = @"";
            NSNumber *line = [event[@"line"] isKindOfClass:[NSNumber class]] ? event[@"line"] : @0;
            NSNumber *column = [event[@"column"] isKindOfClass:[NSNumber class]] ? event[@"column"] : @0;
            BOOL failedResource = [event[@"type"] isEqual:@"resource"];
            NSMutableDictionary *row = [NSMutableDictionary dictionaryWithDictionary:@{
                @"kind":failedResource ? @"load_error" : @"js_error", @"source":@"page_event",
                @"type":event[@"type"], @"host":host, @"errorClass":code, @"line":line, @"column":column
            }];
            if ([code isEqual:@"ReferenceError"]) {
                NSString *symbol = ReferenceSymbol(event[@"symbol"]);
                if (symbol) row[@"symbol"] = symbol;
            }
            Append(row,url);
            last = sequence;
        }
        if (LastPageSequence.count < 24 || LastPageSequence[document])
            LastPageSequence[document] = @(last);
    }
}

void CGXComparisonYozoraJavaScript(const char *url, unsigned line, unsigned column) {
    @autoreleasepool {
        NSURL *sourceURL = url && *url ? [NSURL URLWithString:[NSString stringWithUTF8String:url]] : nil;
        @synchronized([NSURLProtocol class]) {
            if (!Events) return;
            Append([NSMutableDictionary dictionaryWithDictionary:@{@"kind":@"js_error",
                @"source":@"yozora_console", @"type":@"exception", @"line":@(line), @"column":@(column)}],sourceURL);
        }
    }
}

void OR6ComparisonYozoraNetwork(const char *kind, const char *url, const char *target, int value, const char *domain) {
    CGXComparisonYozoraNetwork(kind, url, target, value, domain);
}

void OR6ComparisonYozoraJavaScript(const char *url, unsigned line, unsigned column) {
    CGXComparisonYozoraJavaScript(url, line, column);
}
