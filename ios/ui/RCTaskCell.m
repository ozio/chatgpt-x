#import "RCTaskCell.h"
#import "RCTheme.h"
#import "RCLampView.h"

static UIFont *RCTaskTitleFont(void) { return [UIFont boldSystemFontOfSize:17]; }
static UIFont *RCTaskLineFont(void) { return [UIFont systemFontOfSize:14]; }

@interface RCTaskCell () { UILabel *_titleL, *_timeL, *_projectL, *_summaryL, *_countsL; RCLampView *_lamp; UIView *_selected; }
@end

@implementation RCTaskCell
@synthesize added = _added, removed = _removed, state = _state, archived = _archived;

+ (NSString *)reuseIdentifier { return @"RCTaskCell"; }
// `w` is the table width: the disclosure accessory takes 33 pt, text starts at 26 and ends 6 pt early.
+ (CGFloat)summaryWidth:(CGFloat)w { return w - 33 - 26 - 6; }
+ (CGFloat)heightForSummary:(NSString *)summary width:(CGFloat)width {
    CGFloat lh = ceil(RCTaskLineFont().lineHeight);
    CGFloat sh = summary.length ? MIN(lh * 2, RCMeasureText(summary, RCTaskLineFont(), [self summaryWidth:width]).height) : 0;
    return ceil(8 + ceil(RCTaskTitleFont().lineHeight) + 1 + lh + (sh ? 1 + sh : 0) + 9);
}

- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuse {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuse])) {
        _titleL = [[UILabel alloc] initWithFrame:CGRectZero]; _titleL.font = RCTaskTitleFont();
        _timeL = [[UILabel alloc] initWithFrame:CGRectZero]; _timeL.font = [UIFont systemFontOfSize:14]; _timeL.textAlignment = NSTextAlignmentRight;
        _projectL = [[UILabel alloc] initWithFrame:CGRectZero]; _projectL.font = RCTaskLineFont();
        _countsL = [[UILabel alloc] initWithFrame:CGRectZero]; _countsL.font = [UIFont boldSystemFontOfSize:13]; _countsL.textAlignment = NSTextAlignmentRight;
        _summaryL = [[UILabel alloc] initWithFrame:CGRectZero]; _summaryL.font = RCTaskLineFont(); _summaryL.numberOfLines = 2; _summaryL.lineBreakMode = NSLineBreakByTruncatingTail;
        for (UILabel *l in [NSArray arrayWithObjects:_titleL, _timeL, _projectL, _countsL, _summaryL, nil]) { l.backgroundColor = [UIColor clearColor]; [self.contentView addSubview:l]; }
        _titleL.lineBreakMode = _projectL.lineBreakMode = NSLineBreakByTruncatingTail;
        _lamp = [[RCLampView alloc] initWithDiameter:9]; [self.contentView addSubview:_lamp];
        _selected = [[UIView alloc] initWithFrame:CGRectZero]; self.selectedBackgroundView = _selected;
        self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        _added = _removed = -1;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:RCThemeAppearanceDidChangeNotification object:nil];
        [self refresh];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; [_titleL release]; [_timeL release]; [_projectL release]; [_countsL release]; [_summaryL release]; [_lamp release]; [_selected release]; [super dealloc]; }

- (NSString *)taskTitle { return _titleL.text; }
- (void)setTaskTitle:(NSString *)t { if ([t isEqual:_titleL.text]) return; _titleL.text = RCDisplayText(t); [self refreshLabel]; }
- (NSString *)time { return _timeL.text; }
- (void)setTime:(NSString *)t { _timeL.text = t; [self setNeedsLayout]; [self refreshLabel]; }
- (NSString *)project { return _projectL.text; }
- (void)setProject:(NSString *)p { _projectL.text = RCDisplayText(p); [self refreshLabel]; }
- (NSString *)summary { return _summaryL.text; }
- (void)setSummary:(NSString *)s { if ([s isEqual:_summaryL.text]) return; RCLabelSetText(_summaryL, s.length ? RCDisplayText(s) : nil); [self setNeedsLayout]; [self refreshLabel]; }
- (void)setAdded:(NSInteger)a { _added = a; [self refresh]; }
- (void)setRemoved:(NSInteger)r { _removed = r; [self refresh]; }
- (void)setState:(RCTaskState)s { _state = s; [self refresh]; }
- (void)setArchived:(BOOL)a { _archived = a; [self refresh]; }

