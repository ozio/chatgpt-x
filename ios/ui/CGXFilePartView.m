#import "CGXFilePartView.h"
#import "CGXTheme.h"
#import "CGXGlyph.h"
#import "CGXProgressView.h"
#import "CGXFileIcon.h"

@interface CGXFilePartView () { UIImageView *_tile; UILabel *_name, *_sub; CGXButton *_action; CGXProgressView *_bar; NSString *_detail; }
@end

@implementation CGXFilePartView
@synthesize thumbnail = _thumbnail, state = _state, progress = _progress, actionButton = _action;

- (id)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.fillTop = 0xffffff; self.fillBottom = 0xf1f5f3;
        _tile = [[UIImageView alloc] initWithFrame:CGRectMake(8, 6, 34, 40)];
        [self addSubview:_tile];
        _name = [[self labelWithRole:CGXPartTextTitle font:[UIFont boldSystemFontOfSize:14]] retain];
        _name.lineBreakMode = NSLineBreakByTruncatingMiddle;
        _sub = [[self labelWithRole:CGXPartTextSecondary font:[UIFont systemFontOfSize:12]] retain];
        _action = [[CGXButton buttonWithStyle:CGXButtonStylePillGo title:CGXKitL(@"Download")] retain];
        [self addSubview:_action];
        _bar = [[CGXProgressView alloc] initWithFrame:CGRectMake(0, 0, 100, 9)];
        [self addSubview:_bar];
        [self refresh];
    }
    return self;
}
- (void)dealloc { [_tile release]; [_name release]; [_sub release]; [_action release]; [_bar release]; [_detail release]; [_thumbnail release]; [super dealloc]; }

- (void)setThumbnail:(UIImage*)image {if(_thumbnail==image)return;[_thumbnail release];_thumbnail=[image retain];[self refresh];}
- (NSString *)fileName { return _name.text; }
- (void)setFileName:(NSString *)n { _name.text = n; [self refresh]; }
- (NSString *)detail { return _detail; }
- (void)setDetail:(NSString *)d { [_detail release]; _detail = [d copy]; [self refresh]; }
- (void)setState:(CGXFileState)s { _state = s; [self refresh]; }
- (void)setProgress:(CGFloat)p { _progress = p; [_bar setProgress:p animated:YES]; }

- (void)refresh {
    BOOL expired = _state == CGXFileExpired || _state == CGXFileUnavailable;
    self.dashed = expired;
    self.plainFill = expired; if (expired) self.fillTop = 0xf7f7f5; else { self.fillTop = 0xffffff; self.fillBottom = 0xf1f5f3; }
    // The file itself: its kind sheet (or a Polaroid for a picture), faded when it is gone.
    _tile.image = [CGXFileIcon iconForFileName:_name.text glyph:nil photo:_thumbnail size:CGSizeMake(34, 40) failed:NO];
    _tile.alpha = expired ? .5 : 1;
    switch (_state) {
        case CGXFileReady: _action.style = CGXButtonStylePillGo; [_action setTitle:CGXKitL(@"Download") forState:UIControlStateNormal]; break;
        case CGXFileSaved: _action.style = CGXButtonStylePill; [_action setTitle:CGXKitL(@"Open in…") forState:UIControlStateNormal]; break;
        case CGXFileExpired: _action.style = CGXButtonStylePill; [_action setTitle:CGXKitL(@"Download") forState:UIControlStateNormal]; break;
        default: break;
    }
    [_action sizeToFit];
    _action.hidden = _state == CGXFileDownloading || _state == CGXFileUnavailable;
    _bar.hidden = _state != CGXFileDownloading;
    NSString *sub = _detail;
    if (_state == CGXFileSaved && _detail) sub = [NSString stringWithFormat:CGXKitL(@"Saved · %@"), _detail];
    if (_state == CGXFileExpired) sub = CGXKitL(@"Expired — download the file again");
    if (_state == CGXFileUnavailable) sub = CGXKitL(@"Unavailable");
    _sub.text = sub;
    self.isAccessibilityElement = NO;
    [self setNeedsLayout];
    [self setNeedsDisplay];
}

- (CGFloat)layoutForWidth:(CGFloat)w apply:(BOOL)apply {
    CGFloat right = (_state == CGXFileUnavailable) ? 10 : 84;
    if (apply) {
        _name.frame = CGRectMake(48, 9, w - 48 - right, 18);
        _sub.frame = CGRectMake(48, 27, w - 48 - right, 15);
        CGRect f = _action.frame;
        _action.frame = CGRectMake(w - 10 - f.size.width, 13, f.size.width, 26);
        _bar.frame = CGRectMake(48, 27 + 15 + 5, w - 48 - 84, 9);
    }
    return _bar.hidden ? 52 : 27 + 15 + 5 + 9 + 9;
}
@end
