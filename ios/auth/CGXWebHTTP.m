#import "CGXWebHTTP.h"
#import <CFNetwork/CFNetwork.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <mach/mach_time.h>
#include <math.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdint.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>
#include <zlib.h>
#include <mbedtls/ctr_drbg.h>
#include <mbedtls/entropy.h>
#include <mbedtls/net_sockets.h>
#include <mbedtls/ssl.h>
#include <psa/crypto.h>

NSString * const CGXWebHTTPErrorDomain = @"CGXWebHTTP";
static const NSUInteger WHRequestLimit = 1024 * 1024;
static const NSUInteger WHResponseLimit = 8 * 1024 * 1024;
static const NSUInteger WHHeaderLimit = 64 * 1024;
static const NSUInteger WHLineLimit = 16 * 1024;

static pthread_mutex_t WHLibraryLock = PTHREAD_MUTEX_INITIALIZER;
static pthread_once_t WHClockOnce = PTHREAD_ONCE_INIT;
static mach_timebase_info_data_t WHClockScale;
static BOOL WHPSAReady = NO;

static void WHClockInit(void) { mach_timebase_info(&WHClockScale); }
static double WHNow(void) {
    pthread_once(&WHClockOnce, WHClockInit);
    return ((double)mach_absolute_time() * WHClockScale.numer / WHClockScale.denom) / 1000000000.0;
}
static NSError *WHError(CGXWebHTTPErrorCode code, NSString *reason) {
    return [NSError errorWithDomain:CGXWebHTTPErrorDomain code:code
        userInfo:@{NSLocalizedDescriptionKey: [@"http_" stringByAppendingString:reason]}];
}
static BOOL WHFail(NSError **error, CGXWebHTTPErrorCode code, NSString *reason) {
    if (error) *error = WHError(code, reason);
    return NO;
}
static BOOL WHAlive(double deadline, BOOL (^cancelled)(void), NSError **error) {
    @try {
        if (cancelled && cancelled()) return WHFail(error, CGXWebHTTPCancelled, @"cancelled");
    } @catch(NSException *exception) {
        (void)exception;return WHFail(error,CGXWebHTTPInvalidRequest,@"request_failed");
    }
    if (WHNow() >= deadline) return WHFail(error, CGXWebHTTPTimeout, @"timeout");
    return YES;
}
static BOOL WHTokenByte(unsigned char c) {
    if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')) return YES;
    switch (c) {
        case '!': case '#': case '$': case '%': case '&': case '\'': case '*':
        case '+': case '-': case '.': case '^': case '_': case 0x60: case '|': case '~': return YES;
        default: return NO;
    }
}
static BOOL WHToken(NSString *s) {
    NSData *b = [s dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:NO];
    if (!b.length) return NO;
    const unsigned char *p = b.bytes;
    for (NSUInteger i = 0; i < b.length; i++) if (!WHTokenByte(p[i])) return NO;
    return YES;
}
static BOOL WHHeaderValue(NSString *s) {
    NSData *b = [s dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:NO];
    if (!b && s.length) return NO;
    const unsigned char *p = b.bytes;
    for (NSUInteger i = 0; i < b.length; i++)
        if ((p[i] < 32 && p[i] != '\t') || p[i] == 127) return NO;
    return YES;
}
static NSString *WHTrim(NSString *s) {
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" \t"]];
}
static NSString *WHHeaderName(NSString *lower) {
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *p in [lower componentsSeparatedByString:@"-"]) {
        if (!p.length) { [parts addObject:@""]; continue; }
        [parts addObject:[[[p substringToIndex:1] uppercaseString]
            stringByAppendingString:[p substringFromIndex:1]]];
    }
    return [parts componentsJoinedByString:@"-"];
}
static BOOL WHDecimal(NSString *s, NSUInteger bound, NSUInteger *value) {
    NSData *d = [s dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:NO];
    if (!d.length) return NO;
    const unsigned char *p = d.bytes; NSUInteger n = 0;
    for (NSUInteger i = 0; i < d.length; i++) {
        if (p[i] < '0' || p[i] > '9' || n > bound / 10) return NO;
        NSUInteger digit = p[i] - '0';
        if (n * 10 > bound - digit) return NO;
        n = n * 10 + digit;
    }
    *value = n; return YES;
}
static NSString *WHTarget(NSURL *url, NSError **error) {
    NSString *path = [(id)CFURLCopyPath((CFURLRef)url) autorelease];
    NSString *query = [(id)CFURLCopyQueryString((CFURLRef)url, NULL) autorelease];
    if (!path.length) path = @"/";
    if(path.length>WHLineLimit || query.length>WHLineLimit ||
        path.length+query.length+(query?1:0)>WHLineLimit){
        WHFail(error,CGXWebHTTPInvalidRequest,@"invalid_target");return nil;
    }
    if (![path hasPrefix:@"/"]) { WHFail(error, CGXWebHTTPInvalidRequest, @"invalid_target"); return nil; }
    NSString *target = query ? [path stringByAppendingFormat:@"?%@", query] : path;
    NSData *ascii = [target dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:NO];
    if (!ascii || ascii.length > WHLineLimit) {
        WHFail(error, CGXWebHTTPInvalidRequest, @"invalid_target"); return nil;
    }
    const unsigned char *p = ascii.bytes;
    for (NSUInteger i = 0; i < ascii.length; i++) {
        if (p[i] <= 32 || p[i] >= 127 || p[i] == '#' || p[i] == '\\') {
            WHFail(error, CGXWebHTTPInvalidRequest, @"invalid_target"); return nil;
        }
        if (p[i] == '%') {
            if (i + 2 >= ascii.length) {
                WHFail(error, CGXWebHTTPInvalidRequest, @"invalid_escape"); return nil;
            }
            for (NSUInteger j = 1; j <= 2; j++) {
                unsigned char c = p[i+j];
                if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F'))) {
                    WHFail(error, CGXWebHTTPInvalidRequest, @"invalid_escape"); return nil;
                }
            }
            i += 2;
        }
    }
    return target;
}
static BOOL WHValidateURL(NSURL *url, NSSet *allowedHosts, NSError **error) {
    if (![url isKindOfClass:[NSURL class]] || ![[url.scheme lowercaseString] isEqualToString:@"https"] ||
        url.user || url.password || ![allowedHosts isKindOfClass:[NSSet class]]) {
        return WHFail(error, CGXWebHTTPInvalidRequest, @"destination_not_allowed");
    }
    NSString *rawHost=url.host;
    if(!rawHost.length || rawHost.length>253)
        return WHFail(error,CGXWebHTTPInvalidRequest,@"invalid_host");
    NSString *host=[rawHost lowercaseString];
    NSData *ascii=[host dataUsingEncoding:NSASCIIStringEncoding allowLossyConversion:NO];
    if(!ascii || [host rangeOfCharacterFromSet:
        [[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789.-"] invertedSet]].location!=NSNotFound)
        return WHFail(error,CGXWebHTTPInvalidRequest,@"invalid_host");
    if(![allowedHosts containsObject:host])
        return WHFail(error,CGXWebHTTPInvalidRequest,@"destination_not_allowed");
    NSNumber *port=url.port;
#if defined(CGX_WEB_HTTP_TESTING)
    if(port && (port.longLongValue<1 || port.longLongValue>65535))
#else
    if(port && port.integerValue!=443)
#endif
        return WHFail(error,CGXWebHTTPInvalidRequest,@"port_not_allowed");
    return WHTarget(url,error)!=nil;
}
@interface WHBodyEvents : NSObject <NSStreamDelegate> {
@public BOOL readable, ended, failed;
}
@end
@implementation WHBodyEvents
- (void)stream:(NSStream *)stream handleEvent:(NSStreamEvent)event {
    (void)stream;
    if(event & NSStreamEventHasBytesAvailable)readable=YES;
    if(event & NSStreamEventEndEncountered)ended=YES;
    if(event & NSStreamEventErrorOccurred)failed=YES;
}
@end
static NSData *WHBody(NSURLRequest *request, double deadline, BOOL (^cancelled)(void), NSError **error) {
    NSData *body = request.HTTPBody;
    NSInputStream *stream = request.HTTPBodyStream;
    if (body && stream) {
        WHFail(error, CGXWebHTTPInvalidRequest, @"ambiguous_body"); return nil;
    }
    if (body) {
        if (![body isKindOfClass:[NSData class]] || body.length > WHRequestLimit) {
            WHFail(error, CGXWebHTTPSizeLimit, @"request_too_large"); return nil;
        }
        return [[body copy] autorelease];
    }
    if (!stream) return [NSData data];
    NSMutableData *result = [NSMutableData data];
    NSString *mode=@"CGXWebHTTPBodyStream";
    id previousDelegate=[[stream delegate] retain];
    WHBodyEvents *events=[WHBodyEvents new];
    @try {
        [stream setDelegate:events];
        [stream scheduleInRunLoop:[NSRunLoop currentRunLoop] forMode:mode];
        [stream open];
        for (;;) {
            if (!WHAlive(deadline, cancelled, error)) return nil;
            NSStreamStatus status = stream.streamStatus;
            if (events->failed || status == NSStreamStatusError || status == NSStreamStatusClosed ||
                status == NSStreamStatusNotOpen) {
                WHFail(error, CGXWebHTTPBodyStreamFailure, @"request_stream_failed"); return nil;
            }
            if (events->ended || status == NSStreamStatusAtEnd) break;
            if (![stream hasBytesAvailable] && !events->readable) {
                SInt32 code=CFRunLoopRunInMode((CFStringRef)mode,0.01,true);
                if(code==kCFRunLoopRunFinished)usleep(10000);
                continue;
            }
            events->readable=NO;
            unsigned char chunk[8192];
            NSInteger n = [stream read:chunk maxLength:sizeof(chunk)];
            if (n < 0) { WHFail(error, CGXWebHTTPBodyStreamFailure, @"request_stream_failed"); return nil; }
            if (n == 0) break;
            if ((NSUInteger)n > WHRequestLimit - result.length) {
                WHFail(error, CGXWebHTTPSizeLimit, @"request_too_large"); return nil;
            }
            [result appendBytes:chunk length:(NSUInteger)n];
        }
    } @finally {
        [stream removeFromRunLoop:[NSRunLoop currentRunLoop] forMode:mode];
        [stream close];[stream setDelegate:previousDelegate];
        [events release];[previousDelegate release];
    }
    return result;
}
static NSDictionary *WHPrepare(NSURLRequest *request, double deadline, BOOL (^cancelled)(void), NSError **error) {
    if (![request isKindOfClass:[NSURLRequest class]]) {
        WHFail(error, CGXWebHTTPInvalidRequest, @"invalid_request"); return nil;
    }
    NSString *method = request.HTTPMethod ?: @"GET";
    if (![@[@"GET", @"HEAD", @"POST", @"PUT", @"PATCH", @"DELETE", @"OPTIONS"] containsObject:method]) {
        WHFail(error, CGXWebHTTPInvalidRequest, @"method_not_supported"); return nil;
    }
    NSString *target = WHTarget(request.URL, error);
    if (!target) return nil;
    NSData *body = WHBody(request, deadline, cancelled, error);
    if (!body) return nil;
    NSDictionary *source = request.allHTTPHeaderFields ?: @{};
    NSMutableDictionary *headers = [NSMutableDictionary dictionary];
    NSUInteger fieldBudget=0;
    if(source.count>256){WHFail(error,CGXWebHTTPSizeLimit,@"request_headers_too_large");return nil;}
    for (id key in source) {
        id value = source[key];
        if (![key isKindOfClass:[NSString class]] || ![value isKindOfClass:[NSString class]]) {
            WHFail(error, CGXWebHTTPInvalidRequest, @"invalid_request_header"); return nil;
        }
        if([key length]>WHHeaderLimit || [value length]>WHHeaderLimit ||
            [key length]+[value length]+4>WHHeaderLimit-fieldBudget){
            WHFail(error,CGXWebHTTPSizeLimit,@"request_headers_too_large");return nil;
        }
        fieldBudget+=[key length]+[value length]+4;
        if (!WHToken(key) || !WHHeaderValue(value)) {
            WHFail(error, CGXWebHTTPInvalidRequest, @"invalid_request_header"); return nil;
        }
        NSString *lower = [key lowercaseString];
        if (headers[lower]) {
            WHFail(error, CGXWebHTTPInvalidRequest, @"duplicate_request_header"); return nil;
        }
        headers[lower] = value;
    }
    NSString *host = [request.URL.host lowercaseString];
    NSString *hostHeader = host;
#if defined(CGX_WEB_HTTP_TESTING)
    if (request.URL.port && request.URL.port.integerValue != 443)
        hostHeader = [host stringByAppendingFormat:@":%@", request.URL.port];
#endif
    if (headers[@"host"] && ![[headers[@"host"] lowercaseString] isEqualToString:hostHeader] &&
        ![[headers[@"host"] lowercaseString] isEqualToString:[host stringByAppendingString:@":443"]]) {
        WHFail(error, CGXWebHTTPInvalidRequest, @"host_header_mismatch"); return nil;
    }
    for (NSString *bad in @[@"transfer-encoding", @"te", @"trailer", @"upgrade", @"expect", @"proxy-authorization"]) {
        if (headers[bad]) { WHFail(error, CGXWebHTTPInvalidRequest, @"unsupported_request_header"); return nil; }
    }
    if (headers[@"content-length"]) {
        NSUInteger declared = 0;
        if (!WHDecimal(WHTrim(headers[@"content-length"]), WHRequestLimit, &declared) ||
            declared != body.length) {
            WHFail(error, CGXWebHTTPInvalidRequest, @"request_length_mismatch"); return nil;
        }
    }
    for (NSString *omit in @[@"host", @"connection", @"proxy-connection", @"keep-alive",
                             @"accept-encoding", @"content-length"]) [headers removeObjectForKey:omit];
    headers[@"host"] = hostHeader;
    headers[@"connection"] = @"close";
    headers[@"accept-encoding"] = @"gzip";
    if (!headers[@"user-agent"]) headers[@"user-agent"] = @"LegacyClient/0.1 (iOS 6)";
    if (body.length || [@[@"POST", @"PUT", @"PATCH"] containsObject:method])
        headers[@"content-length"] = [NSString stringWithFormat:@"%lu", (unsigned long)body.length];
    NSMutableString *head = [NSMutableString stringWithFormat:@"%@ %@ HTTP/1.1\r\n", method, target];
    for (NSString *lower in [[headers allKeys] sortedArrayUsingSelector:@selector(compare:)])
        [head appendFormat:@"%@: %@\r\n", WHHeaderName(lower), headers[lower]];
    [head appendString:@"\r\n"];
    NSData *encoded = [head dataUsingEncoding:NSISOLatin1StringEncoding allowLossyConversion:NO];
    if (!encoded || encoded.length > WHHeaderLimit) {
        WHFail(error, CGXWebHTTPSizeLimit, @"request_headers_too_large"); return nil;
    }
    NSMutableData *wire = [NSMutableData dataWithData:encoded]; [wire appendData:body];
    NSMutableURLRequest *prepared = [[request mutableCopy] autorelease];
    [prepared setHTTPBody:body];
    return @{@"wire":wire, @"request":[[prepared copy] autorelease], @"method":method};
}

/* A bounded incremental reader shared by sockets and offline framing fixtures. */
typedef NSInteger (^WHReadBlock)(unsigned char *, NSUInteger, NSError **);
@interface CGXWebHTTPReader : NSObject {
    NSMutableData *_buffer;
    NSUInteger _offset, _wireBytes;
    BOOL _eof;
    WHReadBlock _read;
}
- (id)initWithRead:(WHReadBlock)read;
- (NSData *)line:(NSUInteger)limit error:(NSError **)error;
- (BOOL)take:(NSUInteger)count into:(NSMutableData *)data error:(NSError **)error;
- (BOOL)untilEOF:(NSMutableData *)data error:(NSError **)error;
- (NSUInteger)remaining;
@end
@implementation CGXWebHTTPReader
- (id)initWithRead:(WHReadBlock)read {
    if ((self = [super init])) { _buffer = [NSMutableData new]; _read = [read copy]; }
    return self;
}
- (BOOL)fill:(NSError **)error {
    if (_eof) return YES;
    if (_offset) {
        [_buffer replaceBytesInRange:NSMakeRange(0, _offset) withBytes:NULL length:0]; _offset = 0;
    }
    unsigned char chunk[8192]; NSInteger n = _read(chunk, sizeof(chunk), error);
    if (n < 0) return NO;
    if ((NSUInteger)n > sizeof(chunk)) return WHFail(error, CGXWebHTTPInvalidResponse, @"reader_failed");
    if ((NSUInteger)n > WHResponseLimit+2*WHHeaderLimit-_wireBytes)
        return WHFail(error,CGXWebHTTPSizeLimit,@"response_wire_too_large");
    _wireBytes+=(NSUInteger)n;
    if (!n) _eof = YES;
    else [_buffer appendBytes:chunk length:(NSUInteger)n];
    return YES;
}
- (NSUInteger)remaining { return _buffer.length - _offset; }
- (NSData *)line:(NSUInteger)limit error:(NSError **)error {
    for (;;) {
        const unsigned char *p = _buffer.bytes;
        NSUInteger n = self.remaining;
        for (NSUInteger i = 0; i < n; i++) {
            if (p[_offset+i] != '\n') continue;
            if (!i || p[_offset+i-1] != '\r') {
                WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_line_ending"); return nil;
            }
            if (i-1 > limit) { WHFail(error, CGXWebHTTPSizeLimit, @"line_too_large"); return nil; }
            NSData *line = [_buffer subdataWithRange:NSMakeRange(_offset, i-1)];
            _offset += i+1; return line;
        }
        if (n > limit+1) { WHFail(error, CGXWebHTTPSizeLimit, @"line_too_large"); return nil; }
        if (_eof) { WHFail(error, CGXWebHTTPInvalidResponse, @"truncated_response"); return nil; }
        if (![self fill:error]) return nil;
    }
}
- (BOOL)take:(NSUInteger)count into:(NSMutableData *)data error:(NSError **)error {
    if (count > WHResponseLimit - data.length)
        return WHFail(error, CGXWebHTTPSizeLimit, @"response_too_large");
    while (count) {
        if (!self.remaining) {
            if (_eof) return WHFail(error, CGXWebHTTPInvalidResponse, @"truncated_body");
            if (![self fill:error]) return NO;
            continue;
        }
        NSUInteger n = MIN(count, self.remaining);
        [data appendBytes:(const unsigned char *)_buffer.bytes+_offset length:n];
        _offset += n; count -= n;
    }
    return YES;
}
- (BOOL)untilEOF:(NSMutableData *)data error:(NSError **)error {
    for (;;) {
        NSUInteger n = self.remaining;
        if (n && ![self take:n into:data error:error]) return NO;
        if (_eof) return YES;
        if (![self fill:error]) return NO;
    }
}
- (void)dealloc { [_buffer release]; [_read release]; [super dealloc]; }
@end

static BOOL WHField(NSData *line, NSString **name, NSString **value, NSError **error) {
    const unsigned char *p = line.bytes; NSUInteger n = line.length, colon = NSNotFound;
    if (!n || p[0] == ' ' || p[0] == '\t')
        return WHFail(error, CGXWebHTTPInvalidResponse, @"folded_header");
    for (NSUInteger i = 0; i < n; i++) {
        if (p[i] == ':') { colon = i; break; }
        if (!WHTokenByte(p[i])) return WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_header_name");
    }
    if (colon == NSNotFound || !colon)
        return WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_header_name");
    NSString *key = [[[NSString alloc] initWithBytes:p length:colon encoding:NSASCIIStringEncoding] autorelease];
    NSString *text = [[[NSString alloc] initWithBytes:p+colon+1 length:n-colon-1
        encoding:NSISOLatin1StringEncoding] autorelease];
    if (!text || !WHHeaderValue(text))
        return WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_header_value");
    *name = [key lowercaseString]; *value = WHTrim(text); return YES;
}
static NSDictionary *WHHead(CGXWebHTTPReader *reader, NSUInteger *headerBytes, NSError **error) {
    NSData *line = [reader line:WHLineLimit error:error];
    if (!line) return nil;
    *headerBytes += line.length+2;
    const unsigned char *p = line.bytes;
    if (line.length < 12 ||
        (memcmp(p,"HTTP/1.1 ",9) && memcmp(p,"HTTP/1.0 ",9)) ||
        p[9] < '1' || p[9] > '5' || p[10] < '0' || p[10] > '9' ||
        p[11] < '0' || p[11] > '9' || (line.length > 12 && p[12] != ' ')) {
        WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_status"); return nil;
    }
    for (NSUInteger i = 0; i < line.length; i++)
        if ((p[i] < 32 && p[i] != '\t') || p[i] == 127) {
            WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_status"); return nil;
        }
    NSInteger status = (p[9]-'0')*100+(p[10]-'0')*10+p[11]-'0';
    NSMutableDictionary *headers = [NSMutableDictionary dictionary];
    NSMutableArray *cookies = [NSMutableArray array];
    NSSet *singles = [NSSet setWithArray:@[@"content-length",@"transfer-encoding",
        @"content-encoding",@"location",@"host"]];
    NSUInteger count = 0;
    for (;;) {
        line = [reader line:WHLineLimit error:error];
        if (!line) return nil;
        *headerBytes += line.length+2;
        if (*headerBytes > WHHeaderLimit || ++count > 256) {
            WHFail(error, CGXWebHTTPSizeLimit, @"headers_too_large"); return nil;
        }
        if (!line.length) break;
        NSString *name = nil, *value = nil;
        if (!WHField(line, &name, &value, error)) return nil;
        if ([name isEqualToString:@"set-cookie"]) { [cookies addObject:value]; continue; }
        if (headers[name] && [singles containsObject:name]) {
            WHFail(error, CGXWebHTTPInvalidResponse, @"ambiguous_header"); return nil;
        }
        headers[name] = headers[name] ? [headers[name] stringByAppendingFormat:@", %@",value] : value;
    }
    if (headers[@"content-length"] && headers[@"transfer-encoding"]) {
        WHFail(error, CGXWebHTTPInvalidResponse, @"ambiguous_framing"); return nil;
    }
    return @{@"status":@(status), @"headers":headers, @"setCookies":cookies};
}
static BOOL WHChunkSize(NSData *line, NSUInteger *size, NSError **error) {
    const unsigned char *p = line.bytes; NSUInteger i = 0, n = line.length, value = 0;
    while (i < n && p[i] != ';') {
        unsigned char c = p[i++]; NSUInteger digit;
        if (c >= '0' && c <= '9') digit = c-'0';
        else if (c >= 'a' && c <= 'f') digit = c-'a'+10;
        else if (c >= 'A' && c <= 'F') digit = c-'A'+10;
        else return WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_chunk_size");
        if (value > WHResponseLimit/16 || value*16 > WHResponseLimit-digit)
            return WHFail(error, CGXWebHTTPSizeLimit, @"response_too_large");
        value = value*16+digit;
    }
    if (!i || p[0] == ';') return WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_chunk_size");
    while (i < n) {
        if (p[i++] != ';') return WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_chunk_extension");
        while (i<n && (p[i]==' ' || p[i]=='\t')) i++;
        NSUInteger start = i; while (i<n && WHTokenByte(p[i])) i++;
        if (i==start) return WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_chunk_extension");
        while (i<n && (p[i]==' ' || p[i]=='\t')) i++;
        if (i<n && p[i]=='=') {
            i++; while (i<n && (p[i]==' ' || p[i]=='\t')) i++;
            if (i<n && p[i]=='"') {
                i++; BOOL closed = NO;
                while (i<n) {
                    unsigned char c=p[i++];
                    if (c=='"') { closed=YES;break; }
                    if (c=='\\') {
                        if (i==n) return WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_chunk_extension");
                        c=p[i++];
                    }
                    if ((c<32 && c!='\t') || c==127)
                        return WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_chunk_extension");
                }
                if (!closed) return WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_chunk_extension");
            } else {
                start=i;while(i<n && WHTokenByte(p[i]))i++;
                if(i==start)return WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_chunk_extension");
            }
            while(i<n && (p[i]==' '||p[i]=='\t'))i++;
        }
        if(i<n && p[i]!=';')return WHFail(error, CGXWebHTTPInvalidResponse, @"invalid_chunk_extension");
    }
    *size=value;return YES;
}
static BOOL WHTrailers(CGXWebHTTPReader *reader, NSUInteger *budget, NSError **error) {
    NSSet *forbidden=[NSSet setWithArray:@[@"content-length",@"transfer-encoding",@"content-encoding",
        @"content-type",@"authorization",@"cookie",@"set-cookie",@"host",@"connection",
        @"location",@"trailer",@"proxy-authenticate",@"proxy-authorization"]];
    NSUInteger count=0;
    for (;;) {
        NSData *line=[reader line:WHLineLimit error:error];if(!line)return NO;
        *budget+=line.length+2;
        if(*budget>WHHeaderLimit || ++count>256)return WHFail(error,CGXWebHTTPSizeLimit,@"trailers_too_large");
        if(!line.length)return YES;
        NSString *name=nil,*value=nil;if(!WHField(line,&name,&value,error))return NO;
        if([forbidden containsObject:name])return WHFail(error,CGXWebHTTPInvalidResponse,@"unsafe_trailer");
    }
}
static NSData *WHGunzip(NSData *data, double deadline, BOOL (^cancelled)(void), NSError **error) {
    z_stream stream;memset(&stream,0,sizeof(stream));
    if(inflateInit2(&stream,15+16)!=Z_OK){WHFail(error,CGXWebHTTPUnsupportedEncoding,@"gzip_failed");return nil;}
    NSMutableData *result=[NSMutableData data];stream.next_in=(Bytef *)data.bytes;stream.avail_in=(uInt)data.length;
    BOOL ok=NO;
    for (;;) {
        if (!WHAlive(deadline,cancelled,error)) break;
        unsigned char buffer[8192];stream.next_out=buffer;stream.avail_out=sizeof(buffer);
        int code=inflate(&stream,Z_NO_FLUSH);NSUInteger n=sizeof(buffer)-stream.avail_out;
        if(n>WHResponseLimit-result.length){WHFail(error,CGXWebHTTPSizeLimit,@"decoded_response_too_large");break;}
        [result appendBytes:buffer length:n];
        if(code==Z_STREAM_END){if(stream.avail_in==0)ok=YES;else WHFail(error,CGXWebHTTPInvalidResponse,@"gzip_trailing_data");break;}
        if(code!=Z_OK || (!stream.avail_in && stream.avail_out==sizeof(buffer))){
            WHFail(error,CGXWebHTTPInvalidResponse,@"invalid_gzip");break;
        }
    }
    inflateEnd(&stream);return ok?result:nil;
}
static NSDictionary *WHParse(CGXWebHTTPReader *reader, NSString *method, double deadline, BOOL (^cancelled)(void), NSError **error) {
    NSUInteger headerBytes=0;NSDictionary *head=nil;
    for(NSUInteger interim=0;interim<=8;interim++){
        if (!WHAlive(deadline,cancelled,error)) return nil;
        head=WHHead(reader,&headerBytes,error);if(!head)return nil;
        NSInteger status=[head[@"status"] integerValue];
        if(status>=200)break;
        if(status==101){WHFail(error,CGXWebHTTPInvalidResponse,@"upgrade_not_supported");return nil;}
        if(interim==8){WHFail(error,CGXWebHTTPInvalidResponse,@"too_many_informational");return nil;}
        NSDictionary *headers=head[@"headers"];
        if(headers[@"content-length"] || headers[@"transfer-encoding"]){
            WHFail(error,CGXWebHTTPInvalidResponse,@"informational_body");return nil;
        }
    }
    NSMutableDictionary *headers=[NSMutableDictionary dictionaryWithDictionary:head[@"headers"]];
    NSInteger status=[head[@"status"] integerValue];BOOL noBody=[method isEqualToString:@"HEAD"] || status==204 || status==304;
    NSString *transfer=headers[@"transfer-encoding"],*length=headers[@"content-length"];
    NSUInteger count=0;
    if(length && !WHDecimal(length,noBody?NSUIntegerMax:WHResponseLimit,&count)){
        WHFail(error,CGXWebHTTPInvalidResponse,@"invalid_content_length");return nil;
    }
    if(transfer && ![[transfer lowercaseString] isEqualToString:@"chunked"]){
        WHFail(error,CGXWebHTTPUnsupportedEncoding,@"transfer_encoding_not_supported");return nil;
    }
    if(status==204 && (transfer || (length && count!=0))){
        WHFail(error,CGXWebHTTPInvalidResponse,@"invalid_no_content_framing");return nil;
    }
    NSMutableData *body=[NSMutableData data];
    if(!noBody){
        if(transfer){
            NSUInteger metadata=0;
            for(;;){
                if (!WHAlive(deadline,cancelled,error)) return nil;
                NSData *line=[reader line:4096 error:error];if(!line)return nil;
                metadata+=line.length+2;
                if(metadata>WHHeaderLimit){WHFail(error,CGXWebHTTPSizeLimit,@"chunk_metadata_too_large");return nil;}
                NSUInteger chunk=0;if(!WHChunkSize(line,&chunk,error))return nil;
                if(!chunk){if(!WHTrailers(reader,&headerBytes,error))return nil;break;}
                if(![reader take:chunk into:body error:error])return nil;
                NSMutableData *ending=[NSMutableData data];
                if(![reader take:2 into:ending error:error])return nil;
                metadata+=2;
                if(metadata>WHHeaderLimit){WHFail(error,CGXWebHTTPSizeLimit,@"chunk_metadata_too_large");return nil;}
                const unsigned char *p=ending.bytes;
                if(p[0]!='\r'||p[1]!='\n'){WHFail(error,CGXWebHTTPInvalidResponse,@"invalid_chunk_ending");return nil;}
            }
        }else if(length){if(![reader take:count into:body error:error])return nil;}
        else if(![reader untilEOF:body error:error])return nil;
    }
    if(reader.remaining){WHFail(error,CGXWebHTTPInvalidResponse,@"unexpected_response_data");return nil;}
    if(status==205 && body.length){WHFail(error,CGXWebHTTPInvalidResponse,@"reset_content_has_body");return nil;}
    NSData *decoded=body;
    NSString *encoding=headers[@"content-encoding"];
    if(!noBody && encoding && ![[encoding lowercaseString] isEqualToString:@"identity"]){
        if(![[encoding lowercaseString] isEqualToString:@"gzip"]){
            WHFail(error,CGXWebHTTPUnsupportedEncoding,@"content_encoding_not_supported");return nil;
        }
        decoded=WHGunzip(body,deadline,cancelled,error);if(!decoded)return nil;
        [headers removeObjectForKey:@"content-encoding"];
        for(NSString *digest in @[@"content-md5",@"digest",@"content-digest",@"repr-digest"])
            [headers removeObjectForKey:digest];
    }
    NSMutableSet *hop=[NSMutableSet setWithArray:@[@"connection",@"keep-alive",@"proxy-connection",
        @"transfer-encoding",@"te",@"trailer",@"upgrade",@"proxy-authenticate",@"proxy-authorization"]];
    if(headers[@"connection"]){
        for(NSString *raw in [headers[@"connection"] componentsSeparatedByString:@","]){
            NSString *token=[WHTrim(raw) lowercaseString];
            if(!WHToken(token) || [@[@"content-length",@"content-encoding",@"location",@"set-cookie"] containsObject:token]){
                WHFail(error,CGXWebHTTPInvalidResponse,@"invalid_connection_header");return nil;
            }
            [hop addObject:token];
        }
    }
    for(NSString *name in hop)[headers removeObjectForKey:name];
    if(!noBody)headers[@"content-length"]=[NSString stringWithFormat:@"%lu",(unsigned long)decoded.length];
    NSMutableDictionary *canonical=[NSMutableDictionary dictionary];
    for(NSString *name in headers)canonical[WHHeaderName(name)]=headers[name];
    return @{@"status":head[@"status"],@"headers":canonical,@"setCookies":head[@"setCookies"],@"data":decoded};
}

@interface WHResolution : NSObject {
@public BOOL finished; CFStreamError error;
}
@end
@implementation WHResolution
@end
static const void *WHRetainContext(const void *value) { return [(id)value retain]; }
static void WHReleaseContext(const void *value) { [(id)value release]; }
static void WHResolved(CFHostRef host, CFHostInfoType type, const CFStreamError *error, void *info) {
    (void)host; (void)type;
    WHResolution *result=(WHResolution *)info;
    if(error)result->error=*error;
    result->finished=YES;
}
static NSArray *WHAddresses(NSString *name,double deadline,BOOL (^cancelled)(void),NSError **error) {
    CFHostRef host=CFHostCreateWithName(kCFAllocatorDefault,(CFStringRef)name);
    if(!host){WHFail(error,CGXWebHTTPDNSFailure,@"dns_failed");return nil;}
    WHResolution *result=[WHResolution new];
    CFHostClientContext context={0,result,WHRetainContext,WHReleaseContext,NULL};
    BOOL scheduled=NO;NSArray *addresses=nil;
    @try {
        if(!CFHostSetClient(host,WHResolved,&context)){
            WHFail(error,CGXWebHTTPDNSFailure,@"dns_failed");
        }else{
            CFHostScheduleWithRunLoop(host,CFRunLoopGetCurrent(),kCFRunLoopDefaultMode);scheduled=YES;
            CFStreamError immediate={0,0};
            if(!CFHostStartInfoResolution(host,kCFHostAddresses,&immediate)){
                WHFail(error,CGXWebHTTPDNSFailure,@"dns_failed");
            }else{
                BOOL alive=YES;
                while(!result->finished && (alive=WHAlive(deadline,cancelled,error)))
                    CFRunLoopRunInMode(kCFRunLoopDefaultMode,0.05,true);
                if(alive && result->finished && !result->error.error){
                    Boolean resolved=false;
                    CFArrayRef raw=CFHostGetAddressing(host,&resolved);
                    if(resolved && raw && CFArrayGetCount(raw)>0 && CFArrayGetCount(raw)<=64)
                        addresses=[[(NSArray *)raw copy] autorelease];
                }
                if(!addresses && alive)WHFail(error,CGXWebHTTPDNSFailure,@"dns_failed");
            }
        }
    } @finally {
        CFHostCancelInfoResolution(host,kCFHostAddresses);
        if(scheduled)CFHostUnscheduleFromRunLoop(host,CFRunLoopGetCurrent(),kCFRunLoopDefaultMode);
        CFHostSetClient(host,NULL,NULL);
        CFRelease(host);[result release];
    }
    return addresses;
}
static int WHWait(int fd,BOOL writing,double until,BOOL (^cancelled)(void),NSError **error) {
    if(fd<0 || fd>=FD_SETSIZE){WHFail(error,CGXWebHTTPIOFailure,@"socket_failed");return -1;}
    for(;;){
        if(!WHAlive(until,cancelled,error))return -1;
        fd_set ready;FD_ZERO(&ready);FD_SET(fd,&ready);
        double remaining=until-WHNow();
        if(remaining<=0){WHFail(error,CGXWebHTTPTimeout,@"timeout");return -1;}
        double delay=MIN(0.1,remaining);
        struct timeval timeout={(time_t)delay,(suseconds_t)((delay-floor(delay))*1000000.0)};
        int result=select(fd+1,writing?NULL:&ready,writing?&ready:NULL,NULL,&timeout);
        if(result>0)return 1;
        if(result==0)continue;
        if(errno==EINTR)continue;
        WHFail(error,CGXWebHTTPIOFailure,@"socket_failed");return -1;
    }
}
static int WHConnect(NSArray *addresses,NSUInteger port,double deadline,BOOL (^cancelled)(void),NSError **error) {
    NSUInteger tries=0;
    for(id item in addresses){
        if(!WHAlive(deadline,cancelled,error))return -1;
        if(++tries>16)break;
        if(![item isKindOfClass:[NSData class]] || [item length]<sizeof(struct sockaddr) ||
            [item length]>sizeof(struct sockaddr_storage))continue;
        struct sockaddr_storage storage;memset(&storage,0,sizeof(storage));
        memcpy(&storage,[item bytes],[item length]);
        struct sockaddr *address=(struct sockaddr *)&storage;socklen_t length=0;
        if(address->sa_family==AF_INET && [item length]>=sizeof(struct sockaddr_in)){
            ((struct sockaddr_in *)&storage)->sin_port=htons((uint16_t)port);length=sizeof(struct sockaddr_in);
        }else if(address->sa_family==AF_INET6 && [item length]>=sizeof(struct sockaddr_in6)){
            ((struct sockaddr_in6 *)&storage)->sin6_port=htons((uint16_t)port);length=sizeof(struct sockaddr_in6);
        }else continue;
        int fd=socket(address->sa_family,SOCK_STREAM,IPPROTO_TCP);if(fd<0)continue;
        BOOL connected=NO;
        @try{
        int flags=fcntl(fd,F_GETFL,0),one=1;
        if(flags>=0 && fcntl(fd,F_SETFL,flags|O_NONBLOCK)==0 &&
            fcntl(fd,F_SETFD,FD_CLOEXEC)==0 &&
            setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&one,sizeof(one))==0){
            int code=connect(fd,address,length);
            if(code==0)connected=YES;
            else if(errno==EINPROGRESS || errno==EWOULDBLOCK || errno==EINTR){
                NSError *waitError=nil;double addressDeadline=MIN(deadline,WHNow()+1.5);
                if(WHWait(fd,YES,addressDeadline,cancelled,&waitError)>0){
                    int issue=0;socklen_t size=sizeof(issue);
                    connected=getsockopt(fd,SOL_SOCKET,SO_ERROR,&issue,&size)==0 && issue==0;
                }else if(waitError.code==CGXWebHTTPCancelled || WHNow()>=deadline){
                    if(error)*error=waitError;return -1;
                }
            }
        }
        if(connected)return fd;
        }@finally{if(!connected)close(fd);}
    }
    WHFail(error,CGXWebHTTPConnectFailure,@"connect_failed");return -1;
}
typedef struct {
    int fd;
    double deadline;
    BOOL (^cancelled)(void);
    CGXWebHTTPErrorCode issue;
    BOOL eofSeen;
} WHSocket;
static BOOL WHSocketAlive(WHSocket *socket) {
    @try{
        if(socket->cancelled && socket->cancelled()){socket->issue=CGXWebHTTPCancelled;return NO;}
    }@catch(NSException *exception){
        (void)exception;socket->issue=CGXWebHTTPInvalidRequest;return NO;
    }
    if(WHNow()>=socket->deadline){socket->issue=CGXWebHTTPTimeout;return NO;}
    return YES;
}
static int WHSend(void *context,const unsigned char *bytes,size_t length) {
    WHSocket *s=context;
    if(!WHSocketAlive(s))return MBEDTLS_ERR_NET_SEND_FAILED;
    ssize_t result=send(s->fd,bytes,length,0);
    if(result>=0)return (int)result;
    if(errno==EAGAIN || errno==EWOULDBLOCK || errno==EINTR)return MBEDTLS_ERR_SSL_WANT_WRITE;
    return MBEDTLS_ERR_NET_SEND_FAILED;
}
static int WHReceive(void *context,unsigned char *bytes,size_t length) {
    WHSocket *s=context;
    if(!WHSocketAlive(s))return MBEDTLS_ERR_NET_RECV_FAILED;
    ssize_t result=recv(s->fd,bytes,length,0);
    if(!result)s->eofSeen=YES;
    if(result>=0)return (int)result;
    if(errno==EAGAIN || errno==EWOULDBLOCK || errno==EINTR)return MBEDTLS_ERR_SSL_WANT_READ;
    return MBEDTLS_ERR_NET_RECV_FAILED;
}
static BOOL WHTLSWait(int code,WHSocket *socket,NSError **error) {
    if(socket->issue==CGXWebHTTPInvalidRequest)return WHFail(error,CGXWebHTTPInvalidRequest,@"request_failed");
    if(socket->issue==CGXWebHTTPCancelled)return WHFail(error,CGXWebHTTPCancelled,@"cancelled");
    if(socket->issue==CGXWebHTTPTimeout)return WHFail(error,CGXWebHTTPTimeout,@"timeout");
    if(code!=MBEDTLS_ERR_SSL_WANT_READ && code!=MBEDTLS_ERR_SSL_WANT_WRITE)return NO;
    return WHWait(socket->fd,code==MBEDTLS_ERR_SSL_WANT_WRITE,
                   socket->deadline,socket->cancelled,error)>0;
}
static NSData *WHRoots(NSString *path,NSError **error) {
    if(![path isKindOfClass:[NSString class]] || !path.length || path.length>PATH_MAX){
        WHFail(error,CGXWebHTTPInvalidRequest,@"invalid_roots");return nil;
    }
    int fd=open(path.fileSystemRepresentation,O_RDONLY|O_NOFOLLOW|O_NONBLOCK);
    if(fd<0){WHFail(error,CGXWebHTTPCertificateFailure,@"roots_unavailable");return nil;}
    NSMutableData *data=[NSMutableData data];BOOL valid=YES;
    @try{
        struct stat st;
        if(fstat(fd,&st) || !S_ISREG(st.st_mode) || st.st_size<=0 || st.st_size>1024*1024){
            WHFail(error,CGXWebHTTPCertificateFailure,@"invalid_roots");valid=NO;
        }else{
            for(;;){
                unsigned char bytes[8192];ssize_t n=read(fd,bytes,sizeof(bytes));
                if(n<0 && errno==EINTR)continue;
                if(n<0 || (n>0 && (NSUInteger)n>1024*1024-data.length)){
                    WHFail(error,CGXWebHTTPCertificateFailure,@"invalid_roots");valid=NO;break;
                }
                if(!n)break;
                [data appendBytes:bytes length:(NSUInteger)n];
            }
            if(valid && data.length!=(NSUInteger)st.st_size){
                WHFail(error,CGXWebHTTPCertificateFailure,@"roots_changed");valid=NO;
            }
        }
    }@finally{close(fd);}
    return valid?data:nil;
}
static NSDictionary *WHNetwork(NSURLRequest *request,NSDictionary *prepared,NSString *CAFile,
    double deadline,BOOL (^cancelled)(void),NSError **error) {
    NSData *roots=WHRoots(CAFile,error);if(!roots)return nil;
    NSArray *addresses=WHAddresses([request.URL.host lowercaseString],deadline,cancelled,error);
    if(!addresses)return nil;
    if(!WHAlive(deadline,cancelled,error))return nil;
    WHSocket socket;memset(&socket,0,sizeof(socket));socket.fd=-1;
    socket.deadline=deadline;socket.cancelled=cancelled;
    mbedtls_ssl_context ssl;mbedtls_ssl_config conf;mbedtls_x509_crt ca;
    mbedtls_entropy_context entropy;mbedtls_ctr_drbg_context rng;
    mbedtls_ssl_init(&ssl);mbedtls_ssl_config_init(&conf);mbedtls_x509_crt_init(&ca);
    mbedtls_entropy_init(&entropy);mbedtls_ctr_drbg_init(&rng);
    NSDictionary *result=nil;
    @try{
        do{
            if(!WHPSAReady){
                if(psa_crypto_init()!=PSA_SUCCESS){WHFail(error,CGXWebHTTPTLSFailure,@"crypto_unavailable");break;}
                WHPSAReady=YES;
            }
            const unsigned char personal[]="LegacyClient single HTTPS";
            if(mbedtls_ctr_drbg_seed(&rng,mbedtls_entropy_func,&entropy,personal,sizeof(personal)-1)!=0){
                WHFail(error,CGXWebHTTPTLSFailure,@"entropy_failed");break;
            }
            NSMutableData *terminated=[NSMutableData dataWithData:roots];
            unsigned char zero=0;[terminated appendBytes:&zero length:1];
            BOOL pem=NO;const char *marker="-----BEGIN CERTIFICATE-----";size_t markerLength=strlen(marker);
            if(roots.length>=markerLength)for(NSUInteger i=0;i<=roots.length-markerLength;i++)
                if(!memcmp((const unsigned char *)roots.bytes+i,marker,markerLength)){pem=YES;break;}
            if(mbedtls_x509_crt_parse(&ca,pem?terminated.bytes:roots.bytes,pem?terminated.length:roots.length)!=0){
                WHFail(error,CGXWebHTTPCertificateFailure,@"invalid_roots");break;
            }
            if(mbedtls_ssl_config_defaults(&conf,MBEDTLS_SSL_IS_CLIENT,MBEDTLS_SSL_TRANSPORT_STREAM,
                MBEDTLS_SSL_PRESET_DEFAULT)!=0){
                WHFail(error,CGXWebHTTPTLSFailure,@"tls_configuration_failed");break;
            }
            mbedtls_ssl_conf_authmode(&conf,MBEDTLS_SSL_VERIFY_REQUIRED);
            mbedtls_ssl_conf_ca_chain(&conf,&ca,NULL);
            mbedtls_ssl_conf_rng(&conf,mbedtls_ctr_drbg_random,&rng);
            mbedtls_ssl_conf_min_tls_version(&conf,MBEDTLS_SSL_VERSION_TLS1_2);
            mbedtls_ssl_conf_max_tls_version(&conf,MBEDTLS_SSL_VERSION_TLS1_3);
#if defined(MBEDTLS_SSL_SESSION_TICKETS)
            mbedtls_ssl_conf_session_tickets(&conf,MBEDTLS_SSL_SESSION_TICKETS_DISABLED);
#endif
#if defined(MBEDTLS_SSL_RENEGOTIATION)
            mbedtls_ssl_conf_renegotiation(&conf,MBEDTLS_SSL_RENEGOTIATION_DISABLED);
#endif
            const char *alpn[]={"http/1.1",NULL};
            if(mbedtls_ssl_conf_alpn_protocols(&conf,alpn)!=0 ||
                mbedtls_ssl_setup(&ssl,&conf)!=0 ||
                mbedtls_ssl_set_hostname(&ssl,request.URL.host.UTF8String)!=0){
                WHFail(error,CGXWebHTTPTLSFailure,@"tls_configuration_failed");break;
            }
            NSUInteger port=request.URL.port?[request.URL.port unsignedIntegerValue]:443;
            socket.fd=WHConnect(addresses,port,deadline,cancelled,error);
            if(socket.fd<0)break;
            mbedtls_ssl_set_bio(&ssl,&socket,WHSend,WHReceive,NULL);
            int code=0;
            for(;;){
                if(!WHAlive(deadline,cancelled,error)){code=-1;break;}
                code=mbedtls_ssl_handshake(&ssl);
                if(code==0)break;
                if(!WHTLSWait(code,&socket,error))break;
            }
            if(code!=0){
                if(error && !*error){
                    BOOL certificate=mbedtls_ssl_get_verify_result(&ssl)!=0 ||
                        code==MBEDTLS_ERR_X509_CERT_VERIFY_FAILED;
                    WHFail(error,certificate?CGXWebHTTPCertificateFailure:CGXWebHTTPTLSFailure,
                        certificate?@"certificate_rejected":@"tls_failed");
                }
                break;
            }
            if(mbedtls_ssl_get_verify_result(&ssl)!=0 || !mbedtls_ssl_get_peer_cert(&ssl)){
                WHFail(error,CGXWebHTTPCertificateFailure,@"certificate_rejected");break;
            }
            NSData *wire=prepared[@"wire"];NSUInteger written=0;
            while(written<wire.length){
                if(!WHAlive(deadline,cancelled,error)){code=-1;break;}
                code=mbedtls_ssl_write(&ssl,(const unsigned char *)wire.bytes+written,wire.length-written);
                if(code>0){written+=(NSUInteger)code;continue;}
                if(!WHTLSWait(code,&socket,error))break;
            }
            if(written!=wire.length){
                if(error && !*error)WHFail(error,CGXWebHTTPIOFailure,@"send_failed");
                break;
            }
            mbedtls_ssl_context *sslPtr=&ssl; WHSocket *socketPtr=&socket;
            WHReadBlock read=^NSInteger(unsigned char *bytes,NSUInteger capacity,NSError **readError){
                NSUInteger tickets=0;
                for(;;){
                    if(!WHAlive(deadline,cancelled,readError))return -1;
                    int n=mbedtls_ssl_read(sslPtr,bytes,capacity);
                    if(n>0)return n;
                    if(n==MBEDTLS_ERR_SSL_PEER_CLOSE_NOTIFY)return 0;
                    if(n==0){
                        if(socketPtr->eofSeen){WHFail(readError,CGXWebHTTPIOFailure,@"tls_truncated");return -1;}
                        return 0;
                    }
                    if(n==MBEDTLS_ERR_SSL_RECEIVED_NEW_SESSION_TICKET && ++tickets<=32)continue;
                    if(WHTLSWait(n,socketPtr,readError))continue;
                    if(readError && !*readError)WHFail(readError,CGXWebHTTPIOFailure,@"receive_failed");
                    return -1;
                }
            };
            CGXWebHTTPReader *reader=[[CGXWebHTTPReader alloc] initWithRead:read];
            NSDictionary *parsed=nil;
            @try{parsed=[WHParse(reader,prepared[@"method"],deadline,cancelled,error) retain];}
            @finally{[reader release];}
            [parsed autorelease];
            if(!parsed || !WHAlive(deadline,cancelled,error))break;
            NSMutableDictionary *response=[NSMutableDictionary dictionaryWithDictionary:parsed];
            response[@"url"]=request.URL;
            response[@"preparedRequest"]=prepared[@"request"];
            response[@"tlsVersion"]=[NSString stringWithUTF8String:mbedtls_ssl_get_version(&ssl)];
            response[@"cipher"]=[NSString stringWithUTF8String:mbedtls_ssl_get_ciphersuite(&ssl)];
            response[@"certificateVerified"]=@YES;
            result=response;
        }while(0);
    }@finally{
        if(socket.fd>=0)close(socket.fd);
        mbedtls_ssl_free(&ssl);mbedtls_ssl_config_free(&conf);mbedtls_x509_crt_free(&ca);
        mbedtls_ctr_drbg_free(&rng);mbedtls_entropy_free(&entropy);
    }
    return result;
}
NSDictionary *CGXWebHTTPPerform(NSURLRequest *request,NSString *CAFile,NSSet *allowedHosts,
    BOOL (^cancelled)(void),NSError **error) {
    NSAutoreleasePool *pool=[NSAutoreleasePool new];NSError *failure=nil;NSDictionary *result=nil;
    BOOL locked=NO;
    NSURLRequest *fixed=nil;NSString *roots=nil;NSSet *hosts=nil;BOOL (^stop)(void)=nil;
    @try{
        if(![request isKindOfClass:[NSURLRequest class]]){
            WHFail(&failure,CGXWebHTTPInvalidRequest,@"invalid_request");
        }else{
            // Snapshot mutable callers before any stream wait, DNS or I/O.
            fixed=[request copy];roots=[CAFile copy];hosts=[allowedHosts copy];stop=[cancelled copy];
            double seconds=fixed.timeoutInterval;
            if(!isfinite(seconds) || seconds<=0)seconds=30;
            double deadline=WHNow()+MIN(45.0,MAX(1.0,seconds));
            if(WHAlive(deadline,stop,&failure) && WHValidateURL(fixed.URL,hosts,&failure)){
                NSDictionary *prepared=WHPrepare(fixed,deadline,stop,&failure);
                if(prepared){
                    for(;;){
                        if(!WHAlive(deadline,stop,&failure))break;
                        int code=pthread_mutex_trylock(&WHLibraryLock);
                        if(!code){locked=YES;break;}
                        if(code!=EBUSY){WHFail(&failure,CGXWebHTTPIOFailure,@"transport_busy");break;}
                        usleep(10000);
                    }
                    if(locked)result=WHNetwork(fixed,prepared,roots,deadline,stop,&failure);
                }
            }
        }
    }@catch(NSException *exception){
        (void)exception;failure=WHError(CGXWebHTTPInvalidRequest,@"request_failed");result=nil;
    }@finally{
        if(locked)pthread_mutex_unlock(&WHLibraryLock);
        [fixed release];[roots release];[hosts release];[stop release];
    }
    [result retain];[failure retain];[pool drain];
    if(error)*error=[failure autorelease];else[failure release];
    return [result autorelease];
}
#if defined(CGX_WEB_HTTP_TESTING)
NSDictionary *CGXWebHTTPParseForTesting(NSArray *fragments,NSString *method,NSError **error) {
    __block NSUInteger index=0,offset=0;
    CGXWebHTTPReader *reader=[[[CGXWebHTTPReader alloc] initWithRead:
        ^NSInteger(unsigned char *bytes,NSUInteger capacity,NSError **readError){
            (void)readError;
            while(index<fragments.count){
                NSData *part=fragments[index];
                if(offset==part.length){index++;offset=0;continue;}
                NSUInteger n=MIN(capacity,part.length-offset);
                memcpy(bytes,(const unsigned char *)part.bytes+offset,n);offset+=n;return (NSInteger)n;
            }
            return 0;
        }]autorelease];
    return WHParse(reader,method,WHNow()+30,nil,error);
}
NSData *CGXWebHTTPRequestForTesting(NSURLRequest *request,NSError **error) {
    NSDictionary *prepared=WHPrepare(request,WHNow()+5,nil,error);
    return prepared[@"wire"];
}
#endif
