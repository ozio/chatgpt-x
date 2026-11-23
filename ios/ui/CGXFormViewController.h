// CGXFormViewController — grouped iOS 6 settings form (kit.css .group/.cell, prototype
// s-account.js «Персонализация», «Память», «Конфиденциальность»…). Sections with an
// engraved header and a centred engraved footer; an optional note above the first
// section. Rows:
//   Value     title (+ second line), right value, optional 29 pt tile, lamp, disclosure, spinner
//   Switch    title (+ second line) with a jade UISwitch; disabled switches stay readable
//   Button    centred link-coloured or destructive red title
//   Text      single-line field with placeholder (and length limit)
//   LongText  multi-line field (line breaks kept, iOS 6 attributed setter), 4 lines high
//   Note      read-only multi-line text (state that cannot be changed here)
//   Check     title (+ second line) with the jade check
// States: busy (stock spinner in the navigation item, taps ignored, rows not enabled).
// The form never changes values by itself except what the user typed/toggled; it reports
// every change to the delegate and the caller sets new `sections` when the change is real
// (a refused switch is put back by the caller). Light/dark, five text sizes, VoiceOver
// (headers, button / selected / not enabled traits, values), accessibilityIdentifier per row.
#import <UIKit/UIKit.h>
#import "CGXGlyph.h"
#import "CGXLampView.h"
typedef enum { CGXFormRowValue = 0, CGXFormRowSwitch, CGXFormRowButton, CGXFormRowText, CGXFormRowLongText, CGXFormRowNote, CGXFormRowCheck } CGXFormRowKind;
@interface CGXFormRow : NSObject
+ (CGXFormRow *)rowWithKind:(CGXFormRowKind)kind title:(NSString *)title;
@property (nonatomic, assign) CGXFormRowKind kind;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;    // second line (Value, Switch, Check); the text of a Note
@property (nonatomic, copy) NSString *value;       // right value (Value)
@property (nonatomic, copy) NSString *glyph;       // 29 pt tile (Value, Switch)
@property (nonatomic, assign) CGXTileColor tile;
@property (nonatomic, assign) BOOL showsLamp;      // status lamp before the value (Value)
@property (nonatomic, assign) CGXLampState lamp;
@property (nonatomic, assign) BOOL on;             // Switch
@property (nonatomic, assign) BOOL checked;        // Check
@property (nonatomic, assign) BOOL enabled;        // default YES
@property (nonatomic, assign) BOOL destructive;    // Button: red
@property (nonatomic, assign) BOOL disclosure;     // Value: chevron
@property (nonatomic, assign) BOOL busy;           // Value/Button: spinner instead of the value
@property (nonatomic, copy) NSString *text;        // Text / LongText content (updated as the user types)
@property (nonatomic, copy) NSString *placeholder; // Text / LongText
@property (nonatomic, assign) NSUInteger maxLength; // Text / LongText, 0: none (UTF-16 units)
@property (nonatomic, copy) NSString *identifier;  // accessibilityIdentifier
@property (nonatomic, retain) id userInfo;
// Settings › Wi-Fi style (Value rows): a jade check in the left gutter when `checked`
// (the gutter stays empty otherwise, so rows line up; replaces the tile), and the stock
// detail-disclosure button on the right reported by form:didTapDetailOfRow:. A row with
// `leadingCheck` is selectable without a chevron.
@property (nonatomic, assign) BOOL leadingCheck;
@property (nonatomic, assign) BOOL detailButton;
@end
@interface CGXFormSection : NSObject
+ (CGXFormSection *)sectionWithTitle:(NSString *)title rows:(NSArray *)rows;
@property (nonatomic, copy) NSString *title, *footer;
@property (nonatomic, copy) NSArray *rows; // CGXFormRow
@property (nonatomic, assign) BOOL busy;   // grey spinner after the header title («Поиск…» in Wi-Fi)
@end
@class CGXFormViewController;
@protocol CGXFormDelegate <NSObject>
@optional
- (void)form:(CGXFormViewController *)form didSelectRow:(CGXFormRow *)row;      // Value (enabled), Button, Check
- (void)form:(CGXFormViewController *)form didToggleRow:(CGXFormRow *)row;      // Switch: row.on is the new value
- (void)form:(CGXFormViewController *)form didChangeTextOfRow:(CGXFormRow *)row; // Text / LongText: row.text
- (void)form:(CGXFormViewController *)form didTapDetailOfRow:(CGXFormRow *)row;  // Value with detailButton
@end
@interface CGXFormViewController : UITableViewController <UITextFieldDelegate, UITextViewDelegate>
@property (nonatomic, copy) NSArray *sections;      // CGXFormSection; setting reloads (an edited field keeps its text)
@property (nonatomic, copy) NSString *headerText;   // engraved note above the first section
@property (nonatomic, retain) UIView *headerView;   // own view above the sections (device card, profile); sized by -heightForWidth: or its frame; wins over headerText
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, copy) NSString *busyAccessibilityLabel;
@property (nonatomic, assign) id<CGXFormDelegate> delegate;
- (void)endEditing;                                 // resigns the active field (its text is already reported)
@end
