#import "CGXInkFade.h"
#import <UIKit/UIKit.h>

static const NSTimeInterval CGXInkDuration = .35;
// Few alpha steps: the eye can't tell more over 0.35 s, and each step is a full relayout and
// redraw of the label's text on an iPhone 5.
static const CGFloat CGXInkLevels = 8;

@interface CGXInkFade () {
    NSString *_shown;
    NSMutableArray *_batches; // [start index, start time], ascending
}
@end

@implementation CGXInkFade
- (id)init { if ((self = [super init])) _batches = [[NSMutableArray alloc] init]; return self; }
- (void)dealloc { [_shown release]; [_batches release]; [super dealloc]; }

static NSTimeInterval CGXInkNow(void) { return [NSDate timeIntervalSinceReferenceDate]; }

- (void)prune {
    NSTimeInterval now = CGXInkNow();
    while (_batches.count && now - [[[_batches objectAtIndex:0] objectAtIndex:1] doubleValue] >= CGXInkDuration) [_batches removeObjectAtIndex:0];
}

- (void)noteText:(NSString *)text {
    text = text ? text : @"";
    if ([text isEqualToString:_shown]) return;
    // Markdown can restyle the end of what was shown (a closing "**"), so the new
    // piece starts where the two texts stop agreeing, not at the old length.
    NSUInteger common = 0, n = MIN(text.length, _shown.length);
    while (common < n && [text characterAtIndex:common] == [_shown characterAtIndex:common]) common++;
    while (_batches.count && [[[_batches lastObject] objectAtIndex:0] unsignedIntegerValue] >= common) [_batches removeLastObject];
    if (text.length > common)
        [_batches addObject:[NSArray arrayWithObjects:[NSNumber numberWithUnsignedInteger:common], [NSNumber numberWithDouble:CGXInkNow()], nil]];
    [_shown release]; _shown = [text copy];
    [self prune];
}

- (void)reset { [_batches removeAllObjects]; [_shown release]; _shown = nil; }
- (BOOL)isFading { [self prune]; return _batches.count > 0; }

static CGFloat CGXInkLevel(NSTimeInterval start, NSTimeInterval now) {
    CGFloat t = (CGFloat)((now - start) / CGXInkDuration);
    t = t < 0 ? 0 : (t > 1 ? 1 : t);
    CGFloat a = 1 - (1 - t) * (1 - t); // ease out
    return ceil(a * CGXInkLevels) / CGXInkLevels;
}

- (NSUInteger)signature {
    [self prune];
    NSUInteger h = _shown.length * 31 + _batches.count;
    NSTimeInterval now = CGXInkNow();
    for (NSArray *b in _batches) h = h * 131 + [[b objectAtIndex:0] unsignedIntegerValue] * 17 + (NSUInteger)(CGXInkLevel([[b objectAtIndex:1] doubleValue], now) * CGXInkLevels);
    return h;
}

- (NSAttributedString *)apply:(NSAttributedString *)text {
    [self prune];
    if (!_batches.count || !text.length) return text;
    NSMutableAttributedString *s = [[text mutableCopy] autorelease];
    NSTimeInterval now = CGXInkNow();
    for (NSUInteger i = 0; i < _batches.count; i++) {
        NSUInteger from = [[[_batches objectAtIndex:i] objectAtIndex:0] unsignedIntegerValue];
        NSUInteger to = i + 1 < _batches.count ? [[[_batches objectAtIndex:i + 1] objectAtIndex:0] unsignedIntegerValue] : s.length;
        if (from >= s.length || to <= from) continue;
        to = MIN(to, s.length);
        CGFloat a = CGXInkLevel([[[_batches objectAtIndex:i] objectAtIndex:1] doubleValue], now);
        [s enumerateAttribute:NSForegroundColorAttributeName inRange:NSMakeRange(from, to - from) options:0 usingBlock:^(id value, NSRange r, BOOL *stop) {
            UIColor *c = value ? value : [UIColor blackColor];
            CGFloat alpha = CGColorGetAlpha(c.CGColor);
            [s addAttribute:NSForegroundColorAttributeName value:[c colorWithAlphaComponent:alpha * a] range:r];
        }];
    }
    return s;
}
@end
