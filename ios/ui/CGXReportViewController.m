#import "CGXReportViewController.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import "CGXButton.h"
#import "CGXMarkdownView.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages)

@interface CGXReportViewController () {
    UIScrollView *_scroll;
    UIImageView *_tile;
    UILabel *_titleLabel, *_metaLabel, *_sourcesHead;
    UIView *_card, *_sourcesCard;
    CGXMarkdownView *_body;
    NSMutableArray *_rows;
    CGXButton *_pdf, *_share;
}
@end

@implementation CGXReportViewController
@synthesize reportTitle = _reportTitle, meta = _meta, markdown = _markdown, sources = _sources, savePDFAvailable = _savePDFAvailable, shareAvailable = _shareAvailable, delegate = _delegate, scrollView = _scroll;

- (id)initWithTitle:(NSString *)title markdown:(NSString *)markdown {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _reportTitle = [title copy];
        _markdown = [markdown copy];
        _rows = [[NSMutableArray alloc] init];
        _savePDFAvailable = _shareAvailable = YES;
        self.title = CGXKitL(@"Report");
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(themeChanged) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [nc addObserver:self selector:@selector(themeChanged) name:CGXThemeTextSizeDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_scroll release]; [_tile release]; [_titleLabel release]; [_metaLabel release]; [_sourcesHead release]; [_card release]; [_sourcesCard release];
    [_body release]; [_rows release]; [_pdf release]; [_share release];
    [_reportTitle release]; [_meta release]; [_markdown release]; [_sources release];
    [super dealloc];
}

static UILabel *CGXRepLabel(UIFont *f) { UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero]; l.backgroundColor = [UIColor clearColor]; l.font = f; return l; }

