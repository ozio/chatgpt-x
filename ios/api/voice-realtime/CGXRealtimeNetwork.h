#import "../CGXAPICore.h"
@class CGXAPIWebAdapter;
// Private native boundary: only validated session metadata and SDP, never tokens.
id<CGXAPITask> CGXRealtimeConnect(CGXAPIWebAdapter *adapter,NSString *roots,NSDictionary *context,NSDictionary *session,NSString *offer,CGXAPIReply reply);
BOOL CGXRealtimeSessionValid(NSDictionary *session);
