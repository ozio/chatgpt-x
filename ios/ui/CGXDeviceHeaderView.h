// CGXDeviceHeaderView — the top of a device's details (the iOS 6 Contacts / Wi-Fi
// network card): a 57 pt glossy tile, the device name in bold engraved type and a
// status line with a lamp («В сети · через ChatGPT»), centred on linen. Used as a
// table header above grouped rows. Light/dark, VoiceOver (name + status).
#import <UIKit/UIKit.h>
#import "CGXGlyph.h"
#import "CGXLampView.h"

@interface CGXDeviceHeaderView : UIView
@property (nonatomic, copy) NSString *glyph;   // tile glyph, e.g. «devices», «cloud»
@property (nonatomic, assign) CGXTileColor tile;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *status;
@property (nonatomic, assign) CGXLampState lamp; // Off hides the lamp
- (CGFloat)heightForWidth:(CGFloat)width;
@end
