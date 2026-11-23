#import "CGXAssetRevalidator.h"
#import "../common/CGXOperationAccess.h"
#import "../../api/CGXAPISchema.h"

@interface CGXAssetRevalidator () { CGXAPICore *_core; id<CGXAPITask> _task; NSUInteger _life; BOOL _busy; }
@end
@implementation CGXAssetRevalidator
@synthesize busy = _busy;
- (id)initWithCore:(CGXAPICore *)core { if ((self = [super init])) _core = [core retain]; return self; }
- (BOOL)revalidate:(NSString *)assetId completion:(void (^)(NSDictionary *, NSError *))block {
    if (_busy || ![assetId isKindOfClass:NSString.class] || !assetId.length || !block) return NO;
    // assets.status in the CURRENT Core context: Media answers only for this owner's stored asset,
    // and G (re)binds the validated result. A late reply of an older life/context is dropped.
    NSUInteger life = ++_life, gen = CGXOperationContextGeneration(_core); void (^done)(NSDictionary *, NSError *) = [[block copy] autorelease];
    _busy = YES; __block BOOL finished = NO;
    id<CGXAPITask> t = [_core perform:@"assets.status" parameters:@{@"assetId": assetId} event:nil completion:^(NSDictionary *r, NSError *e) {
        finished = YES; if (life != _life) return;
        _busy = NO; [_task release]; _task = nil;
        if (gen != CGXOperationContextGeneration(_core)) e = CGXAPIError(@"stale_context", @"none"); // another owner/context now: fail closed, never use the result
        if (!e && (![r[@"assetId"] isEqual:assetId] || ![r[@"available"] isEqual:@YES])) e = CGXAPIError(@"unavailable", @"none");
        done(e ? nil : r, e);
    }];
    if (!finished && life == _life) _task = [t retain];
    return YES;
}
- (void)invalidate { _life++; _busy = NO; [_task cancel]; [_task release]; _task = nil; }
- (void)dealloc { [self invalidate]; [_core release]; [super dealloc]; }
@end
