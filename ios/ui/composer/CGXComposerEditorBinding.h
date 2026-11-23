#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"

// composer.editor.* around one full-screen editing session, bound to the draft, chat, Core
// generation (owner/credential context) and life it was opened for. -finish… applies (YES) only while all three still match; otherwise the old
// editor text is neither applied nor stored. -invalidate ends the binding.
@interface CGXComposerEditorBinding : NSObject
- (id)initWithCore:(CGXAPICore *)core draftId:(NSString *)draftId conversationId:(NSString *)conversationId text:(NSString *)text selection:(NSRange)selection;
@property (nonatomic, readonly) NSString *draftId, *conversationId;
@property (nonatomic, readonly) BOOL invalidated;
- (void)openRestoring:(void (^)(NSRange selection))restored; // get (same text: saved selection) then set expanded:YES
- (BOOL)finishText:(NSString *)text selection:(NSRange)selection currentDraft:(NSString *)draftId currentConversation:(NSString *)conversationId;
- (void)invalidate;
@end
