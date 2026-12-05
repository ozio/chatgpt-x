#import "CGXFormViewController.h"
#import "CGXTheme.h"
#import <objc/runtime.h>
#import <objc/message.h>

@implementation CGXFormRow
@synthesize kind = _kind, title = _title, subtitle = _subtitle, value = _value, glyph = _glyph, tile = _tile, showsLamp = _showsLamp, lamp = _lamp, on = _on, checked = _checked,
    enabled = _enabled, destructive = _destructive, disclosure = _disclosure, busy = _busy, text = _text, placeholder = _placeholder, maxLength = _maxLength, identifier = _identifier, userInfo = _userInfo, leadingCheck = _leadingCheck, detailButton = _detailButton;
+ (CGXFormRow *)rowWithKind:(CGXFormRowKind)kind title:(NSString *)title {
    CGXFormRow *r = [[[self alloc] init] autorelease];
    r.kind = kind; r.title = title; r.enabled = YES;
    return r;
}
- (void)dealloc { [_title release]; [_subtitle release]; [_value release]; [_glyph release]; [_text release]; [_placeholder release]; [_identifier release]; [_userInfo release]; [super dealloc]; }
@end

@implementation CGXFormSection
@synthesize title = _title, footer = _footer, rows = _rows, busy = _busy;
+ (CGXFormSection *)sectionWithTitle:(NSString *)title rows:(NSArray *)rows {
    CGXFormSection *s = [[[self alloc] init] autorelease];
    s.title = title; s.rows = rows;
    return s;
}
- (void)dealloc { [_title release]; [_footer release]; [_rows release]; [super dealloc]; }
@end

// Fonts follow the text size: titles bold body + 1 (17 pt at the default step), second
// lines, values, notes and footers body − 2 (14 pt).
static UIFont *CGXFormTitleFont(void) { return [UIFont boldSystemFontOfSize:[CGXTheme bodyFont].pointSize + 1]; }
static UIFont *CGXFormSmallFont(void) { return [UIFont systemFontOfSize:[CGXTheme bodyFont].pointSize - 2]; }
static UIFont *CGXFormFieldFont(void) { return [UIFont systemFontOfSize:[CGXTheme bodyFont].pointSize]; }
// The iOS 6 disclosure chevron, drawn: used when a row's own accessory (lamp, count)
// would otherwise hide the stock one.
static UIImage *CGXFormChevron(void) {
    BOOL dark = [CGXTheme isDark];
    return [CGXTheme imageForKey:(dark ? @"form-chevron-d" : @"form-chevron") size:CGSizeMake(10, 14) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        (void)r;
        CGContextSetLineWidth(ctx, 3); CGContextSetLineCap(ctx, kCGLineCapSquare); CGContextSetLineJoin(ctx, kCGLineJoinMiter);
        CGContextSetStrokeColorWithColor(ctx, CGXHex(dark ? 0x787a80 : 0x878787).CGColor);
        CGContextMoveToPoint(ctx, 2.5, 2.5); CGContextAddLineToPoint(ctx, 7, 7); CGContextAddLineToPoint(ctx, 2.5, 11.5); CGContextStrokePath(ctx);
    }];
}
static const char kRCFormRowKey = 0;
// Wi-Fi style check in the left gutter; an empty image of the same size keeps rows aligned.
static UIImage *CGXFormLeadingCheck(BOOL on) {
    if (on) return [CGXGlyph imageNamed:@"check" size:20 color:[CGXTheme jadeColor]];
    static UIImage *blank; if (!blank) { UIGraphicsBeginImageContextWithOptions(CGSizeMake(20, 20), NO, 0); blank = [UIGraphicsGetImageFromCurrentImageContext() retain]; UIGraphicsEndImageContext(); }
    return blank;
}

@interface CGXFormViewController () { NSArray *_sections; NSString *_headerText, *_busyLabel; UIView *_headerView; BOOL _busy; id<CGXFormDelegate> _delegate; CGXFormRow *_editing; UIBarButtonItem *_savedItem; }
@end

