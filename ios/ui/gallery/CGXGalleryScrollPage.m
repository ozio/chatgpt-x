// Long-chat navigation: CGXScrollToBottomButton and CGXBottomRefreshView.
// Route: chatgptxkit://page/Scroll  (open=1 scrolls the sample list to the top,
// so the button is up; open=3 shows the bottom refresh in its refreshing state).
#import "CGXGalleryPages.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer messages), no QuartzCore link
#import "CGXTheme.h"
#import "CGXScrollToBottomButton.h"
#import "CGXBottomRefreshView.h"

@interface CGXGalleryScrollPage : CGXGalleryPage <UITableViewDataSource, UITableViewDelegate> {
    UITableView *_list; CGXScrollToBottomButton *_jump; CGXBottomRefreshView *_pull; NSUInteger _rows;
}
@end

@implementation CGXGalleryScrollPage
- (void)dealloc { _list.delegate = nil; _list.dataSource = nil; [_list release]; [_jump release]; [_pull release]; [super dealloc]; }

- (UIView *)buttonRow {
    UIView *row = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 64)] autorelease];
    NSArray *titles = [NSArray arrayWithObjects:CGXKitL(@"Shown"), CGXKitL(@"Pressed"), CGXKitL(@"New below"), nil];
    for (NSUInteger i = 0; i < 3; i++) {
        CGXScrollToBottomButton *b = [[[CGXScrollToBottomButton alloc] initWithFrame:CGRectMake(40 + i * 100, 0, 44, 44)] autorelease];
        [b setShown:YES animated:NO];
        if (i == 1) b.highlighted = YES;
        if (i == 2) b.hasNewContent = YES;
        [row addSubview:b];
        UILabel *l = [[[UILabel alloc] initWithFrame:CGRectMake(12 + i * 100, 44, 100, 16)] autorelease];
        l.backgroundColor = [UIColor clearColor]; l.textAlignment = NSTextAlignmentCenter;
        l.font = [UIFont boldSystemFontOfSize:11]; l.textColor = [CGXTheme engravedTextColor];
        l.shadowColor = [CGXTheme engravedShadowColor]; l.shadowOffset = [CGXTheme engravedShadowOffset];
        l.text = [titles objectAtIndex:i];
        [row addSubview:l];
    }
    return row;
}

- (void)build {
    [self addCaption:CGXKitL(@"Scroll-to-bottom button")];
    [self addView:[self buttonRow] height:64];
    [self addCaption:CGXKitL(@"In a long chat")];
    if (!_list) {
        _rows = 40;
        _list = [[UITableView alloc] initWithFrame:CGRectMake(0, 0, 300, 320) style:UITableViewStylePlain];
        _list.dataSource = self; _list.delegate = self;
        _list.backgroundColor = [UIColor clearColor]; _list.backgroundView = nil;
        _list.separatorStyle = UITableViewCellSeparatorStyleNone; _list.rowHeight = 36; _list.alwaysBounceVertical = YES;
        _pull = [[CGXBottomRefreshView alloc] initWithFrame:CGRectZero];
        [_pull addTarget:self action:@selector(pulled) forControlEvents:UIControlEventValueChanged];
        [_pull attachToScrollView:_list];
        _jump = [[CGXScrollToBottomButton alloc] initWithFrame:CGRectMake(300 - 44 - 6, 320 - 44 - 6, 44, 44)];
        [_jump addTarget:self action:@selector(jump) forControlEvents:UIControlEventTouchUpInside];
    }
    UIView *box = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 320)] autorelease];
    box.backgroundColor = [CGXTheme contentBackgroundColor];
    box.layer.borderColor = [CGXTheme cardStrokeColor].CGColor; box.layer.borderWidth = 1;
    [box addSubview:_list]; [box addSubview:_jump];
    [self addInsetView:box height:320];
    [self addNote:CGXKitL(@"Scroll up: the button appears most of a screen above the newest message; a jade dot means something new arrived below. Pull up past the end to refresh.")];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [_list layoutIfNeeded];
    if (!_list.contentOffset.y) [_list scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)_rows - 1 inSection:0] atScrollPosition:UITableViewScrollPositionBottom animated:NO];
    [self scrollViewDidScroll:_list];
}
- (void)open { [_list setContentOffset:CGPointMake(0, -_list.contentInset.top) animated:NO]; _jump.hasNewContent = YES; [self scrollViewDidScroll:_list]; }
- (void)openVariant:(NSNumber *)v { if (v.intValue == 3) { [_list scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)_rows - 1 inSection:0] atScrollPosition:UITableViewScrollPositionBottom animated:NO]; [_pull beginRefreshing]; [_list setContentOffset:CGPointMake(0, MAX(0, _list.contentSize.height + _list.contentInset.bottom - _list.bounds.size.height)) animated:NO]; } }

- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { (void)t; (void)s; return (NSInteger)_rows; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    UITableViewCell *c = [t dequeueReusableCellWithIdentifier:@"m"];
    if (!c) {
        c = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"m"] autorelease];
        c.selectionStyle = UITableViewCellSelectionStyleNone; c.backgroundColor = [UIColor clearColor];
        c.textLabel.backgroundColor = [UIColor clearColor]; c.textLabel.font = [CGXTheme bodyFont];
    }
    c.textLabel.textColor = [CGXTheme answerTextColor];
    c.textLabel.text = [NSString stringWithFormat:CGXKitL(@"Message %ld"), (long)p.row + 1];
    return c;
}

- (CGFloat)distance { UIEdgeInsets i = _list.contentInset; CGFloat max = MAX(-i.top, _list.contentSize.height + i.bottom - _list.bounds.size.height); return MAX(0, max - _list.contentOffset.y); }
- (void)scrollViewDidScroll:(UIScrollView *)s {
    if (s != _list) return;
    [_pull scrollViewDidScroll:s];
    CGFloat d = [self distance], h = s.bounds.size.height;
    BOOL show = _jump.shown ? d > h * .35 : d > h * .8;
    if (!show && d < 24) _jump.hasNewContent = NO;
    [_jump setShown:show animated:self.view.window != nil];
}
- (void)scrollViewDidEndDragging:(UIScrollView *)s willDecelerate:(BOOL)d { (void)d; [_pull scrollViewDidEndDragging:s]; }
- (void)jump { [_list scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)_rows - 1 inSection:0] atScrollPosition:UITableViewScrollPositionBottom animated:YES]; _jump.hasNewContent = NO; }
- (void)pulled { [self performSelector:@selector(finishPull) withObject:nil afterDelay:1.2]; }
- (void)finishPull {
    _rows += 2; [_list reloadData]; [_pull endRefreshing];
    if (_jump.shown) _jump.hasNewContent = YES;
}
@end
