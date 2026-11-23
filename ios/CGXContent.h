#import <Foundation/Foundation.h>

/* Foundation-only, deliberately small Markdown renderer. No HTML is interpreted.
 * Every row has a bounded amount of text; the caller can recycle native cells.
 * Styles are UTF-16 ranges into text. Link/image actions are separate rows. */
NSArray *CGXContentBlocks(NSString *source);
NSArray *CGXPlainContentBlocks(NSString *source);
NSString *CGXContentSafeURL(NSString *value, BOOL image);
NSData *CGXContentDecodeBase64(NSString *value, NSUInteger maximumBytes);
// Vendor citation markers → numbered Markdown links to validated source rows.
// Incomplete markers are held back during streaming; unresolved locators are never printed.
NSString *CGXContentResolveCitations(NSString *source, NSArray *sources);
// Layout markup of "visual" answers (<row>, <box>, <Entity/>, <AsyncImage/>) → plain Markdown.
NSString *CGXContentFlattenVisualMarkup(NSString *source);
NSDictionary *CGXConversationMessageWithID(NSDictionary *conversation, NSString *identifier, NSString *role);
