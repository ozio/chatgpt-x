#import "CGXFileChangesPartView.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"

@implementation CGXFileChange
@synthesize path = _path, kind = _kind, added = _added, removed = _removed, userInfo = _userInfo;
+ (id)changeWithPath:(NSString *)path kind:(CGXFileChangeKind)kind added:(NSInteger)added removed:(NSInteger)removed {
    CGXFileChange *c = [[[self alloc] init] autorelease]; c.path = path; c.kind = kind; c.added = added; c.removed = removed; return c;
}
- (void)dealloc { [_path release]; [_userInfo release]; [super dealloc]; }
- (NSString *)fileName { return [_path lastPathComponent]; }
- (NSString *)directory { NSRange r = [_path rangeOfString:@"/" options:NSBackwardsSearch]; return r.location == NSNotFound ? @"" : [_path substringToIndex:r.location + 1]; }
@end

static UIFont *CGXCountsFont(CGFloat size) {
    UIFont *f = [UIFont fontWithName:@"Menlo-Bold" size:size];
    return f ? f : [UIFont fontWithName:@"Courier-Bold" size:size + 1];
}

NSAttributedString *CGXChangeCountsText(NSInteger added, NSInteger removed, CGFloat fontSize) {
    BOOL dark = [CGXTheme isDark];
    UIFont *f = CGXCountsFont(fontSize);
    NSMutableAttributedString *s = [[[NSMutableAttributedString alloc] init] autorelease];
    [s appendAttributedString:[[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"+%ld", (long)added] attributes:
        [NSDictionary dictionaryWithObjectsAndKeys:f, NSFontAttributeName, CGXHex(dark ? 0x6fd49a : 0x1f8a4c), NSForegroundColorAttributeName, nil]] autorelease]];
    [s appendAttributedString:[[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@" −%ld", (long)removed] attributes:
        [NSDictionary dictionaryWithObjectsAndKeys:f, NSFontAttributeName, CGXHex(dark ? 0xff8c7f : 0xc42515), NSForegroundColorAttributeName, nil]] autorelease]];
    return s;
}

NSString *CGXChangeCountsAccessibilityText(NSInteger added, NSInteger removed) {
    return [NSString stringWithFormat:CGXKitL(@"lines added: %ld, removed: %ld"), (long)added, (long)removed];
}

NSString *CGXFileChangeKindName(CGXFileChangeKind kind) {
    return kind == CGXFileChangeAdded ? CGXKitL(@"Added") : (kind == CGXFileChangeDeleted ? CGXKitL(@"Deleted") : CGXKitL(@"Modified"));
}

UIImage *CGXFileChangeBadge(CGXFileChangeKind kind) {
    return [CGXTheme imageForKey:[NSString stringWithFormat:@"cx-badge-%d", (int)kind] size:CGSizeMake(17, 18) capInsets:UIEdgeInsetsZero drawing:^(CGContextRef ctx, CGRect r) {
        unsigned top = kind == CGXFileChangeAdded ? 0x7fdcab : (kind == CGXFileChangeDeleted ? 0xff8c7f : 0xffc874);
        unsigned bottom = kind == CGXFileChangeAdded ? 0x1e9656 : (kind == CGXFileChangeDeleted ? 0xc9200f : 0xe07a0c);
        CGRect box = CGRectMake(0, 0, 17, 17);
        CGPathRef p = CGXCreateRoundedRectPath(box, 4);
        CGContextSaveGState(ctx); CGContextAddPath(ctx, p); CGContextClip(ctx);
        CGXDrawVerticalGradient(ctx, box, [NSArray arrayWithObjects:CGXHex(top), CGXHex(bottom), nil], nil);
        CGContextSetFillColorWithColor(ctx, CGXHexA(0xffffff, .4).CGColor); CGContextFillRect(ctx, CGRectMake(0, 0, 17, 1));
        CGContextRestoreGState(ctx); CGPathRelease(p);
        NSString *letter = kind == CGXFileChangeAdded ? @"A" : (kind == CGXFileChangeDeleted ? @"D" : @"M");
        UIFont *f = [UIFont boldSystemFontOfSize:11];
        CGContextSetFillColorWithColor(ctx, CGXHexA(0x000000, .35).CGColor);
        [letter drawInRect:CGRectMake(0, 1, 17, 14) withFont:f lineBreakMode:NSLineBreakByClipping alignment:NSTextAlignmentCenter];
        CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);
        [letter drawInRect:CGRectMake(0, 2, 17, 14) withFont:f lineBreakMode:NSLineBreakByClipping alignment:NSTextAlignmentCenter];
        (void)r;
    }];
}

