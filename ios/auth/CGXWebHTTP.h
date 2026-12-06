#import <Foundation/Foundation.h>

extern NSString * const CGXWebHTTPErrorDomain;

typedef NS_ENUM(NSInteger, CGXWebHTTPErrorCode) {
    CGXWebHTTPInvalidRequest = 1,
    CGXWebHTTPCancelled = 2,
    CGXWebHTTPTimeout = 3,
    CGXWebHTTPDNSFailure = 4,
    CGXWebHTTPConnectFailure = 5,
    CGXWebHTTPTLSFailure = 6,
    CGXWebHTTPCertificateFailure = 7,
    CGXWebHTTPInvalidResponse = 8,
    CGXWebHTTPSizeLimit = 9,
    CGXWebHTTPBodyStreamFailure = 10,
    CGXWebHTTPIOFailure = 11,
    CGXWebHTTPUnsupportedEncoding = 12
};

/*
 * Synchronous, single-attempt direct HTTPS. Call on a worker thread.
 * cancelled must be a quick flag-only check, never a network/reentrant call.
 *
 * Mutable request/CA/allowlist/cancel inputs are snapshotted at entry.
 * Only an exact allowed host, HTTPS and absent/443 port are accepted. The
 * supplied app-scoped CA file is required. No redirect is followed, credential
 * is created, cookie is stored, response is cached or POST is retried here.
 * The caller owns normal cookie/origin/redirect policy.
 *
 * The pinned library has no threading support. Calls are serialized internally,
 * including cancellation/deadline checks while waiting. timeoutInterval is
 * clamped to 1..45 seconds and covers body preparation, waiting, DNS and I/O.
 *
 * Returns status, headers, setCookies (separate original Set-Cookie values),
 * data, url, tlsVersion, cipher, certificateVerified and preparedRequest.
 * headers omit hop-by-hop/Set-Cookie fields; dechunk/gzip are already decoded.
 * preparedRequest retains a bounded NSData body for an explicit 307/308 redirect
 * instead of rereading an exhausted HTTPBodyStream. It is sensitive RAM data:
 * do not log/serialize this dictionary, its headers, cookies, data or request.
 * Bodies are bounded to 1 MiB request / 8 MiB encoded and decoded response;
 * headers and chunk metadata each have a 64 KiB cumulative bound.
 * Errors contain only stable generic codes, never a URL/query/header/body.
 */
NSDictionary *CGXWebHTTPPerform(NSURLRequest *request,
                             NSString *CAFile,
                             NSSet *allowedHosts,
                             BOOL (^cancelled)(void),
                             NSError **error);

#if defined(CGX_WEB_HTTP_TESTING)
/* Offline fixture interfaces. Not exported by a normal app build. */
NSDictionary *CGXWebHTTPParseForTesting(NSArray *fragments, NSString *method, NSError **error);
NSData *CGXWebHTTPRequestForTesting(NSURLRequest *request, NSError **error);
#endif
