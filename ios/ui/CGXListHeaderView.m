#import "CGXListHeaderView.h"
#import "CGXTheme.h"

@interface CGXListHeaderView () { UIImageView *_bg; UILabel *_title, *_detail; }
@end

@implementation CGXListHeaderView
+ (CGFloat)height { return 23; }

- (id)initWithFrame:(CGRect)frame {
    if (CGRectIsEmpty(frame)) frame = CGRectMake(0, 0, 320, 23);
    if ((self = [super initWithFrame:frame])) {
        _bg = [[UIImageView alloc] initWithFrame:self.bounds]; _bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; [self addSubview:_bg];
        _title = [[UILabel alloc] initWithFrame:CGRectZero]; _detail = [[UILabel alloc] initWithFrame:CGRectZero];
        for (UILabel *l in [NSArray arrayWithObjects:_title, _detail, nil]) { l.backgroundColor = [UIColor clearColor]; l.font = [UIFont boldSystemFontOfSize:l == _title ? 17 : 14]; l.textColor = [UIColor whiteColor]; l.shadowOffset = CGSizeMake(0, 1); [self addSubview:l]; }
        _detail.textAlignment = NSTextAlignmentRight;
        _title.accessibilityTraits = UIAccessibilityTraitHeader;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [self refresh];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_bg release]; [_title release]; [_detail release]; [super dealloc]; }

- (NSString *)title { return _title.text; }
- (void)setTitle:(NSString *)t { _title.text = t; [self setNeedsLayout]; }
- (NSString *)detail { return _detail.text; }
- (void)setDetail:(NSString *)d { _detail.text = d; _detail.hidden = !d.length; [self setNeedsLayout]; }

- (void)refresh {
    BOOL dark = [CGXTheme isDark];
    _bg.image = [CGXTheme imageForKey:[NSString stringWithFormat:@"rc-list-head-%d", dark] size:CGSizeMake(4, 23) capInsets:UIEdgeInsetsMake(2, 1, 2, 1) drawing:^(CGContextRef ctx, CGRect r) {
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        UIColor *top = CGXHex(dark ? 0x31463b : 0x98ada2), *bottom = CGXHex(dark ? 0x22322a : 0xb8c6be);
        CGColorRef cols[2] = { top.CGColor, bottom.CGColor };
        CFArrayRef arr = CFArrayCreate(NULL, (const void **)cols, 2, &kCFTypeArrayCallBacks);
        CGGradientRef g = CGGradientCreateWithColors(cs, arr, NULL);
        CGContextDrawLinearGradient(ctx, g, CGPointMake(0, 0), CGPointMake(0, r.size.height), 0);
        CGGradientRelease(g); CFRelease(arr); CGColorSpaceRelease(cs);
        CGContextSetFillColorWithColor(ctx, CGXHex(dark ? 0x3f5a4c : 0x82998d).CGColor); CGContextFillRect(ctx, CGRectMake(0, 0, r.size.width, 1));
        CGContextSetFillColorWithColor(ctx, CGXHex(dark ? 0x1a2620 : 0xa3b3aa).CGColor); CGContextFillRect(ctx, CGRectMake(0, r.size.height - 1, r.size.width, 1));
    }];
    _title.shadowColor = _detail.shadowColor = CGXHex(dark ? 0x0d1612 : 0x5f7468);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, dw = _detail.hidden ? 0 : MIN(120, [_detail sizeThatFits:CGSizeMake(120, h)].width);
    _detail.frame = CGRectMake(w - 12 - dw, 0, dw, h - 1);
    _title.frame = CGRectMake(12, 0, w - 24 - dw - (dw ? 8 : 0), h - 1);
}
@end
