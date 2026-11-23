#import "CGXChatCodexModel.h"
#import "../../ui/CGXComposerView.h"
@class CGXChatCodexImages,CGXActivitySheet;
@protocol CGXChatCodexImagesDelegate<NSObject>
- (void)codexImagesChanged:(CGXChatCodexImages*)images;
@end
// Ephemeral preparation; owner is the presenting controller, delegate is assign.
// Tokens/bytes never cross account/connection epochs or enter diagnostics.
@interface CGXChatCodexImages:NSObject<UIImagePickerControllerDelegate,UINavigationControllerDelegate>{
 CGXChatCodexModel *_model;UIViewController *_owner;id<CGXChatCodexImagesDelegate>_delegate;
 NSMutableArray *_tokens,*_attachments;NSString *_note;NSUInteger _epoch;BOOL _invalid;NSArray *_sources;CGXActivitySheet *_sheet;UIImagePickerController *_picker;
}
- (id)initWithBackend:(id<CGXChatCodexBackend>)backend owner:(UIViewController*)owner;
@property(nonatomic,assign)id<CGXChatCodexImagesDelegate>delegate;
@property(nonatomic,readonly)NSArray*tokens,*attachments;
@property(nonatomic,readonly)NSString*note;
@property(nonatomic,readonly)BOOL busy;
- (void)choose;
- (void)remove:(NSUInteger)index;
- (void)consume;
- (void)invalidate;
#ifdef CGX_CHAT_ACCEPTANCE
- (void)stageImage:(UIImage*)image;
#endif
@end