static NSAttributedString *CGXPathText(CGXFileChange *c) {
    BOOL dark = [CGXTheme isDark];
    NSMutableAttributedString *s = [[[NSMutableAttributedString alloc] initWithString:c.directory attributes:
        [NSDictionary dictionaryWithObjectsAndKeys:[UIFont systemFontOfSize:13], NSFontAttributeName, CGXHex(dark ? 0x8fa39a : 0x7c8c84), NSForegroundColorAttributeName, nil]] autorelease];
    [s appendAttributedString:[[[NSAttributedString alloc] initWithString:c.fileName attributes:
        [NSDictionary dictionaryWithObjectsAndKeys:[UIFont boldSystemFontOfSize:14], NSFontAttributeName, CGXHex(dark ? 0xe3ece7 : 0x1d2924), NSForegroundColorAttributeName, nil]] autorelease]];
    return s;
}

static UIImage *CGXRowHighlight(void) {
    return [CGXTheme imageForKey:([CGXTheme isDark] ? @"cx-row-hl-d" : @"cx-row-hl") size:CGSizeMake(4, 4) capInsets:UIEdgeInsetsMake(1, 1, 1, 1) drawing:^(CGContextRef ctx, CGRect r) {
        CGContextSetFillColorWithColor(ctx, CGXHex([CGXTheme isDark] ? 0x24342c : 0xe2f1e9).CGColor); CGContextFillRect(ctx, r);
    }];
}

#define CGX_FC_HEAD 30
#define CGX_FC_ROW 35

@interface CGXFileChangesPartView () { NSArray *_changes; UILabel *_head, *_total; NSMutableArray *_rows; }
@end

@implementation CGXFileChangesPartView
@synthesize changesDelegate = _changesDelegate;

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.plainFill = YES; self.fillTop = 0xffffff;
        _head = [[self labelWithRole:CGXPartTextTitle font:[UIFont boldSystemFontOfSize:13]] retain];
        _head.isAccessibilityElement = YES; _head.accessibilityTraits = UIAccessibilityTraitHeader;
        _total = [[UILabel alloc] initWithFrame:CGRectZero]; _total.backgroundColor = [UIColor clearColor]; _total.textAlignment = NSTextAlignmentRight;
        [self addSubview:_total];
        _rows = [[NSMutableArray alloc] init];
    }
    return self;
}
- (void)dealloc { [_changes release]; [_head release]; [_total release]; [_rows release]; [super dealloc]; }

- (NSArray *)changes { return _changes; }
- (void)setChanges:(NSArray *)changes {
    if (changes == _changes || [changes isEqualToArray:_changes]) return;
    [_changes release]; _changes = [changes copy];
    for (UIView *v in _rows) [v removeFromSuperview];
    [_rows removeAllObjects];
    NSUInteger i = 0;
    for (CGXFileChange *c in _changes) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = (NSInteger)i++;
        [b addTarget:self action:@selector(tapRow:) forControlEvents:UIControlEventTouchUpInside];
        UIImageView *badge = [[[UIImageView alloc] initWithImage:CGXFileChangeBadge(c.kind)] autorelease]; badge.tag = 101; [b addSubview:badge];
        UILabel *path = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease]; path.tag = 102; path.backgroundColor = [UIColor clearColor]; path.lineBreakMode = NSLineBreakByTruncatingHead; [b addSubview:path];
        UILabel *counts = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease]; counts.tag = 103; counts.backgroundColor = [UIColor clearColor]; counts.textAlignment = NSTextAlignmentRight; [b addSubview:counts];
        b.isAccessibilityElement = YES; b.accessibilityTraits = UIAccessibilityTraitButton;
        b.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", CGXFileChangeKindName(c.kind), c.path];
        b.accessibilityValue = CGXChangeCountsAccessibilityText(c.added, c.removed);
        b.accessibilityHint = CGXKitL(@"Opens the diff");
        [self addSubview:b]; [_rows addObject:b];
    }
    [self applyAppearance];
    [self notifyHeightChange];
}

