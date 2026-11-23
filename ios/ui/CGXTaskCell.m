#import "CGXTaskCell.h"
#import "CGXTheme.h"
#import "CGXLampView.h"

static UIFont *CGXTaskTitleFont(void) { return [UIFont boldSystemFontOfSize:17]; }
static UIFont *CGXTaskLineFont(void) { return [UIFont systemFontOfSize:14]; }

@interface CGXTaskCell () { UILabel *_titleL, *_timeL, *_projectL, *_summaryL, *_countsL; CGXLampView *_lamp; UIView *_selected; }
@end

@implementation CGXTaskCell
@synthesize added = _added, removed = _removed, state = _state, archived = _archived;

+ (NSString *)reuseIdentifier { return @"CGXTaskCell"; }
// `w` is the table width: the disclosure accessory takes 33 pt, text starts at 26 and ends 6 pt early.
+ (CGFloat)summaryWidth:(CGFloat)w { return w - 33 - 26 - 6; }
+ (CGFloat)heightForSummary:(NSString *)summary width:(CGFloat)width {
    CGFloat lh = ceil(CGXTaskLineFont().lineHeight);
    CGFloat sh = summary.length ? MIN(lh * 2, CGXMeasureText(summary, CGXTaskLineFont(), [self summaryWidth:width]).height) : 0;
    return ceil(8 + ceil(CGXTaskTitleFont().lineHeight) + 1 + lh + (sh ? 1 + sh : 0) + 9);
}

- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuse {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuse])) {
        _titleL = [[UILabel alloc] initWithFrame:CGRectZero]; _titleL.font = CGXTaskTitleFont();
        _timeL = [[UILabel alloc] initWithFrame:CGRectZero]; _timeL.font = [UIFont systemFontOfSize:14]; _timeL.textAlignment = NSTextAlignmentRight;
        _projectL = [[UILabel alloc] initWithFrame:CGRectZero]; _projectL.font = CGXTaskLineFont();
        _countsL = [[UILabel alloc] initWithFrame:CGRectZero]; _countsL.font = [UIFont boldSystemFontOfSize:13]; _countsL.textAlignment = NSTextAlignmentRight;
        _summaryL = [[UILabel alloc] initWithFrame:CGRectZero]; _summaryL.font = CGXTaskLineFont(); _summaryL.numberOfLines = 2; _summaryL.lineBreakMode = NSLineBreakByTruncatingTail;
        for (UILabel *l in [NSArray arrayWithObjects:_titleL, _timeL, _projectL, _countsL, _summaryL, nil]) { l.backgroundColor = [UIColor clearColor]; [self.contentView addSubview:l]; }
        _titleL.lineBreakMode = _projectL.lineBreakMode = NSLineBreakByTruncatingTail;
        _lamp = [[CGXLampView alloc] initWithDiameter:9]; [self.contentView addSubview:_lamp];
        _selected = [[UIView alloc] initWithFrame:CGRectZero]; self.selectedBackgroundView = _selected;
        self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        _added = _removed = -1;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:CGXThemeAppearanceDidChangeNotification object:nil];
        [self refresh];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_titleL release]; [_timeL release]; [_projectL release]; [_countsL release]; [_summaryL release]; [_lamp release]; [_selected release]; [super dealloc]; }

- (NSString *)taskTitle { return _titleL.text; }
- (void)setTaskTitle:(NSString *)t { if ([t isEqual:_titleL.text]) return; _titleL.text = CGXDisplayText(t); [self refreshLabel]; }
- (NSString *)time { return _timeL.text; }
- (void)setTime:(NSString *)t { _timeL.text = t; [self setNeedsLayout]; [self refreshLabel]; }
- (NSString *)project { return _projectL.text; }
- (void)setProject:(NSString *)p { _projectL.text = CGXDisplayText(p); [self refreshLabel]; }
- (NSString *)summary { return _summaryL.text; }
- (void)setSummary:(NSString *)s { if ([s isEqual:_summaryL.text]) return; CGXLabelSetText(_summaryL, s.length ? CGXDisplayText(s) : nil); [self setNeedsLayout]; [self refreshLabel]; }
- (void)setAdded:(NSInteger)a { _added = a; [self refresh]; }
- (void)setRemoved:(NSInteger)r { _removed = r; [self refresh]; }
- (void)setState:(CGXTaskState)s { _state = s; [self refresh]; }
- (void)setArchived:(BOOL)a { _archived = a; [self refresh]; }

