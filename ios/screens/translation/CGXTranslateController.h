#import <UIKit/UIKit.h>
#import "CGXTranslation.h"
#import "CGXTranslateViewController.h"

// "Translation" on the kit screen with translation.translate. Source: "Detect"
// (null sourceLanguage) or a language from the service catalog; the result is not kept in a chat.
@interface CGXTranslateController : CGXTranslateViewController
- (id)initWithCore:(CGXAPICore *)core text:(NSString *)text;
@property (nonatomic, readonly) CGXTranslation *translation;
@end