- (void)applyAppearance {
    [super applyAppearance];
    NSInteger a = 0, d = 0;
    for (CGXFileChange *c in _changes) { a += c.added; d += c.removed; }
    _head.text = [NSString stringWithFormat:CGXKitL(@"Changed files: %lu"), (unsigned long)_changes.count];
    _head.accessibilityValue = CGXChangeCountsAccessibilityText(a, d);
    _total.attributedText = CGXChangeCountsText(a, d, 12);
    NSUInteger i = 0;
    for (UIButton *b in _rows) {
        CGXFileChange *c = [_changes objectAtIndex:i++];
        [b setBackgroundImage:CGXRowHighlight() forState:UIControlStateHighlighted];
        ((UILabel *)[b viewWithTag:102]).attributedText = CGXPathText(c);
        ((UILabel *)[b viewWithTag:103]).attributedText = CGXChangeCountsText(c.added, c.removed, 11);
    }
}

- (CGFloat)layoutForWidth:(CGFloat)w apply:(BOOL)apply {
    if (apply) {
        _head.frame = CGRectMake(10, 0, w - 110, CGX_FC_HEAD);
        _total.frame = CGRectMake(w - 100, 0, 90, CGX_FC_HEAD);
        CGFloat y = CGX_FC_HEAD + 1;
        for (UIButton *b in _rows) {
            b.frame = CGRectMake(1, y, w - 2, CGX_FC_ROW);
            [b viewWithTag:101].frame = CGRectMake(9, 9, 17, 18);
            [b viewWithTag:103].frame = CGRectMake(w - 92, 0, 82, CGX_FC_ROW);
            [b viewWithTag:102].frame = CGRectMake(33, 0, w - 2 - 33 - 92, CGX_FC_ROW);
            y += CGX_FC_ROW;
        }
    }
    return CGX_FC_HEAD + 1 + CGX_FC_ROW * _rows.count + 1;
}

- (void)drawContent:(CGContextRef)ctx {
    BOOL dark = [CGXTheme isDark];
    CGXDrawVerticalGradient(ctx, CGRectMake(0, 0, self.bounds.size.width, CGX_FC_HEAD), [NSArray arrayWithObjects:CGXHex(dark ? 0x26352e : 0xf7faf8), CGXHex(dark ? 0x1f2c26 : 0xe9efec), nil], nil);
    if (dark) { CGContextSetFillColorWithColor(ctx, CGXHex(0x1d2a24).CGColor); CGContextFillRect(ctx, CGRectMake(0, CGX_FC_HEAD, self.bounds.size.width, self.bounds.size.height - CGX_FC_HEAD)); }
    [self drawHairlineAtY:CGX_FC_HEAD context:ctx];
    for (NSUInteger i = 1; i < _rows.count; i++) [self drawHairlineAtY:CGX_FC_HEAD + 1 + CGX_FC_ROW * i context:ctx];
}

- (void)tapRow:(UIButton *)b {
    if ((NSUInteger)b.tag >= _changes.count) return;
    if ([_changesDelegate respondsToSelector:@selector(fileChangesPart:didSelectChange:)]) [_changesDelegate fileChangesPart:self didSelectChange:[_changes objectAtIndex:(NSUInteger)b.tag]];
}
@end

