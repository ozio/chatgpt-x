#import <UIKit/UIKit.h>
// Pictures in answers (Markdown images, search pictures, visual-answer pictures): the
// viewer and their actions. A tap opens the viewer on what the answer shows and loads
// the full-size picture with the visual-answer loader (the same allowed URLs). Save to
// Photos, Copy and Share act only on that full-size picture, never on the thumbnail
// alone: the viewer offers them once it has loaded; a long press loads it first.
// "Open Source Page" goes to the page a search picture comes from, through openPage.
// Feedback goes to the viewer while it is up, else over the presenter's window.
@interface CGXChatPictureActions : NSObject
- (id)initWithPresenter:(UIViewController *)presenter openPage:(void (^)(NSURL *page))openPage;
- (void)openImage:(UIImage *)image fullURL:(NSURL *)full title:(NSString *)title returnFocus:(UIView *)view;
// items: CGXMarkdownView's group items ({image, full, title, attribution, page, view}).
- (void)openPictures:(NSArray *)items index:(NSUInteger)index;
// A long press: an action sheet (Open, Save to Photos, Copy, Share…, Open Source Page)
// from the picture's view. picture: CGXMarkdownView -pictureForView:.
- (void)showActionsForPicture:(NSDictionary *)picture;
- (void)detach; // the presenter goes away: no more feedback or presenting
@end