- (void)refresh {
    BOOL dark = [RCTheme isDark];
    self.backgroundColor = self.contentView.backgroundColor = dark ? [RCTheme cardColor] : [UIColor whiteColor];
    _selected.backgroundColor = RCHex(dark ? 0x24533c : 0xcfe8da);
    UIColor *ink = [RCTheme answerTextColor], *grey = [RCTheme answerSecondaryColor];
    _titleL.textColor = _projectL.textColor = ink;
    _timeL.textColor = _state == RCTaskAttention ? [RCTheme attentionInkColor] : grey;
    _summaryL.textColor = _state == RCTaskAttention ? [RCTheme attentionInkColor] : _state == RCTaskFailed ? (dark ? RCHex(0xff8a7a) : [RCTheme errorInkColor]) : grey;
    _lamp.hidden = _state == RCTaskIdle;
    _lamp.state = _state == RCTaskAttention ? RCLampInfo : _state == RCTaskRunning ? RCLampBusy : RCLampError;
    NSMutableAttributedString *c = [[[NSMutableAttributedString alloc] init] autorelease];
    if (_added >= 0) [c appendAttributedString:[[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"+%ld", (long)_added] attributes:[NSDictionary dictionaryWithObject:RCHex(dark ? 0x6fd59c : 0x1f8a57) forKey:NSForegroundColorAttributeName]] autorelease]];
    if (_removed >= 0) [c appendAttributedString:[[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"%@−%ld", c.length ? @" " : @"", (long)_removed] attributes:[NSDictionary dictionaryWithObject:RCHex(dark ? 0xff8a7a : 0xb3261e) forKey:NSForegroundColorAttributeName]] autorelease]];
    [c addAttribute:NSFontAttributeName value:_countsL.font range:NSMakeRange(0, c.length)];
    _countsL.attributedText = c; _countsL.hidden = !c.length;
    self.contentView.alpha = _archived ? .55 : 1;
    [self setNeedsLayout]; [self refreshLabel];
}
- (void)refreshLabel {
    NSString *state = _state == RCTaskAttention ? RCL(@"waits for you") : _state == RCTaskRunning ? RCL(@"running") : _state == RCTaskFailed ? RCL(@"failed") : nil;
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *p in [NSArray arrayWithObjects:(_titleL.text ? _titleL.text : @""), (state ? state : @""), (_projectL.text ? _projectL.text : @""), (_summaryL.text ? _summaryL.text : @""), (_countsL.hidden ? @"" : [NSString stringWithFormat:RCL(@"%ld lines added, %ld removed"), (long)MAX(0, _added), (long)MAX(0, _removed)]), (_timeL.text ? _timeL.text : @""), nil]) if (p.length) [parts addObject:p];
    self.accessibilityLabel = [parts componentsJoinedByString:@", "];
}
- (BOOL)isAccessibilityElement { return YES; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width, y = 8, th = ceil(RCTaskTitleFont().lineHeight), lh = ceil(RCTaskLineFont().lineHeight);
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
    CGFloat sw = MIN(w - 26 - 6, [RCTaskCell summaryWidth:self.bounds.size.width]), sh = _summaryL.text.length ? MIN(lh * 2, RCMeasureText(_summaryL.text, _summaryL.font, sw).height) : 0;
    _summaryL.frame = CGRectMake(26, y, sw, sh);
}
@end