@interface CGXChangesStripView () { UIImageView *_bg, *_glyph, *_chev; UILabel *_text, *_counts; }
@end

@implementation CGXChangesStripView
@synthesize fileCount = _fileCount, added = _added, removed = _removed, review = _review, reviewCount = _reviewCount;

- (id)initWithFrame:(CGRect)frame {
    if (CGRectIsEmpty(frame)) frame = CGRectMake(0, 0, 300, 38);
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        _bg = [[UIImageView alloc] initWithFrame:self.bounds]; _bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; [self addSubview:_bg];
        _glyph = [[UIImageView alloc] initWithFrame:CGRectMake(10, 11, 16, 16)]; [self addSubview:_glyph];
        _text = [[UILabel alloc] initWithFrame:CGRectZero]; _text.backgroundColor = [UIColor clearColor]; _text.font = [UIFont systemFontOfSize:14]; [self addSubview:_text];
        _counts = [[UILabel alloc] initWithFrame:CGRectZero]; _counts.backgroundColor = [UIColor clearColor]; _counts.textAlignment = NSTextAlignmentRight; [self addSubview:_counts];
        _chev = [[UIImageView alloc] initWithFrame:CGRectZero]; [self addSubview:_chev];
        self.isAccessibilityElement = YES; self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityHint = CGXKitL(@"Opens the list of changed files");
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [self refresh];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_bg release]; [_glyph release]; [_chev release]; [_text release]; [_counts release]; [super dealloc]; }
- (CGFloat)heightForWidth:(CGFloat)width { (void)width; return 38; }
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width, 38); }

static UIImage *CGXStripImage(BOOL pressed, BOOL review) {
    BOOL dark = [CGXTheme isDark];
    NSString *key = [NSString stringWithFormat:@"cx-strip-%d%d%d", dark, pressed, review];
    return [CGXTheme imageForKey:key size:CGSizeMake(22, 38) capInsets:UIEdgeInsetsMake(10, 10, 10, 10) drawing:^(CGContextRef ctx, CGRect r) {
        CGRect box = CGRectMake(.5, .5, r.size.width - 1, r.size.height - 2);
        CGContextSetFillColorWithColor(ctx, (dark ? CGXHexA(0x000000, .4) : CGXHexA(0xffffff, .9)).CGColor);
        CGPathRef sh = CGXCreateRoundedRectPath(CGRectOffset(box, 0, 1), 9); CGContextAddPath(ctx, sh); CGContextFillPath(ctx); CGPathRelease(sh);
        CGPathRef p = CGXCreateRoundedRectPath(box, 9);
        CGContextSaveGState(ctx); CGContextAddPath(ctx, p); CGContextClip(ctx);
        unsigned t = pressed ? (dark ? 0x2c3d35 : 0xe2f1e9) : (dark ? 0x26352e : 0xffffff), b = pressed ? (dark ? 0x24342c : 0xd5e8de) : (dark ? 0x1d2a24 : 0xeef3f0);
        if (review) { t = pressed ? (dark ? 0x3a3218 : 0xf5df8e) : (dark ? 0x4a4020 : 0xfff8d8); b = pressed ? (dark ? 0x30290f : 0xedd47a) : (dark ? 0x3a3218 : 0xfbe9a6); }
        CGXDrawVerticalGradient(ctx, box, [NSArray arrayWithObjects:CGXHex(t), CGXHex(b), nil], nil);
        CGContextRestoreGState(ctx);
        CGContextAddPath(ctx, p); CGContextSetStrokeColorWithColor(ctx, CGXHex(review ? (dark ? 0x7a6420 : 0xd8b54a) : (dark ? 0x2c3d35 : 0xaebbb4)).CGColor); CGContextSetLineWidth(ctx, 1); CGContextStrokePath(ctx);
        CGPathRelease(p);
    }];
}

