#import <Foundation/Foundation.h>
#import "../../api/CGXAPICore.h"
#import "../common/CGXChatModelDelegate.h"

// models.list / models.select for the ordinary chat. The catalog is presented as
// families (versions), their modes (one Model DTO each: the exact send slug) and the
// mode's thinking efforts, all from the received metadata (familyId/familyTitle,
// modeId/modeTitle, efforts [{id,title}], defaultEffort); nothing is named by the app.
// A flat legacy Model without that metadata is its own family with one untitled mode.
// Until the user chooses, Send uses "Default": the account's default model with the
// service's default effort. It is not synchronized with any browser's selection.
extern NSString *const CGXModelCatalogDidChangeNotification; // object: the catalog (every delegate change)
@interface CGXModelCatalog : NSObject
- (id)initWithCore:(CGXAPICore *)core;
@property (nonatomic, assign) id<CGXChatModelDelegate> delegate;
@property (nonatomic, readonly) NSArray *items;          // admitted Model DTOs (unique IDs, unique family/mode)
// Presentation: [{id, title, modes: [{id, title, modelId, efforts: [{id,title}], defaultEffort?}]}] in catalog order.
@property (nonatomic, readonly) NSArray *families;
@property (nonatomic, readonly) NSString *chosenModelId; // the user's explicit choice (nil: Default)
@property (nonatomic, readonly) NSString *chosenEffort;  // effort ID of the chosen mode (nil: the service's default effort)
@property (nonatomic, readonly) BOOL busy, loaded;
@property (nonatomic, readonly) BOOL structured;         // the catalog carries family/mode metadata (models.select gets thinkingEffort)
@property (nonatomic, readonly) BOOL choiceDropped;      // the last reload no longer offered the chosen mode/effort: it fell back
@property (nonatomic, readonly) NSString *issue;
- (BOOL)load;
- (BOOL)select:(NSString *)modelId;                                   // effort: nil (service default)
- (BOOL)selectModel:(NSString *)modelId effort:(NSString *)effortId;  // effort must be one of the mode's efforts, or nil
// Back to "Default": selects the catalog's selectedModelId with no effort (local models.select)
// so planned generations use it again; the ordinary Send goes back to web-current.
// NO when the catalog named no default (the choice then stays: issue "default_unknown").
- (BOOL)useDefault;
- (BOOL)canUseDefault;
@property (nonatomic, readonly) NSString *catalogDefaultModelId; // selectedModelId of the received catalog, if in it
@property (nonatomic, readonly) BOOL needsModelChoice;
- (NSDictionary *)familyForModel:(NSString *)modelId;  // family containing the mode
- (NSDictionary *)modeForModel:(NSString *)modelId;
- (NSString *)sendModelId;        // chosen ID or "web-current"
- (NSString *)sendThinkingEffort; // chosen effort of the chosen mode, or nil (default)
- (NSString *)title;              // "Family · Mode · Effort" of the choice, or nil for Default
- (NSString *)titleForModel:(NSString *)modelId effort:(NSString *)effortId;
- (void)reset;
@end
