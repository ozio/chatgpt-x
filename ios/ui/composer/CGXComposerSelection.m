#import "CGXComposerSelection.h"
NSString *CGXSelectedComposerDraft(NSString *current, NSString *original, NSUInteger cg, NSUInteger og, NSString *selection, BOOL autocomplete) {
    if (![current isKindOfClass:NSString.class] || ![original isKindOfClass:NSString.class] ||
        ![selection isKindOfClass:NSString.class] || !selection.length || cg != og || ![current isEqual:original]) return nil;
    NSString *text = autocomplete || !current.length ? selection : [current stringByAppendingFormat:@"\n\n%@", selection];
    return text.length <= 65536 ? text : nil;
}