- (void)refresh {
    BOOL dark = [CGXTheme isDark];
    _bg.image = CGXStripImage(self.highlighted, _review);
    _glyph.image = _review ? [CGXGlyph imageNamed:@"edit" size:16 color:CGXHex(dark ? 0xf3d27a : 0x8a6a00)] : [CGXGlyph imageNamed:@"branch" size:16 color:CGXHex(dark ? 0x8fcfab : 0x3c6f57)];
    if (_review) {
        UIColor *ink = CGXHex(dark ? 0xf3e3a8 : 0x5a3a00);
        NSMutableAttributedString *r = [[[NSMutableAttributedString alloc] initWithString:CGXKitL(@"Review") attributes:[NSDictionary dictionaryWithObjectsAndKeys:[UIFont boldSystemFontOfSize:14], NSFontAttributeName, ink, NSForegroundColorAttributeName, nil]] autorelease];
        NSString *n = [NSString stringWithFormat:CGXKitL(@"comments: %lu"), (unsigned long)_reviewCount];
        [r appendAttributedString:[[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@" \u00b7 %@", n] attributes:[NSDictionary dictionaryWithObjectsAndKeys:[UIFont systemFontOfSize:14], NSFontAttributeName, ink, NSForegroundColorAttributeName, nil]] autorelease]];
        _text.attributedText = r; _counts.attributedText = nil;
        _chev.image = [CGXGlyph imageNamed:@"down" size:12 color:CGXHex(dark ? 0xc9b46a : 0x9a7a20)]; _chev.transform = CGAffineTransformMakeRotation(-M_PI_2);
        self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", CGXKitL(@"Review"), n]; self.accessibilityValue = nil;
        self.accessibilityHint = CGXKitL(@"Opens the diff with the review comments");
        [self setNeedsLayout];
        return;
    }
    self.accessibilityHint = CGXKitL(@"Opens the list of changed files");
    _chev.image = [CGXGlyph imageNamed:@"down" size:12 color:CGXHex(dark ? 0x8fa39a : 0x7c8c84)];
    _chev.transform = CGAffineTransformMakeRotation(-M_PI_2);
    NSMutableAttributedString *t = [[[NSMutableAttributedString alloc] initWithString:CGXKitL(@"Changes") attributes:[NSDictionary dictionaryWithObjectsAndKeys:[UIFont boldSystemFontOfSize:14], NSFontAttributeName, CGXHex(dark ? 0xcfe0d7 : 0x33453d), NSForegroundColorAttributeName, nil]] autorelease];
    [t appendAttributedString:[[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@" · %@", [NSString stringWithFormat:CGXKitL(@"files: %lu"), (unsigned long)_fileCount]] attributes:[NSDictionary dictionaryWithObjectsAndKeys:[UIFont systemFontOfSize:14], NSFontAttributeName, CGXHex(dark ? 0xcfe0d7 : 0x33453d), NSForegroundColorAttributeName, nil]] autorelease]];
    _text.attributedText = t;
    _counts.attributedText = CGXChangeCountsText(_added, _removed, 12);
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", CGXKitL(@"Changes"), [NSString stringWithFormat:CGXKitL(@"files: %lu"), (unsigned long)_fileCount]];
    self.accessibilityValue = CGXChangeCountsAccessibilityText(_added, _removed);
}
- (void)setFileCount:(NSUInteger)n { _fileCount = n; [self refresh]; }
- (void)setAdded:(NSInteger)a { _added = a; [self refresh]; }
- (void)setRemoved:(NSInteger)r { _removed = r; [self refresh]; }
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; _bg.image = CGXStripImage(h, _review); }
- (void)setReview:(BOOL)r { _review = r; [self refresh]; }
- (void)setReviewCount:(NSUInteger)n { _reviewCount = n; [self refresh]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    _glyph.frame = CGRectMake(11, 10, 16, 16);
    _chev.frame = CGRectMake(w - 22, 12, 12, 12);
    CGFloat cw = ceil([_counts.attributedText size].width);
    _counts.frame = CGRectMake(w - 28 - cw, 0, cw, 37);
    _text.frame = CGRectMake(34, 0, w - 34 - 28 - cw - 6, 37);
}
@end
