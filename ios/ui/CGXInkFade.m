#import "CGXInkFade.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link

static const NSTimeInterval CGXInkDuration = .35;
// How far below its place a piece starts, as a share of the line height.
static const CGFloat CGXInkRise = .3f;

@interface CGXInkBatch : NSObject { @public NSUInteger start; NSTimeInterval time; UIView *view; BOOL stale; } @end
@implementation CGXInkBatch
- (void)dealloc { [view removeFromSuperview]; [view release]; [super dealloc]; }
@end

@interface CGXInkFade () {
    NSString *_shown;
    NSMutableArray *_batches;  // CGXInkBatch, ascending start
    NSMutableArray *_settled;  // layers of pieces that settled, removed with the next -showInLabel:host:
    NSAttributedString *_text; // the text last given to -hide:, with its real colours
    UILabel *_scratch;         // renders a piece the way the label does
}
@end

@implementation CGXInkFade
- (id)init { if ((self = [super init])) { _batches = [[NSMutableArray alloc] init]; _settled = [[NSMutableArray alloc] init]; } return self; }
- (void)dealloc {
    for (UIView *v in _settled) [v removeFromSuperview];
    [_shown release]; [_batches release]; [_settled release]; [_text release]; [_scratch release];
    [super dealloc];
}

static NSTimeInterval CGXInkNow(void) { return [NSDate timeIntervalSinceReferenceDate]; }

- (void)retire:(CGXInkBatch *)b { if (b->view) { [_settled addObject:b->view]; [b->view release]; b->view = nil; } }

- (void)prune {
    NSTimeInterval now = CGXInkNow();
    while (_batches.count && now - ((CGXInkBatch *)[_batches objectAtIndex:0])->time >= CGXInkDuration) {
        [self retire:[_batches objectAtIndex:0]];
        [_batches removeObjectAtIndex:0];
    }
}

- (void)noteText:(NSString *)text {
    text = text ? text : @"";
    if ([text isEqualToString:_shown]) return;
    // Markdown can restyle the end of what was shown (a closing "**"), so the new
    // piece starts where the two texts stop agreeing, not at the old length.
    NSUInteger common = 0, n = MIN(text.length, _shown.length);
    while (common < n && [text characterAtIndex:common] == [_shown characterAtIndex:common]) common++;
    while (_batches.count && ((CGXInkBatch *)[_batches lastObject])->start >= common) {
        CGXInkBatch *b = [_batches lastObject];
        [b->view removeFromSuperview]; // its text is gone or changed: no settling, it just goes
        [_batches removeLastObject];
    }
    // A word that grows can wrap to the next line and take the piece before it along:
    // that piece is drawn again where it now is.
    NSRange space = [_shown rangeOfCharacterFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet] options:NSBackwardsSearch range:NSMakeRange(0, MIN(common, _shown.length))];
    NSUInteger word = space.location == NSNotFound ? 0 : space.location + 1; // where the last word of what stays begins
    if (common < _shown.length || word < common)
        for (NSUInteger i = 0; i < _batches.count; i++) if ([self endOf:i] > word) ((CGXInkBatch *)[_batches objectAtIndex:i])->stale = YES;
    if (text.length > common) {
        CGXInkBatch *b = [[[CGXInkBatch alloc] init] autorelease];
        b->start = common; b->time = CGXInkNow();
        [_batches addObject:b];
    }
    [_shown release]; _shown = [text copy];
    [self prune];
}

- (void)reset {
    for (CGXInkBatch *b in _batches) [b->view removeFromSuperview];
    for (UIView *v in _settled) [v removeFromSuperview];
    [_batches removeAllObjects]; [_settled removeAllObjects];
    [_shown release]; _shown = nil;
    [_text release]; _text = nil;
}
- (BOOL)isFading { [self prune]; return _batches.count > 0; }

- (NSUInteger)signature {
    [self prune];
    NSUInteger h = _shown.length * 31 + _batches.count;
    for (CGXInkBatch *b in _batches) h = h * 131 + b->start * 17;
    return h;
}

- (NSUInteger)endOf:(NSUInteger)i { return i + 1 < _batches.count ? ((CGXInkBatch *)[_batches objectAtIndex:i + 1])->start : _shown.length; }

- (NSAttributedString *)hide:(NSAttributedString *)text {
    [self prune];
    [_text release]; _text = [text copy];
    if (!_batches.count || !text.length) return text;
    NSMutableAttributedString *s = [[text mutableCopy] autorelease];
    UIColor *clear = [UIColor clearColor];
    for (NSUInteger i = 0; i < _batches.count; i++) {
        NSUInteger from = ((CGXInkBatch *)[_batches objectAtIndex:i])->start, to = MIN([self endOf:i], s.length);
        if (from < to) [s addAttribute:NSForegroundColorAttributeName value:clear range:NSMakeRange(from, to - from)];
    }
    return s;
}

static CGFloat CGXInkEase(CGFloat t) { t = t < 0 ? 0 : (t > 1 ? 1 : t); return 1 - (1 - t) * (1 - t); }