- (void)loadView {
    _scroll = [[UIScrollView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame];
    _scroll.alwaysBounceVertical = YES;
    self.view = _scroll;
    _card = [[UIView alloc] initWithFrame:CGRectZero];
    _card.layer.cornerRadius = 9; _card.layer.borderWidth = 1;
    [_scroll addSubview:_card];
    _tile = [[UIImageView alloc] initWithImage:[CGXGlyph tileNamed:@"research" color:CGXTileOrange size:40]];
    [_card addSubview:_tile];
    _titleLabel = CGXRepLabel([UIFont boldSystemFontOfSize:19]);
    _titleLabel.accessibilityTraits = UIAccessibilityTraitHeader;
    _metaLabel = CGXRepLabel([UIFont systemFontOfSize:13]);
    [_card addSubview:_titleLabel]; [_card addSubview:_metaLabel];
    _body = [[CGXMarkdownView alloc] initWithFrame:CGRectZero];
    [_card addSubview:_body];
    _sourcesHead = CGXRepLabel([UIFont boldSystemFontOfSize:16]);
    _sourcesHead.accessibilityTraits = UIAccessibilityTraitHeader;
    [_scroll addSubview:_sourcesHead];
    _sourcesCard = [[UIView alloc] initWithFrame:CGRectZero];
    _sourcesCard.layer.cornerRadius = 9; _sourcesCard.layer.borderWidth = 1;
    [_scroll addSubview:_sourcesCard];
    _pdf = [[CGXButton buttonWithStyle:CGXButtonStylePillGo title:CGXKitL(@"Save PDF")] retain];
    [_pdf addTarget:self action:@selector(pdfTapped) forControlEvents:UIControlEventTouchUpInside];
    _share = [[CGXButton buttonWithStyle:CGXButtonStylePill title:CGXKitL(@"Share")] retain];
    [_share addTarget:self action:@selector(shareTapped) forControlEvents:UIControlEventTouchUpInside];
    [_scroll addSubview:_pdf]; [_scroll addSubview:_share];
    [self themeChanged];
}

- (void)themeChanged {
    if (![self isViewLoaded]) return;
    _scroll.backgroundColor = [CGXTheme contentBackgroundColor];
    for (UIView *c in [NSArray arrayWithObjects:_card, _sourcesCard, nil]) { c.backgroundColor = [CGXTheme cardColor]; c.layer.borderColor = [CGXTheme cardStrokeColor].CGColor; }
    _titleLabel.textColor = [CGXTheme answerTextColor];
    _metaLabel.textColor = [CGXTheme answerSecondaryColor];
    _sourcesHead.textColor = [CGXTheme engravedTextColor];
    _sourcesHead.shadowColor = [CGXTheme engravedShadowColor]; _sourcesHead.shadowOffset = [CGXTheme engravedShadowOffset];
    [_body reload];
    [self refresh];
}

- (void)refresh {
    if (![self isViewLoaded]) return;
    CGXLabelSetText(_titleLabel, CGXDisplayText(_reportTitle));
    CGXLabelSetText(_metaLabel, _meta);
    if (![_body.markdown isEqualToString:_markdown]) _body.markdown = _markdown;
    for (UIView *r in _rows) [r removeFromSuperview];
    [_rows removeAllObjects];
    for (NSUInteger i = 0; i < _sources.count; i++) {
        CGXSourceRowView *r = [[[CGXSourceRowView alloc] initWithSource:[_sources objectAtIndex:i] number:i + 1] autorelease];
        [r addTarget:self action:@selector(sourceTapped:) forControlEvents:UIControlEventTouchUpInside];
        r.tag = (NSInteger)i;
        [_sourcesCard addSubview:r];
        [_rows addObject:r];
    }
    _sourcesHead.text = _sources.count ? CGXSourcesCountTitle(_sources.count) : nil;
    _sourcesHead.hidden = _sourcesCard.hidden = !_sources.count;
    _pdf.hidden = !_savePDFAvailable;
    _share.hidden = !_shareAvailable;
    [self.view setNeedsLayout];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width, cw = w - 18, y = 10;
    CGFloat inner = cw - 24;
    CGFloat th = CGXMeasureText(_titleLabel.text, _titleLabel.font, inner - 50).height;
    CGFloat mh = CGXMeasureText(_metaLabel.text, _metaLabel.font, inner - 50).height;
    _tile.frame = CGRectMake(12, 12, 40, 40);
    _titleLabel.frame = CGRectMake(62, 12, inner - 50, th);
    _metaLabel.frame = CGRectMake(62, 12 + th + 2, inner - 50, mh);
    CGFloat top = MAX(12 + 40, 12 + th + 2 + mh) + 12;
    CGFloat bh = [_body heightForWidth:inner];
    _body.frame = CGRectMake(12, top, inner, bh);
    _card.frame = CGRectMake(9, y, cw, top + bh + 12);
    y += _card.frame.size.height + 12;
    CGFloat px = 9;
    for (CGXButton *b in [NSArray arrayWithObjects:_pdf, _share, nil]) { if (b.hidden) continue; CGRect f = b.frame; f.origin = CGPointMake(px, y); b.frame = f; px += f.size.width + 8; }
    if (!_pdf.hidden || !_share.hidden) y += 26 + 14;
    if (!_sourcesHead.hidden) {
        _sourcesHead.frame = CGRectMake(20, y, w - 40, 22); y += 28;
        CGFloat ry = 6;
        for (CGXSourceRowView *r in _rows) { CGFloat rh = [r heightForWidth:inner]; r.frame = CGRectMake(12, ry, inner, rh); ry += rh + 2; }
        _sourcesCard.frame = CGRectMake(9, y, cw, ry + 4);
        y += ry + 4 + 12;
    }
    _scroll.contentSize = CGSizeMake(w, y + 10);
}

#define CGX_SETTER(name, ivar) - (void)name:(NSString *)v { [ivar release]; ivar = [v copy]; [self refresh]; }
CGX_SETTER(setReportTitle, _reportTitle)
CGX_SETTER(setMeta, _meta)
CGX_SETTER(setMarkdown, _markdown)
#undef CGX_SETTER
- (void)setSources:(NSArray *)s { [_sources release]; _sources = [s copy]; [self refresh]; }
- (void)setSavePDFAvailable:(BOOL)v { _savePDFAvailable = v; [self refresh]; }
- (void)setShareAvailable:(BOOL)v { _shareAvailable = v; [self refresh]; }

- (void)sourceTapped:(CGXSourceRowView *)r { if ([_delegate respondsToSelector:@selector(report:didSelectSource:)]) [_delegate report:self didSelectSource:r.source]; }
- (void)pdfTapped { if ([_delegate respondsToSelector:@selector(reportDidTapSavePDF:)]) [_delegate reportDidTapSavePDF:self]; }
- (void)shareTapped { if ([_delegate respondsToSelector:@selector(reportDidTapShare:)]) [_delegate reportDidTapShare:self]; }
@end
