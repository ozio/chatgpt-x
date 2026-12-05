#import "CGXRefreshControl.h"
#import "CGXTheme.h"
@interface CGXRefreshControl () { BOOL _attached; }
@end
@implementation CGXRefreshControl
- (id)init {
    if ((self = [super init])) {
        self.accessibilityIdentifier = @"chat.refresh";
        self.accessibilityTraits = UIAccessibilityTraitButton;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(lookChanged:) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(lookChanged:) name:CGXThemeTextSizeDidChangeNotification object:nil];
        [self refreshAppearance];
    }
    return self;
}
- (void)attachToTableView:(UITableView*)table inViewController:(UIViewController*)parent {
    if(_attached||!table||!parent)return;
    id<UITableViewDelegate> delegate=table.delegate;id<UITableViewDataSource> source=table.dataSource;
    // A view belongs to one controller: when the table is the parent's own view (CGXGridViewController),
    // give the parent a plain container holding it before the hosting table controller takes the table.
    if(parent.isViewLoaded&&parent.view==table){
        UIView *box=[[[UIView alloc]initWithFrame:table.frame]autorelease];box.autoresizingMask=table.autoresizingMask;box.backgroundColor=table.backgroundColor;
        parent.view=box;table.frame=box.bounds;table.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;[box addSubview:table];
    }
    UITableViewController *host=[[[UITableViewController alloc]initWithStyle:table.style]autorelease];
    [parent addChildViewController:host];host.tableView=table;(void)host.view;
    table.delegate=delegate;table.dataSource=source;host.refreshControl=self;
    [host didMoveToParentViewController:parent];_attached=YES;
}
- (void)refreshAppearance {
    self.tintColor = [CGXTheme jadeColor];
    NSString *title = self.refreshing ? CGXKitL(@"Refreshing…") : CGXKitL(@"Pull to refresh");
    self.attributedTitle = [[[NSAttributedString alloc] initWithString:title attributes:CGXTextViewAttributes([CGXTheme bodyFont], [CGXTheme secondaryInkColor])] autorelease];
    self.accessibilityLabel = title;
    self.accessibilityHint = CGXKitL(@"Refreshes this conversation and its title");
}
- (void)lookChanged:(NSNotification*)note { (void)note; [self refreshAppearance]; }
- (void)beginRefreshing { [super beginRefreshing]; [self refreshAppearance]; }
- (void)endRefreshing { [super endRefreshing]; [self refreshAppearance]; }
- (void)setEnabled:(BOOL)enabled { [super setEnabled:enabled]; self.accessibilityTraits = UIAccessibilityTraitButton | (enabled ? 0 : UIAccessibilityTraitNotEnabled); }
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [super dealloc]; }
@end
