#import "../CGXAPICore.h"
// Canonical TFzY/mNEt source contracts: nullable labels, optional availability,
// fixed preset efforts and the explicit Instant alternative for Auto-off.
// Private graph metadata retains source version order. DTOs remain closed;
// downstream ModelCatalog admission merges efforts for any shared model slug.
NSDictionary *CGXModelConfiguration(id raw,BOOL temporary,NSError **error);
NSDictionary *CGXConversationConfigurationResolveModel(NSDictionary *graph,NSDictionary *selection,BOOL prefersAuto,BOOL paidPersonal,NSError **error);
NSDictionary *CGXConversationConfigurationModelPlan(NSDictionary *selection,NSDictionary *parameters,NSError **error);
NSDictionary *CGXChatModelCatalog(id raw,NSError **error);
BOOL CGXModelPlanInputsValid(NSDictionary *selection,NSDictionary *parameters);