@implementation CGXFormViewController
@synthesize sections = _sections, headerText = _headerText, headerView = _headerView, busy = _busy, busyAccessibilityLabel = _busyLabel, delegate = _delegate;

- (id)init { return [self initWithStyle:UITableViewStyleGrouped]; }
- (id)initWithStyle:(UITableViewStyle)style {
    (void)style;
    if ((self = [super initWithStyle:UITableViewStyleGrouped])) _sections = [[NSArray alloc] init];
    return self;
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _delegate = nil; [_sections release]; [_headerText release]; [_headerView release]; [_busyLabel release]; [_editing release]; [_savedItem release];
    [super dealloc];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    [CGXTheme styleGroupedTableView:self.tableView];
    NSNotificationCenter *n = [NSNotificationCenter defaultCenter];
    [n addObserver:self selector:@selector(looksChanged:) name:CGXThemeAppearanceDidChangeNotification object:nil];
    [n addObserver:self selector:@selector(looksChanged:) name:CGXThemeTextSizeDidChangeNotification object:nil];
    [self renderBusy]; [self renderHeader];
}
- (BOOL)shouldAutorotate { return YES; }
- (NSUInteger)supportedInterfaceOrientations { return CGXIsPad() ? UIInterfaceOrientationMaskAll : UIInterfaceOrientationMaskPortrait; }
- (void)looksChanged:(NSNotification *)n { (void)n; if (!self.isViewLoaded) return; [CGXTheme styleGroupedTableView:self.tableView]; [self renderHeader]; [self.tableView reloadData]; }
- (void)setSections:(NSArray *)sections {
    NSArray *s = [(sections ? sections : [NSArray array]) copy];
    [_sections release]; _sections = s;
    if (self.isViewLoaded) [self.tableView reloadData];
}
- (void)setHeaderText:(NSString *)t { NSString *c = [t copy]; [_headerText release]; _headerText = c; if (self.isViewLoaded) [self renderHeader]; }
- (void)setBusyAccessibilityLabel:(NSString *)l { NSString *c = [l copy]; [_busyLabel release]; _busyLabel = c; if (self.isViewLoaded) [self renderBusy]; }
- (void)setBusy:(BOOL)busy { if (busy == _busy) return; _busy = busy; if (self.isViewLoaded) { [self renderBusy]; [self.tableView reloadData]; } }
- (void)endEditing { [self.view endEditing:YES]; }
- (void)renderBusy {
    self.tableView.userInteractionEnabled = !_busy;
    if (!_busy) { if ([self.navigationItem.rightBarButtonItem.customView isKindOfClass:[UIActivityIndicatorView class]]) self.navigationItem.rightBarButtonItem = _savedItem; [_savedItem release]; _savedItem = nil; return; }
    if (![self.navigationItem.rightBarButtonItem.customView isKindOfClass:[UIActivityIndicatorView class]]) { [_savedItem release]; _savedItem = [self.navigationItem.rightBarButtonItem retain]; } // the caller's item returns after busy
    UIActivityIndicatorView *spin = [[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite] autorelease];
    [spin startAnimating];
    spin.accessibilityLabel = _busyLabel.length ? _busyLabel : CGXKitL(@"Please wait…");
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc] initWithCustomView:spin] autorelease];
}
- (UILabel *)engravedLabel:(NSString *)text width:(CGFloat)w {
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    l.backgroundColor = [UIColor clearColor]; l.font = CGXFormSmallFont(); l.numberOfLines = 0; l.textAlignment = NSTextAlignmentCenter;
    l.textColor = [CGXTheme noteTextColor]; l.shadowColor = [CGXTheme engravedShadowColor]; l.shadowOffset = [CGXTheme engravedShadowOffset];
    l.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    CGXLabelSetText(l, text);
    l.frame = CGRectMake(20, 6, w - 40, CGXMeasureText(text, l.font, w - 40).height);
    return l;
}
- (void)setHeaderView:(UIView *)v { if (v == _headerView) return; [_headerView release]; _headerView = [v retain]; if (self.isViewLoaded) [self renderHeader]; }
- (void)renderHeader {
    if (_headerView) {
        CGFloat w = self.tableView.bounds.size.width ? self.tableView.bounds.size.width : 320;
        CGFloat h = [_headerView respondsToSelector:@selector(heightForWidth:)] ? ((CGFloat (*)(id, SEL, CGFloat))objc_msgSend)(_headerView, @selector(heightForWidth:), w) : _headerView.frame.size.height;
        _headerView.frame = CGRectMake(0, 0, w, ceil(h)); _headerView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        self.tableView.tableHeaderView = nil; self.tableView.tableHeaderView = _headerView; return;
    }
    if (!_headerText.length) { self.tableView.tableHeaderView = nil; return; }
    CGFloat w = self.tableView.bounds.size.width ? self.tableView.bounds.size.width : 320;
    UILabel *l = [self engravedLabel:_headerText width:w];
    l.frame = CGRectMake(20, 14, w - 40, l.frame.size.height);
    UIView *v = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, w, l.frame.size.height + 18)] autorelease];
    [v addSubview:l];
    self.tableView.tableHeaderView = v;
}

