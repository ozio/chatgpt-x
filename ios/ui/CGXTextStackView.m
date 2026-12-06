#import "CGXTextStackView.h"

static const NSUInteger CGXChunkSoft = 700, CGXChunkHard = 1200;

// _heights: width (NSNumber) → per-chunk heights (NSArray of NSNumber), for the current text only.
@interface CGXTextStackView () { NSAttributedString *_text; NSMutableArray *_labels; NSArray *_chunks; NSMutableDictionary *_heights; BOOL _dying; }
@end

@implementation CGXTextStackView

+ (NSArray *)chunksOfAttributedString:(NSAttributedString *)text {
    NSString *s = text.string;
    NSUInteger n = s.length, start = 0;
    if (n <= CGXChunkHard) return text ? [NSArray arrayWithObject:text] : [NSArray array];
    NSMutableArray *out = [NSMutableArray array];
    while (start < n) {
        NSUInteger end = MIN(n, start + CGXChunkHard);
        if (end < n) {
            // prefer the last line break after the soft size, then a space
            NSRange window = NSMakeRange(start + CGXChunkSoft, end - start - CGXChunkSoft);
            NSRange br = [s rangeOfString:@"\n" options:NSBackwardsSearch range:window];
            if (br.location != NSNotFound) end = br.location + 1;
            else {
                NSRange sp = [s rangeOfString:@" " options:NSBackwardsSearch range:window];
                if (sp.location != NSNotFound) end = sp.location + 1;
            }
            end = NSMaxRange([s rangeOfComposedCharacterSequencesForRange:NSMakeRange(start, end - start)]);
        }
        NSRange r = NSMakeRange(start, end - start);
        // a chunk that ends with a line break would draw an empty last line
        NSRange visible = r;
        if (visible.length > 1 && [s characterAtIndex:NSMaxRange(visible) - 1] == '\n') visible.length--;
        [out addObject:[text attributedSubstringFromRange:visible]];
        start = end;
    }
    return out;
}

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        _labels = [[NSMutableArray alloc] init];
    }
    return self;
}
- (void)dealloc { _dying = YES; [_text release]; [_labels release]; [_chunks release]; [_heights release]; [super dealloc]; }

- (NSAttributedString *)attributedText { return _text; }
- (UILabel *)lastLabel:(NSUInteger *)textOffset {
    if (!_labels.count || _labels.count != _chunks.count) return nil;
    // Chunks are consecutive; one that ended with a line break dropped it, so the last one
    // starts where the text minus its length does.
    if (textOffset) *textOffset = _text.length - [(NSAttributedString *)[_chunks lastObject] length];
    return [_labels lastObject];
}
- (void)setAttributedText:(NSAttributedString *)t {
    if (t == _text || [t isEqualToAttributedString:_text]) return;
    [_text release]; _text = [t copy];
    [_chunks release]; _chunks = [[CGXTextStackView chunksOfAttributedString:_text] retain];
    [_heights removeAllObjects];
    while (_labels.count < _chunks.count) {
        UILabel *l = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
        l.backgroundColor = [UIColor clearColor];
        l.numberOfLines = 0;
        l.lineBreakMode = NSLineBreakByWordWrapping;
        l.isAccessibilityElement = NO;
        [self addSubview:l];
        [_labels addObject:l];
    }
    while (_labels.count > _chunks.count) { [[_labels lastObject] removeFromSuperview]; [_labels removeLastObject]; }
    for (NSUInteger i = 0; i < _chunks.count; i++) [[_labels objectAtIndex:i] setAttributedText:[_chunks objectAtIndex:i]];
    self.accessibilityLabel = _text.string;
    [self setNeedsLayout];
}

static CGFloat CGXChunkHeight(NSAttributedString *s, CGFloat w) {
    if (!s.length) return 0;
    return ceil([s boundingRectWithSize:CGSizeMake(w, 100000) options:NSStringDrawingUsesLineFragmentOrigin context:nil].size.height);
}

// On iOS 6 a UILabel wraps a little earlier than -boundingRectWithSize: measures, so a
// line that just fits the measured width ("STAHP" in a bubble sized to it) moved its
// last word to a second line that the measured height then cut off. The labels get a
// few points beyond the measured width; the text still wraps where it was measured.
static const CGFloat CGXLabelSlack = 4;

// Measured chunk heights for width w, cached until the text changes (a cell asks for its
// height and then lays out at the same width, often several times per pass).
- (NSArray *)chunkHeightsForWidth:(CGFloat)w {
    NSNumber *key = [NSNumber numberWithDouble:w];
    NSArray *hs = [_heights objectForKey:key];
    if (hs) return hs;
    NSMutableArray *m = [NSMutableArray arrayWithCapacity:_chunks.count];
    for (NSAttributedString *c in _chunks) [m addObject:[NSNumber numberWithDouble:CGXChunkHeight(c, w)]];
    if (!_heights) _heights = [[NSMutableDictionary alloc] init];
    if (_heights.count >= 4) [_heights removeAllObjects]; // a few widths (rotation, iPad split) at most
    [_heights setObject:m forKey:key];
    return m;
}

- (CGFloat)layout:(CGFloat)w apply:(BOOL)apply {
    CGFloat y = 0;
    NSArray *hs = [self chunkHeightsForWidth:w];
    for (NSUInteger i = 0; i < _chunks.count; i++) {
        CGFloat h = (CGFloat)[[hs objectAtIndex:i] doubleValue];
        if (apply) [[_labels objectAtIndex:i] setFrame:CGRectMake(0, y, w + CGXLabelSlack, h)];
        y += h;
    }
    return y;
}
- (CGFloat)heightForWidth:(CGFloat)width { return [self layout:width apply:NO]; }
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width, [self heightForWidth:size.width]); }
- (void)layoutSubviews { [super layoutSubviews]; if (_dying) return; [self layout:self.bounds.size.width apply:YES]; }
@end
