// CGXCodeEntryView — entering a pairing code shown on a computer («ABCD-EFGH»), in
// the look of the iOS 6 passcode and Bluetooth PIN screens: white rounded boxes in
// two groups with a dash, one bold character each, the current box ringed in jade,
// a red ring when `failed`. It is its own text input (UIKeyInput): tap to bring up
// the keyboard; only A–Z and 0–9 are kept, upper-cased. Reports
// UIControlEventValueChanged on every change. Light/dark, VoiceOver (code spelled).
#import <UIKit/UIKit.h>

@interface CGXCodeEntryView : UIControl <UIKeyInput>
@property (nonatomic, assign) NSUInteger length;     // default 8
@property (nonatomic, assign) NSUInteger groupSize;  // default 4 (dash between groups)
@property (nonatomic, copy) NSString *code;          // upper-case, at most `length`
@property (nonatomic, assign) BOOL failed;
@property (nonatomic, readonly, getter=isComplete) BOOL complete;
@property (nonatomic) UITextAutocapitalizationType autocapitalizationType;
@property (nonatomic) UITextAutocorrectionType autocorrectionType;
@property (nonatomic) UIKeyboardType keyboardType;
@property (nonatomic) UIReturnKeyType returnKeyType;
- (CGFloat)heightForWidth:(CGFloat)width; // 52
@end