- (void)refresh {
    BOOL dark = [CGXTheme isDark];
    self.backgroundColor = self.contentView.backgroundColor = dark ? [CGXTheme cardColor] : [UIColor whiteColor];
    _selected.backgroundColor = CGXHex(dark ? 0x24533c : 0xcfe8da);
    UIColor *ink = [CGXTheme answerTextColor], *grey = [CGXTheme answerSecondaryColor];
    _titleL.textColor = _projectL.textColor = ink;
    _timeL.textColor = _state == CGXTaskAttention ? [CGXTheme attentionInkColor] : grey;
    _summaryL.textColor = _state == CGXTaskAttention ? [CGXTheme attentionInkColor] : _state == CGXTaskFailed ? (dark ? CGXHex(0xff8a7a) : [CGXTheme errorInkColor]) : grey;
    _lamp.hidden = _state == CGXTaskIdle;
    _lamp.state = _state == CGXTaskAttention ? CGXLampInfo : _state == CGXTaskRunning ? CGXLampBusy : CGXLampError;
    NSMutableAttributedString *c = [[[NSMutableAttributedString alloc] init] autorelease];
    if (_added >= 0) [c appendAttributedString:[[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"+%ld", (long)_added] attributes:[NSDictionary dictionaryWithObject:CGXHex(dark ? 0x6fd59c : 0x1f8a57) forKey:NSForegroundColorAttributeName]] autorelease]];
    if (_removed >= 0) [c appendAttributedString:[[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"%@−%ld", c.length ? @" " : @"", (long)_removed] attributes:[NSDictionary dictionaryWithObject:CGXHex(dark ? 0xff8a7a : 0xb3261e) forKey:NSForegroundColorAttributeName]] autorelease]];
    [c addAttribute:NSFontAttributeName value:_countsL.font range:NSMakeRange(0, c.length)];
    _countsL.attributedText = c; _countsL.hidden = !c.length;
    self.contentView.alpha = _archived ? .55 : 1;
    [self setNeedsLayout]; [self refreshLabel];
}
- (void)refreshLabel {
    NSString *state = _state == CGXTaskAttention ? CGXKitL(@"waits for you") : _state == CGXTaskRunning ? CGXKitL(@"running") : _state == CGXTaskFailed ? CGXKitL(@"failed") : nil;
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *p in [NSArray arrayWithObjects:(_titleL.text ? _titleL.text : @""), (state ? state : @""), (_projectL.text ? _projectL.text : @""), (_summaryL.text ? _summaryL.text : @""), (_countsL.hidden ? @"" : [NSString stringWithFormat:CGXKitL(@"%ld lines added, %ld removed"), (long)MAX(0, _added), (long)MAX(0, _removed)]), (_timeL.text ? _timeL.text : @""), nil]) if (p.length) [parts addObject:p];
    self.accessibilityLabel = [parts componentsJoinedByString:@", "];
}
- (BOOL)isAccessibilityElement { return YES; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, y = 8, th = ceil(CGXTaskTitleFont().lineHeight), lh = ceil(CGXTaskLineFont().lineHeight);
    CGFloat tw = MIN(90, ceil([_timeL sizeThatFits:CGSizeMake(90, th)].width));
    _lamp.center = CGPointMake(13, y + th / 2 + 1);
    _timeL.frame = CGRectMake(w - 6 - tw, y + 1, tw, th);
    _titleL.frame = CGRectMake(26, y, w - 26 - 6 - tw - 6, th);
    y += th + 1;
    CGFloat cw = _countsL.hidden ? 0 : MIN(110, ceil([_countsL sizeThatFits:CGSizeMake(110, lh)].width));
    _countsL.frame = CGRectMake(w - 6 - cw, y, cw, lh);
    _projectL.frame = CGRectMake(26, y, w - 26 - 6 - cw - (cw ? 6 : 0), lh);
    y += lh + 1;
    // The same width as +heightForSummary:width: so the row height and the wrap agree.
    CGFloat sw = MIN(w - 26 - 6, [CGXTaskCell summaryWidth:self.bounds.size.width]), sh = _summaryL.text.length ? MIN(lh * 2, CGXMeasureText(_summaryL.text, _summaryL.font, sw).height) : 0;
    _summaryL.frame = CGRectMake(26, y, sw, sh);
}
@end
