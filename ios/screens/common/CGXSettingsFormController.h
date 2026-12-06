#import <UIKit/UIKit.h>

@class CGXAPICore;

#import "CGXFormViewController.h"
#import "CGXScopedOperation.h"
#import "CGXJournaledMutation.h"

@interface CGXSettingsFormController : CGXFormViewController <CGXFormDelegate, CGXChatModelDelegate> {
@protected CGXAPICore *_core; CGXScopedOperation *_read; CGXJournaledMutation *_write; BOOL _loaded;
}
- (id)initWithCore:(CGXAPICore *)core title:(NSString *)title;
- (void)load;
- (void)render;
- (void)written; // a write finished (done/failed/uncertain): default reloads after done
- (CGXFormRow *)row:(CGXFormRowKind)kind title:(NSString *)title value:(NSString *)value identifier:(NSString *)identifier;
- (CGXFormRow *)note:(NSString *)text;
- (CGXFormRow *)button:(NSString *)title identifier:(NSString *)identifier info:(id)info;
- (CGXFormRow *)handoff:(NSString *)title op:(NSString *)operation identifier:(NSString *)identifier;
- (CGXFormSection *)issueSection;
- (CGXFormSection *)writeSection;
- (void)selected:(CGXFormRow *)row;
@end

NSString *CGXWriteAvailableOnWebNote(void);
BOOL CGXCanRetryRead(NSError *error);
NSString *CGXPolicyReadOnlyNote(void);
NSString *CGXOnOffLabel(id value);
