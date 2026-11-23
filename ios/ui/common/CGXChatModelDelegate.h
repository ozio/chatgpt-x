#import <Foundation/Foundation.h>

@protocol CGXChatModelDelegate <NSObject>
- (void)chatModelDidChange:(id)model;
@end
