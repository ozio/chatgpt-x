#import "CGXComposerEditorBinding.h"
#import "../common/CGXOperationAccess.h"
#import "../../api/CGXAPISchema.h"

@interface CGXComposerEditorBinding () { CGXAPICore *_core; NSString *_draftId, *_conversationId, *_text; NSRange _selection; BOOL _invalidated; NSUInteger _generation; }
@end
@implementation CGXComposerEditorBinding
@synthesize draftId = _draftId, conversationId = _conversationId, invalidated = _invalidated;
- (id)initWithCore:(CGXAPICore *)core draftId:(NSString *)d conversationId:(NSString *)c text:(NSString *)t selection:(NSRange)s {
    if ((self = [super init])) { _core = [core retain]; _draftId = [d copy]; _conversationId = [c copy]; _text = [(t ?: @"") copy]; _selection = s; _generation = CGXOperationContextGeneration(core); } // the exact Core context it was opened in
    return self;
}
- (NSDictionary *)state:(NSString *)text selection:(NSRange)r expanded:(BOOL)e {
    if (r.location == NSNotFound || NSMaxRange(r) > text.length) r = NSMakeRange(text.length, 0);
    return @{@"draftId": _draftId, @"text": text, @"selectionStart": @(r.location), @"selectionLength": @(r.length), @"expanded": @(e)};
}
- (void)openRestoring:(void (^)(NSRange))restored {
    void (^done)(NSRange) = [[restored copy] autorelease];
    [_core perform:@"composer.editor.get" parameters:@{@"draftId": _draftId} event:nil completion:^(NSDictionary *saved, NSError *e) {
        if (_invalidated || _generation != CGXOperationContextGeneration(_core)) return; // owner/credential change while the editor opened
        // A previous expanded session of the same draft with the same text keeps its selection.
        if (!e && [saved[@"text"] isEqual:_text]) _selection = NSMakeRange([saved[@"selectionStart"] unsignedIntegerValue], [saved[@"selectionLength"] unsignedIntegerValue]);
        if (done) done(_selection);
        [_core perform:@"composer.editor.set" parameters:[self state:_text selection:_selection expanded:YES] event:nil completion:^(NSDictionary *x, NSError *f) { (void)x; (void)f; }];
    }];
}
- (BOOL)finishText:(NSString *)text selection:(NSRange)r currentDraft:(NSString *)draft currentConversation:(NSString *)cid {
    BOOL same = !_invalidated && _generation == CGXOperationContextGeneration(_core) && [draft isEqual:_draftId] && ((!cid && !_conversationId) || [cid isEqual:_conversationId]);
    if (!same) { _invalidated = YES; return NO; }
    _invalidated = YES; // one completion
    [_core perform:@"composer.editor.set" parameters:[self state:(text ?: _text) selection:r expanded:NO] event:nil completion:^(NSDictionary *x, NSError *f) { (void)x; (void)f; }];
    return YES;
}
- (void)invalidate { _invalidated = YES; }
- (void)dealloc { [_core release]; [_draftId release]; [_conversationId release]; [_text release]; [super dealloc]; }
@end
