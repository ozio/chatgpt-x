// CGXBottomRefreshView — pull up past the end of a list to refresh it (kit
// extension; the counterpart of CGXRefreshControl at the top, for the bottom of
// a chat where new messages appear). It sits just below the content of its
// scroll view and is seen only while pulled.
//
// States: idle ("Pull up to refresh", arrow up) → armed after 60 pt
// ("Release to refresh", arrow turns down) → refreshing (spinner,
// "Refreshing…", the list keeps 52 pt of room for it) → endRefreshing slides it
// away. enabled = NO: never arms (a local mutation or a send in progress).
// Text-size and light/dark aware, engraved text on linen. VoiceOver: a button
// that starts the refresh. The owner forwards two scroll-view delegate calls,
// listens for UIControlEventValueChanged, does the read and calls
// -endRefreshing; the kit does no I/O. It changes only contentInset.bottom, and
// only while refreshing.
#import <UIKit/UIKit.h>

@interface CGXBottomRefreshView : UIControl
- (void)attachToScrollView:(UIScrollView *)scrollView;    // adds itself under the content
- (void)scrollViewDidScroll:(UIScrollView *)scrollView;    // forward from -scrollViewDidScroll:
- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView; // forward from -scrollViewDidEndDragging:willDecelerate:
- (void)beginRefreshing;
- (void)endRefreshing;
@property (nonatomic, readonly, getter=isRefreshing) BOOL refreshing;
@end