- (CGXFormSection *)sectionAt:(NSInteger)s { return (s >= 0 && (NSUInteger)s < _sections.count) ? [_sections objectAtIndex:(NSUInteger)s] : nil; }
- (CGXFormRow *)rowAt:(NSIndexPath *)p { NSArray *r = [self sectionAt:p.section].rows; return (p.row >= 0 && (NSUInteger)p.row < r.count) ? [r objectAtIndex:(NSUInteger)p.row] : nil; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { (void)t; return (NSInteger)_sections.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { (void)t; return (NSInteger)[self sectionAt:s].rows.count; }
- (UIView *)tableView:(UITableView *)t viewForHeaderInSection:(NSInteger)s {
    NSString *title = [self sectionAt:s].title;
    if (!title.length) return nil;
    UIView *v = [CGXTheme groupedHeaderViewWithTitle:title width:(t.bounds.size.width ? t.bounds.size.width : 320)];
    for (UIView *l in v.subviews) l.accessibilityTraits = UIAccessibilityTraitHeader;
    if ([self sectionAt:s].busy) {
        UILabel *label = nil; for (UIView *l in v.subviews) if ([l isKindOfClass:[UILabel class]]) label = (UILabel *)l;
        UIActivityIndicatorView *spin = [[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:([CGXTheme isDark] ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray)] autorelease];
        CGFloat x = label ? CGRectGetMinX(label.frame) + MIN(label.frame.size.width, [label sizeThatFits:label.frame.size].width) + 8 : 30;
        spin.frame = CGRectMake(x, label ? floor(CGRectGetMidY(label.frame) - 10) : 14, 20, 20); [spin startAnimating]; [v addSubview:spin];
    }
    return v;
}
- (CGFloat)tableView:(UITableView *)t heightForHeaderInSection:(NSInteger)s { (void)t; return [self sectionAt:s].title.length ? 44 : 10; }
- (UIView *)tableView:(UITableView *)t viewForFooterInSection:(NSInteger)s {
    NSString *f = [self sectionAt:s].footer;
    if (!f.length) return nil;
    CGFloat w = t.bounds.size.width ? t.bounds.size.width : 320;
    UILabel *l = [self engravedLabel:f width:w];
    UIView *v = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, w, l.frame.size.height + 16)] autorelease];
    [v addSubview:l];
    return v;
}
- (CGFloat)tableView:(UITableView *)t heightForFooterInSection:(NSInteger)s {
    NSString *f = [self sectionAt:s].footer;
    return f.length ? CGXMeasureText(f, CGXFormSmallFont(), (t.bounds.size.width ? t.bounds.size.width : 320) - 40).height + 16 : 1;
}
- (CGFloat)textWidth:(UITableView *)t row:(CGXFormRow *)row {
    CGFloat w = (t.bounds.size.width ? t.bounds.size.width : 320) - 20 - 20; // grouped inset + cell padding
    if (row.leadingCheck) w -= 20 + 10; else if (row.glyph.length) w -= 29 + 10;
    if (row.detailButton) w -= 34;
    // The value takes what it needs (a count is narrow), up to 130 pt, and the lamp 14.
    if (row.kind == CGXFormRowValue && row.value.length) w -= MIN(130, ceil([row.value sizeWithFont:(row.subtitle.length ? CGXFormSmallFont() : CGXFormFieldFont())].width) + 12);
    if (row.kind == CGXFormRowValue && row.showsLamp) w -= 14;
    if (row.kind == CGXFormRowSwitch) w -= 79 + 8;
    if (row.kind == CGXFormRowCheck || row.disclosure) w -= 24;
    return MAX(80, w);
}
- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)p {
    CGXFormRow *row = [self rowAt:p];
    switch (row.kind) {
        case CGXFormRowLongText: return ceil(CGXFormFieldFont().lineHeight * 4 + 20);
        case CGXFormRowNote: return MAX(44, ceil(CGXMeasureText(row.subtitle.length ? row.subtitle : row.title, CGXFormSmallFont(), [self textWidth:t row:row]).height + 22));
        case CGXFormRowText: case CGXFormRowButton: return 44;
        default: {
            CGFloat h = CGXFormTitleFont().lineHeight + 20;
            if (row.subtitle.length) h += CGXMeasureText(row.subtitle, CGXFormSmallFont(), [self textWidth:t row:row]).height + 1;
            return MAX(44, ceil(h));
        }
    }
}

- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    CGXFormRow *row = [self rowAt:p];
    BOOL twoLines = row.kind == CGXFormRowValue && row.subtitle.length; // value moves into a right-hand label
    NSString *reuse = [NSString stringWithFormat:@"CGXForm%d%@", (int)row.kind, twoLines ? @"s" : @""];
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:reuse];
    if (!c) {
        c = [[[UITableViewCell alloc] initWithStyle:(row.kind == CGXFormRowValue && !twoLines ? UITableViewCellStyleValue1 : UITableViewCellStyleSubtitle) reuseIdentifier:reuse] autorelease];
        if (row.kind == CGXFormRowSwitch) { UISwitch *sw = [[[UISwitch alloc] initWithFrame:CGRectZero] autorelease]; [sw addTarget:self action:@selector(toggled:) forControlEvents:UIControlEventValueChanged]; c.accessoryView = sw; }
        if (row.kind == CGXFormRowText) {
            UITextField *f = [[[UITextField alloc] initWithFrame:CGRectInset(c.contentView.bounds, 10, 0)] autorelease];
            f.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; f.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
            f.delegate = self; f.tag = 71; f.clearButtonMode = UITextFieldViewModeWhileEditing; f.returnKeyType = UIReturnKeyDone;
            [f addTarget:self action:@selector(fieldChanged:) forControlEvents:UIControlEventEditingChanged];
            [c.contentView addSubview:f];
        }
        if (row.kind == CGXFormRowLongText) {
            UITextView *v = [[[UITextView alloc] initWithFrame:CGRectInset(c.contentView.bounds, 4, 4)] autorelease];
            v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; v.backgroundColor = [UIColor clearColor]; v.delegate = self; v.tag = 72;
            [c.contentView addSubview:v];
        }
    }
    [CGXTheme styleGroupedCell:c position:[CGXTheme positionForRow:p.row count:(NSInteger)[self sectionAt:p.section].rows.count]];
    objc_setAssociatedObject(c, &kRCFormRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    BOOL enabled = row.enabled && !_busy;
    c.textLabel.backgroundColor = c.detailTextLabel.backgroundColor = [UIColor clearColor];
    c.textLabel.font = CGXFormTitleFont(); c.textLabel.textAlignment = NSTextAlignmentLeft; c.textLabel.numberOfLines = 1; c.textLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    c.textLabel.textColor = enabled || row.kind == CGXFormRowNote ? [CGXTheme inkColor] : [CGXTheme secondaryInkColor];
    c.detailTextLabel.font = CGXFormSmallFont(); c.detailTextLabel.textColor = [CGXTheme secondaryInkColor]; c.detailTextLabel.numberOfLines = 0;
    c.imageView.image = row.leadingCheck ? CGXFormLeadingCheck(row.checked) : row.glyph.length ? [CGXGlyph tileNamed:row.glyph color:row.tile size:29] : nil;
    c.accessoryType = UITableViewCellAccessoryNone;
    if (row.kind != CGXFormRowSwitch) c.accessoryView = nil;
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    c.isAccessibilityElement = YES; c.accessibilityIdentifier = row.identifier; c.accessibilityHint = nil;
    UIAccessibilityTraits traits = enabled ? 0 : UIAccessibilityTraitNotEnabled;
    c.textLabel.text = row.title;
    CGXLabelSetText(c.detailTextLabel, row.subtitle.length ? row.subtitle : nil); // multi-line: iOS 6 drops words with plain .text
    switch (row.kind) {
        case CGXFormRowValue: {
            c.detailTextLabel.numberOfLines = twoLines ? 0 : 1; if (twoLines) CGXLabelSetText(c.detailTextLabel, row.subtitle); else c.detailTextLabel.text = row.value;
            if (row.busy) { UIActivityIndicatorView *s = [[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:([CGXTheme isDark] ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray)] autorelease]; [s startAnimating]; c.accessoryView = s; }
            else if (row.showsLamp || (twoLines && row.value.length)) {
                UIView *box = [[[UIView alloc] initWithFrame:CGRectZero] autorelease]; CGFloat x = 0;
                if (row.showsLamp) { CGXLampView *l = [[[CGXLampView alloc] initWithDiameter:9] autorelease]; l.state = row.lamp; l.center = CGPointMake(5, 11); [box addSubview:l]; x = 14; }
                if (twoLines && row.value.length) { UILabel *v = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease]; v.backgroundColor = [UIColor clearColor]; v.font = CGXFormSmallFont(); v.textColor = [CGXTheme linkColor]; v.text = row.value; [v sizeToFit]; v.frame = CGRectMake(x, 0, MIN(v.frame.size.width, 120), 22); [box addSubview:v]; x += v.frame.size.width; }
                if (row.disclosure) { UIImageView *chev = [[[UIImageView alloc] initWithImage:CGXFormChevron()] autorelease]; chev.frame = CGRectMake(x + 9, 4, 10, 14); [box addSubview:chev]; x += 19; }
                box.frame = CGRectMake(0, 0, MAX(x, 10), 22); c.accessoryView = box;
            }
            if (row.detailButton && !row.busy) {
                UIButton *info = [UIButton buttonWithType:UIButtonTypeDetailDisclosure];
                [info addTarget:self action:@selector(detailTapped:event:) forControlEvents:UIControlEventTouchUpInside];
                info.accessibilityLabel = [NSString stringWithFormat:CGXKitL(@"%@, details"), row.title ? row.title : @""];
                if (c.accessoryView) { UIView *box = c.accessoryView; CGRect f = box.frame; info.frame = CGRectMake(f.size.width + 8, floor((f.size.height - info.frame.size.height) / 2), info.frame.size.width, info.frame.size.height); box.frame = CGRectMake(0, 0, CGRectGetMaxX(info.frame), MAX(f.size.height, info.frame.size.height)); [box addSubview:info]; }
                else c.accessoryView = info;
            }
            if (row.disclosure && !row.busy && !c.accessoryView) c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            if ((row.disclosure || row.leadingCheck) && enabled) c.selectionStyle = UITableViewCellSelectionStyleBlue;
            traits |= (row.disclosure || row.leadingCheck) ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText;
            if (row.leadingCheck && row.checked) traits |= UIAccessibilityTraitSelected;
            c.accessibilityValue = [[NSArray arrayWithObjects:(row.value ? row.value : @""), (row.subtitle ? row.subtitle : @""), nil] componentsJoinedByString:@" "];
            break; }
        case CGXFormRowSwitch: {
            UISwitch *sw = (UISwitch *)c.accessoryView; sw.on = row.on; sw.enabled = enabled;
            traits |= UIAccessibilityTraitButton | (row.on ? UIAccessibilityTraitSelected : 0);
            c.accessibilityValue = [NSString stringWithFormat:@"%@%@%@", row.on ? CGXKitL(@"On") : CGXKitL(@"Off"), row.subtitle.length ? @". " : @"", row.subtitle ? row.subtitle : @""];
            break; }
        case CGXFormRowButton: {
            c.textLabel.textAlignment = NSTextAlignmentCenter; c.detailTextLabel.text = nil;
            c.textLabel.textColor = !enabled ? [CGXTheme secondaryInkColor] : row.destructive ? [CGXTheme errorInkColor] : [CGXTheme linkColor];
            if (row.busy) { UIActivityIndicatorView *s = [[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:([CGXTheme isDark] ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray)] autorelease]; [s startAnimating]; c.accessoryView = s; }
            if (enabled) c.selectionStyle = UITableViewCellSelectionStyleBlue;
            traits |= UIAccessibilityTraitButton;
            break; }
        case CGXFormRowText: {
            c.textLabel.text = nil; c.detailTextLabel.text = nil;
            UITextField *f = (UITextField *)[c.contentView viewWithTag:71];
            f.font = CGXFormFieldFont(); f.textColor = [CGXTheme inkColor]; f.placeholder = row.placeholder.length ? row.placeholder : row.title; f.enabled = enabled;
            f.keyboardAppearance = [CGXTheme isDark] ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
            if (row != _editing || !f.isFirstResponder) f.text = row.text;
            objc_setAssociatedObject(f, &kRCFormRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            f.accessibilityLabel = row.title; f.accessibilityIdentifier = row.identifier; c.isAccessibilityElement = NO;
            break; }
        case CGXFormRowLongText: {
            c.textLabel.text = nil; c.detailTextLabel.text = nil;
            UITextView *v = (UITextView *)[c.contentView viewWithTag:72];
            v.editable = enabled;
            v.keyboardAppearance = [CGXTheme isDark] ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
            if (row != _editing || !v.isFirstResponder) v.attributedText = [[[NSAttributedString alloc] initWithString:(row.text ? row.text : @"") attributes:CGXTextViewAttributes(CGXFormFieldFont(), [CGXTheme inkColor])] autorelease];
            objc_setAssociatedObject(v, &kRCFormRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            v.accessibilityLabel = row.title; v.accessibilityHint = row.placeholder; v.accessibilityIdentifier = row.identifier; c.isAccessibilityElement = NO;
            break; }
        case CGXFormRowNote: {
            c.textLabel.font = CGXFormSmallFont(); c.textLabel.numberOfLines = 0; c.textLabel.textColor = [CGXTheme secondaryInkColor];
            CGXLabelSetText(c.textLabel, row.subtitle.length ? row.subtitle : row.title);
            c.detailTextLabel.text = nil; traits = UIAccessibilityTraitStaticText;
            break; }
        case CGXFormRowCheck: {
            c.accessoryView = row.checked ? [CGXTheme checkmarkAccessoryView] : nil;
            if (enabled) c.selectionStyle = UITableViewCellSelectionStyleBlue;
            traits |= UIAccessibilityTraitButton | (row.checked ? UIAccessibilityTraitSelected : 0);
            c.accessibilityValue = row.subtitle;
            break; }
    }
    if (row.kind != CGXFormRowValue && row.kind != CGXFormRowSwitch && row.kind != CGXFormRowCheck) c.accessibilityValue = nil;
    c.accessibilityLabel = row.kind == CGXFormRowNote ? (row.subtitle.length ? row.subtitle : row.title) : row.title;
    c.accessibilityTraits = traits;
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    CGXFormRow *row = [self rowAt:p];
    if (_busy || !row.enabled || row.busy) return;
    if (row.kind == CGXFormRowButton || row.kind == CGXFormRowCheck || (row.kind == CGXFormRowValue && (row.disclosure || row.leadingCheck)))
        if ([_delegate respondsToSelector:@selector(form:didSelectRow:)]) [_delegate form:self didSelectRow:row];
}
- (void)detailTapped:(UIButton *)b event:(UIEvent *)e {
    NSIndexPath *p = [self.tableView indexPathForRowAtPoint:[[[e allTouches] anyObject] locationInView:self.tableView]];
    CGXFormRow *row = p ? [self rowAt:p] : nil;
    if (!row || _busy || !row.enabled) return;
    if ([_delegate respondsToSelector:@selector(form:didTapDetailOfRow:)]) [_delegate form:self didTapDetailOfRow:row];
}
- (void)toggled:(UISwitch *)sw {
    UIView *v = sw; while (v && ![v isKindOfClass:[UITableViewCell class]]) v = v.superview;
    CGXFormRow *row = v ? objc_getAssociatedObject(v, &kRCFormRowKey) : nil;
    if (!row || _busy || !row.enabled) { sw.on = row.on; return; }
    row.on = sw.on;
    if ([_delegate respondsToSelector:@selector(form:didToggleRow:)]) [_delegate form:self didToggleRow:row];
}
- (void)report:(CGXFormRow *)row text:(NSString *)text {
    if (!row) return;
    if (row.maxLength && text.length > row.maxLength) text = [text substringToIndex:row.maxLength];
    row.text = text;
    if ([_delegate respondsToSelector:@selector(form:didChangeTextOfRow:)]) [_delegate form:self didChangeTextOfRow:row];
}
- (void)fieldChanged:(UITextField *)f { [self report:objc_getAssociatedObject(f, &kRCFormRowKey) text:f.text ? f.text : @""]; }
- (void)textFieldDidBeginEditing:(UITextField *)f { [_editing release]; _editing = [objc_getAssociatedObject(f, &kRCFormRowKey) retain]; }
- (void)textFieldDidEndEditing:(UITextField *)f { (void)f; [_editing release]; _editing = nil; }
- (BOOL)textFieldShouldReturn:(UITextField *)f { [f resignFirstResponder]; return NO; }
- (BOOL)textField:(UITextField *)f shouldChangeCharactersInRange:(NSRange)r replacementString:(NSString *)s {
    CGXFormRow *row = objc_getAssociatedObject(f, &kRCFormRowKey);
    return !row.maxLength || f.text.length - r.length + s.length <= row.maxLength;
}
- (void)textViewDidBeginEditing:(UITextView *)v { [_editing release]; _editing = [objc_getAssociatedObject(v, &kRCFormRowKey) retain]; }
- (void)textViewDidEndEditing:(UITextView *)v { (void)v; [_editing release]; _editing = nil; }
- (void)textViewDidChange:(UITextView *)v { [self report:objc_getAssociatedObject(v, &kRCFormRowKey) text:v.attributedText.string ? v.attributedText.string : @""]; }
- (BOOL)textView:(UITextView *)v shouldChangeTextInRange:(NSRange)r replacementText:(NSString *)s {
    CGXFormRow *row = objc_getAssociatedObject(v, &kRCFormRowKey);
    return !row.maxLength || v.attributedText.length - r.length + s.length <= row.maxLength;
}
@end
