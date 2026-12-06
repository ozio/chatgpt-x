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
// The same with the answer's other references (CGXChat "markers": pictures, fallback text).
// Returns text: the Markdown, where each citation is one pill linking to cgxcite:<n> and
// each picture is ![](cgx-picture:<n>); citations: the source rows of pill n;
// pictures: {layout, images: [{thumb, full, page, title, attribution, width, height}]};
// parts: the indexes of the message's own pictures (markers with "image") placed in the
// text as ![](cgx-part:<n>); followups: the indexes of the row's suggested follow-ups
// (markers with "followup" and "label") placed in the text as [label](cgxfollowup:<n>),
// or as their words alone when the marker says "plain".
NSDictionary *CGXContentResolveAnswer(NSString *source, NSArray *sources, NSArray *markers);
// <MemoryCite …/> markers (where an answer drew on saved memory or a past chat) carry
// no readable text: removed outside code, a half-arrived one at the end held back.
NSString *CGXContentStripMemoryCitations(NSString *source);
BOOL CGXContentUsesMemory(NSString *source); // the answer has such a marker
// Layout markup of "visual" answers (<row>, <box>, <Entity/>, <AsyncImage/>) → plain Markdown.
NSString *CGXContentFlattenVisualMarkup(NSString *source);
NSDictionary *CGXConversationMessageWithID(NSDictionary *conversation, NSString *identifier, NSString *role);
