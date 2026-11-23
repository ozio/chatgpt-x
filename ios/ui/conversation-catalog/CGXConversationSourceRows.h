#import <Foundation/Foundation.h>

// UI sources {id?,title,url,host} → Source DTOs for content.sources (safe URLs only).
NSArray *CGXConversationSourceDTOs(NSArray *sources);
// Source DTOs → UI rows {id,title,url,host}; unsafe URLs are dropped.
NSArray *CGXConversationSourceRows(NSArray *dtos);
