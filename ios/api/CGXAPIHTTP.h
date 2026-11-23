#import <Foundation/Foundation.h>

extern NSString *const CGXAPIHTTPErrorDomain;
typedef NS_ENUM(NSInteger,CGXAPIHTTPError) {
    CGXAPIHTTPInvalidRequest=1, CGXAPIHTTPCancelled, CGXAPIHTTPConnectTimeout,
    CGXAPIHTTPIdleTimeout, CGXAPIHTTPOverallTimeout, CGXAPIHTTPDNSFailure,
    CGXAPIHTTPTLSFailure, CGXAPIHTTPCertificateFailure, CGXAPIHTTPInvalidResponse,
    CGXAPIHTTPSizeLimit, CGXAPIHTTPIOFailure, CGXAPIHTTPConsumerStopped
};
typedef BOOL (^CGXAPIHTTPHeaders)(NSInteger status,NSDictionary *headers);
typedef BOOL (^CGXAPIHTTPBytes)(NSData *bytes);

// Synchronous worker-thread primitive. Per-connection TLS/DRBG contexts with a
// verified thread-safe pinned app-bundled MbedTLS build; no whole-stream lock.
// exact HTTPS host allowlist/443, CA required, no implicit cookies, redirects,
// credential acquisition, caching or retries. Callbacks occur on the worker.
// options: connectTimeout/idleTimeout/overallTimeout (seconds), maxRequestBytes,
// maxEncodedBytes/maxDecodedBytes, collectBody BOOL (default YES). All bounded.
// acceptEncoding: "gzip" (default) or "identity"; this owns the wire header.
// timings are monotonic milliseconds from primitive entry; absent phases did not finish.
// responseContentEncoding preserves the validated wire encoding before decompression.
// traceReadTiming BOOL (default NO) adds a bounded payload-free streamTiming trace:
// [kind(0=TLS read,1=body consumer),startMs,endMs,byteCount,socketWaitMs,readPollTimeouts].
// Times use timingOriginMonotonic; a TLS read span includes readiness waits and
// TLS processing. socketWaitMs is time spent inside select, not server CPU time.
// At most128 rows; truncated traces cannot prove coverage of a later interval.
// headers block precedes bytes; NO stops consumption, never retries. A cancelled
// connection is NOT a server Stop. Simultaneous control request is independent.
// Return ONLY status/headers/setCookies/data(if collectBody), certificateVerified,
// TLS metadata and dispatch/byte counters; NEVER request/header/body echo.
// Errors contain fixed generic codes only, no URL/query/headers/payloads.
NSDictionary *CGXAPIHTTPPerform(NSURLRequest *request, NSString *CAFile,
    NSSet *allowedHosts, NSDictionary *options, BOOL (^cancelled)(void),
    CGXAPIHTTPHeaders onHeaders, CGXAPIHTTPBytes onBytes, NSError **error);

// Response header names come back in canonical form ("Content-Type"), not
// lowercase. Look headers up through this helper, which ignores case.
static inline NSString *CGXAPIHTTPHeaderValue(NSDictionary *headers,NSString *name){
    if(![headers isKindOfClass:[NSDictionary class]])return nil;
    for(id key in headers)if([key isKindOfClass:[NSString class]]&&[key caseInsensitiveCompare:name]==NSOrderedSame){id v=headers[key];return [v isKindOfClass:[NSString class]]?v:nil;}
    return nil;
}

// Private protocol-adapter primitive for an explicit WebSocket upgrade. The
// pump owns RFC6455 validation and framing. Same verified TLS/host/CA path as
// HTTPS. Read returns -2 when no bytes are ready, 0 on TLS close, -1 on error.
// All callbacks run on the one worker; no concurrent TLS context access.
typedef NSInteger (^CGXAPIHTTPDuplexRead)(unsigned char *bytes,NSUInteger capacity,NSError **error);
typedef BOOL (^CGXAPIHTTPDuplexWrite)(NSData *bytes,NSError **error);
typedef BOOL (^CGXAPIHTTPDuplexPump)(CGXAPIHTTPDuplexRead read,CGXAPIHTTPDuplexWrite write,NSError **error);
NSDictionary *CGXAPIHTTPDuplex(NSURLRequest *request,NSString *CAFile,NSSet *allowedHosts,
    BOOL (^cancelled)(void),CGXAPIHTTPDuplexPump pump,NSError **error);
// Same, for a long-lived stream: the whole connection may last `overall` seconds and carry
// `streamBytes` each way (CGXAPIHTTPDuplex: 90 s, 8 MB). The idle timeout still applies.
NSDictionary *CGXAPIHTTPDuplexLimits(NSURLRequest *request,NSString *CAFile,NSSet *allowedHosts,
    BOOL (^cancelled)(void),CGXAPIHTTPDuplexPump pump,NSTimeInterval overall,NSUInteger streamBytes,NSError **error);
