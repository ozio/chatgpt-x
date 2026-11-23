#import "CGXGenerationModelSelection.h"

@implementation CGXGenerationModelSelection {
    NSMutableDictionary *_models;
    NSString *_selectedModel;
}

- (id)init {
    if ((self = [super init])) {
        _models = [NSMutableDictionary new];
    }
    return self;
}

- (BOOL)hasModels {
    return _models.count > 0;
}

- (void)applyOperation:(NSString *)operation result:(NSDictionary *)result {
    if ([operation isEqual:@"models.list"]) {
        [_models removeAllObjects];
        for (NSDictionary *model in result[@"items"]) {
            _models[model[@"id"]] = model;
        }
        NSString *selected = result[@"selectedModelId"];
        [_selectedModel release];
        _selectedModel = [selected isKindOfClass:NSString.class] && _models[selected] ? [selected copy] : nil;
    }
    if ([operation isEqual:@"models.select"]) {
        [_selectedModel release];
        _selectedModel = [result[@"modelId"] copy];
    }
}

- (NSString *)admittedModel:(NSString *)requestedModel thinkingEffort:(id)effort {
    NSString *model = !requestedModel || [requestedModel isEqual:@"web-current"] ? _selectedModel : requestedModel;
    NSDictionary *entry = model ? _models[model] : nil;
    if (!entry) return nil;
    BOOL allowedEffort = !effort || effort == NSNull.null;
    for (NSDictionary *option in entry[@"efforts"]) {
        if ([option[@"id"] isEqual:effort]) allowedEffort = YES;
    }
    return allowedEffort ? model : nil;
}

- (void)reset {
    [_models removeAllObjects];
    [_selectedModel release];
    _selectedModel = nil;
}

- (void)dealloc {
    [_models release];
    [_selectedModel release];
    [super dealloc];
}

@end
