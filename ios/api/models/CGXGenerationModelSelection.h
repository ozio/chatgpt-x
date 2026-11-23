#import <Foundation/Foundation.h>

@interface CGXGenerationModelSelection : NSObject
@property (nonatomic, readonly) BOOL hasModels;
- (void)applyOperation:(NSString *)operation result:(NSDictionary *)result;
- (NSString *)admittedModel:(NSString *)requestedModel thinkingEffort:(id)effort;
- (void)reset;
@end