// The label's last lines with only [from, to) visible, as the label draws them.
- (UIImage *)piece:(NSAttributedString *)text from:(NSUInteger)from to:(NSUInteger)to label:(UILabel *)label top:(CGFloat *)top lineHeight:(CGFloat *)lineHeight {
    NSMutableAttributedString *s = [[text mutableCopy] autorelease];
    if (to > s.length || from >= to) return nil;
    NSRange all = NSMakeRange(0, s.length);
    [s removeAttribute:NSBackgroundColorAttributeName range:all];
    if (from > 0) [s addAttribute:NSForegroundColorAttributeName value:[UIColor clearColor] range:NSMakeRange(0, from)];
    if (to < s.length) [s addAttribute:NSForegroundColorAttributeName value:[UIColor clearColor] range:NSMakeRange(to, s.length - to)];
    CGRect bounds = label.bounds;
    UIFont *font = [text attribute:NSFontAttributeName atIndex:from effectiveRange:NULL] ?: label.font;
    NSParagraphStyle *ps = [text attribute:NSParagraphStyleAttributeName atIndex:from effectiveRange:NULL];
    CGFloat lh = ps.maximumLineHeight > 0 ? ps.maximumLineHeight : font.lineHeight;
    // A piece arrives at the end of the text: render only the lines it can reach (an
    // overestimate: narrow characters), not the whole label.
    CGFloat perLine = MAX(8, floor(bounds.size.width / MAX(4, font.pointSize * .62f)));
    CGFloat lines = 2 + ceil((to - from) / perLine);
    CGFloat y = from == 0 ? 0 : MAX(0, floor(bounds.size.height - lines * lh - 2));
    CGSize size = CGSizeMake(bounds.size.width, ceil(bounds.size.height - y + 2));
    if (size.width < 1 || size.height < 1) return nil;
    if (!_scratch) { _scratch = [[UILabel alloc] initWithFrame:CGRectZero]; _scratch.backgroundColor = [UIColor clearColor]; _scratch.opaque = NO; }
    // Alignment comes with the text's paragraph style; a label with attributed text reports
    // NSTextAlignmentNatural, which -setTextAlignment: rejects on iOS 6.
    if (label.font) _scratch.font = label.font;
    _scratch.lineBreakMode = label.lineBreakMode;
    _scratch.numberOfLines = label.numberOfLines; _scratch.frame = bounds; _scratch.attributedText = s;
    UIGraphicsBeginImageContextWithOptions(size, NO, 0);
    CGContextTranslateCTM(UIGraphicsGetCurrentContext(), 0, -y);
    [_scratch.layer renderInContext:UIGraphicsGetCurrentContext()];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    _scratch.attributedText = nil;
    *top = y; *lineHeight = lh;
    return image;
}

- (void)showInLabel:(UILabel *)label host:(UIView *)host { [self showInLabel:label textOffset:0 host:host]; }
- (void)showInLabel:(UILabel *)label textOffset:(NSUInteger)offset host:(UIView *)host {
    for (UIView *v in _settled) [v removeFromSuperview];
    [_settled removeAllObjects];
    [self prune];
    if (!_batches.count || offset >= _text.length || !label || !host || !label.window || label.bounds.size.width < 1 || ![label isDescendantOfView:host]) return;
    NSAttributedString *text = offset ? [_text attributedSubstringFromRange:NSMakeRange(offset, _text.length - offset)] : _text;
    NSTimeInterval now = CGXInkNow();
    CGRect inHost = [label convertRect:label.bounds toView:host];
    for (NSUInteger i = 0; i < _batches.count; i++) {
        CGXInkBatch *b = [_batches objectAtIndex:i];
        if (b->view && !b->stale) continue;
        [b->view removeFromSuperview]; [b->view release]; b->view = nil; b->stale = NO;
        CGFloat p = (CGFloat)((now - b->time) / CGXInkDuration);
        if (p >= .95f) continue; // it settles with the next tick
        CGFloat top = 0, lh = 0;
        NSUInteger from = MAX(b->start, offset) - offset, to = MIN([self endOf:i], _text.length);
        UIImage *piece = to > offset ? [self piece:text from:from to:to - offset label:label top:&top lineHeight:&lh] : nil;
        if (!piece) continue;
        UIView *holder = [[UIView alloc] initWithFrame:CGRectMake(inHost.origin.x, inHost.origin.y + top, piece.size.width, piece.size.height)];
        holder.userInteractionEnabled = NO; holder.backgroundColor = [UIColor clearColor];
        UIImageView *iv = [[[UIImageView alloc] initWithImage:piece] autorelease];
        iv.frame = holder.bounds;
        [holder addSubview:iv];
        [host addSubview:holder];
        b->view = holder;
        CGFloat e = CGXInkEase(p), rise = round(lh * CGXInkRise);
        iv.alpha = e; iv.transform = CGAffineTransformMakeTranslation(0, rise * (1 - e));
        [UIView animateWithDuration:CGXInkDuration * (1 - p) delay:0 options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ iv.alpha = 1; iv.transform = CGAffineTransformIdentity; } completion:nil];
    }
}
@end
