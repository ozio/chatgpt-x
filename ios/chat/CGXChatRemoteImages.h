#import <UIKit/UIKit.h>
// Pictures in visual answers (AsyncImage, Image): installs the CGXVisualAnswerView
// image loader. Plain public GETs of the asset URLs the answer's own data approves;
// no web adapter, cookies, account headers or referrer. https on 443 only, at most two
// https redirects, bounded size and time, decoded with ImageIO at the size shown.
void CGXChatRemoteImagesInstall(void);
// Outcome counts by reason and the hosts of the last failures (dev receipt; no paths).
NSDictionary *CGXChatRemoteImagesDiagnostics(void);
