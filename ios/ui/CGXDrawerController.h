// CGXDrawerController — the reveal drawer's content (app.css .dr): dark green
// linen, dark search bar, uppercase section headers, rows (navigation, chats,
// sub-items with a colour dot, "Показать ещё"), and the account footer.
#import <UIKit/UIKit.h>

typedef enum {
    CGXDrawerRowNav = 0, // bold 16, glyph at left: Новый чат, Библиотека…
    CGXDrawerRowChat,    // regular 15, optional small glyph (pinned)
    CGXDrawerRowSub,     // regular 15, inset, optional colour dot (projects)
    CGXDrawerRowMore     // 14 bold dim, optional spinner: "Показать ещё"
} CGXDrawerRowStyle;

@interface CGXDrawerItem : NSObject
+ (id)itemWithTitle:(NSString *)title glyph:(NSString *)glyph style:(CGXDrawerRowStyle)style;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *glyph;
@property (nonatomic, copy) NSString *count;     // right-aligned dim number
@property (nonatomic, retain) UIColor *dotColor; // CGXDrawerRowSub
@property (nonatomic, assign) CGXDrawerRowStyle style;
@property (nonatomic, assign) BOOL current;      // the open screen/chat (inset dark)
@property (nonatomic, assign) BOOL busy;         // CGXDrawerRowMore spinner
@property (nonatomic, retain) id userInfo;
@property (nonatomic, assign) BOOL actionsAvailable; // long press (VoiceOver: double-tap and hold) asks the delegate for row actions
@property (nonatomic, copy) NSString *accessibilityIdentifier; // the row cell's identifier (chat.* automation); nil: none
@end

@interface CGXDrawerSection : NSObject
+ (id)sectionWithTitle:(NSString *)title items:(NSArray *)items;
@property (nonatomic, copy) NSString *title; // nil: no header
@property (nonatomic, copy) NSArray *items;
@property (nonatomic, copy) NSString *emptyText; // shown when items is empty
@end

@class CGXDrawerController;
@protocol CGXDrawerControllerDelegate <NSObject>
@optional
- (void)drawer:(CGXDrawerController *)drawer didSelectItem:(CGXDrawerItem *)item;
- (void)drawer:(CGXDrawerController *)drawer searchTextDidChange:(NSString *)text;
- (void)drawerDidTapAccount:(CGXDrawerController *)drawer;
// Long press on an item with actionsAvailable (e.g. rename / pin / archive / delete).
- (void)drawer:(CGXDrawerController *)drawer didLongPressItem:(CGXDrawerItem *)item;
@end

@interface CGXDrawerController : UIViewController <UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate>
@property (nonatomic, copy) NSArray *sections; // CGXDrawerSection
// Animated: rows that stay slide to their new place, new ones fade in, gone ones fade out
// (a background history refresh). Falls back to a plain reload off screen or for big changes.
- (void)setSections:(NSArray *)sections animated:(BOOL)animated;
@property (nonatomic, assign) BOOL showsSearch;
@property (nonatomic, copy) NSString *searchPlaceholder; // "Поиск по чатам"
@property (nonatomic, copy) NSString *accountName, *accountEmail, *accountInitials;
@property (nonatomic, assign) id<CGXDrawerControllerDelegate> delegate;
@property (nonatomic, readonly) UITableView *tableView;
@end
