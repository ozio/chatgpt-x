#import "CGXFilePresentation.h"
#import "CGXInboxController.h"
#import "../../localization/CGXLocalization.h"
#import "CGXGlyph.h"
#import "CGXTheme.h"

@implementation CGXInboxController
+ (UIViewController *)inboxScreenWithFiles:(NSArray *)files chosen:(void (^)(NSString *))chosen {
    CGXInboxController *c = [[[self alloc] initWithStyle:UITableViewStyleGrouped] autorelease];
    c->_files = [files copy]; c->_chosen = [chosen copy];
    return c;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_files release]; [_chosen release]; [super dealloc]; }
- (NSString *)note {
    return _files.count ? CGXL(@"Files you opened in ChatGPT X from other apps (“Open in…”). Choosing one only adds it to the message; nothing is sent.")
                        : CGXL(@"No files yet. In Mail, Safari or another app, tap “Open in…” and choose ChatGPT X. The file then appears here.");
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = CGXL(@"Files");
    self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc] initWithTitle:CGXL(@"Cancel") style:UIBarButtonItemStyleBordered target:self action:@selector(cancel)] autorelease];
    self.tableView.accessibilityIdentifier = @"chat.inbox";
    [CGXTheme styleGroupedTableView:self.tableView];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(looks:) name:CGXThemeAppearanceDidChangeNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(looks:) name:CGXThemeTextSizeDidChangeNotification object:nil];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [CGXTheme styleNavigationBar:self.navigationController.navigationBar variant:CGXBarVariantJade]; }
- (void)looks:(NSNotification *)n { (void)n; [CGXTheme styleGroupedTableView:self.tableView]; [self.tableView reloadData]; }
- (void)cancel { void (^c)(NSString *) = [[_chosen copy] autorelease]; if (c) c(nil); }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { (void)t; (void)s; return (NSInteger)_files.count; }
- (UIView *)tableView:(UITableView *)t viewForFooterInSection:(NSInteger)s {
    (void)s; NSString *text = [self note]; UIFont *font = [UIFont systemFontOfSize:14];
    CGFloat w = t.bounds.size.width ?: 320, h = CGXMeasureText(text, font, w - 40).height;
    UIView *v = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, w, h + (_files.count ? 16 : 40))] autorelease];
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(20, _files.count ? 6 : 30, w - 40, h)] autorelease];
    l.backgroundColor = [UIColor clearColor]; l.font = font; l.numberOfLines = 0; l.textAlignment = NSTextAlignmentCenter;
    l.textColor = [CGXTheme noteTextColor]; l.shadowColor = [CGXTheme engravedShadowColor]; l.shadowOffset = [CGXTheme engravedShadowOffset];
    CGXLabelSetText(l, text); l.accessibilityIdentifier = _files.count ? @"chat.inbox.note" : @"chat.inbox.empty";
    [v addSubview:l]; return v;
}
- (CGFloat)tableView:(UITableView *)t heightForFooterInSection:(NSInteger)s { (void)s; return CGXMeasureText([self note], [UIFont systemFontOfSize:14], (t.bounds.size.width ?: 320) - 40).height + (_files.count ? 16 : 40); }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"file"];
    if (!c) c = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"file"] autorelease];
    [CGXTheme styleGroupedCell:c position:[CGXTheme positionForRow:p.row count:(NSInteger)_files.count]];
    NSDictionary *f = _files[(NSUInteger)p.row];
    c.imageView.image = [CGXGlyph tileNamed:@"file" color:CGXTileGray size:29];
    c.textLabel.text = f[@"name"]; c.textLabel.textColor = [CGXTheme inkColor]; c.textLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    c.detailTextLabel.text = CGXFormatByteCount([f[@"bytes"] unsignedLongLongValue]);
    c.accessibilityLabel = f[@"name"]; c.accessibilityValue = c.detailTextLabel.text; c.accessibilityHint = CGXL(@"Adds the file to the message. Nothing is sent.");
    c.accessibilityTraits = UIAccessibilityTraitButton; c.accessibilityIdentifier = @"chat.inbox.file";
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    void (^c)(NSString *) = [[_chosen copy] autorelease]; if (c) c(_files[(NSUInteger)p.row][@"name"]);
}
@end
