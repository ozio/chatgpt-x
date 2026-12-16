#import "../common/CGXChatModelDelegate.h"
#import "CGXModelCatalog.h"
#import "../common/CGXModelValidation.h"
#import "../common/CGXRequestOutcome.h"
#import "../../localization/CGXLocalization.h"

NSString *const CGXModelCatalogDidChangeNotification = @"CGXModelCatalogDidChange";

// Efforts of one mode: [{id,title}] with unique IDs; nil when malformed.
static NSArray *ParseThinkingEfforts(id v) {
    if (!v || v == [NSNull null]) return @[];
    if (![v isKindOfClass:[NSArray class]] || [v count] > 32) return nil; // the Model DTO's limits
    NSMutableArray *out = [NSMutableArray array]; NSMutableSet *seen = [NSMutableSet set];
    for (NSDictionary *e in v) {
        if (![e isKindOfClass:[NSDictionary class]] || !CGXModelStringWithinLimit(e[@"id"], 64) || !CGXModelStringWithinLimit(e[@"title"], 240) || [seen containsObject:e[@"id"]]) return nil;
        [seen addObject:e[@"id"]]; [out addObject:@{@"id": e[@"id"], @"title": e[@"title"]}];
    }
    return out;
}

// models.list → admitted items and the family/mode/effort presentation. A Model with any of the
// family/mode fields must carry all four valid; a flat legacy Model becomes its own family with one
// untitled mode. Duplicate send slugs and duplicate family/mode pairs keep the first entry.
static NSArray *GroupModelFamilies(NSArray *raw, NSMutableArray *admitted, BOOL *structured) {
    NSMutableArray *families = [NSMutableArray array]; NSMutableDictionary *byKey = [NSMutableDictionary dictionary];
    NSMutableSet *ids = [NSMutableSet set], *pairs = [NSMutableSet set]; *structured = NO;
    for (NSDictionary *m in [raw isKindOfClass:[NSArray class]] ? raw : @[]) {
        if (![m isKindOfClass:[NSDictionary class]] || !CGXModelStringWithinLimit(m[@"id"], 128) || !CGXModelStringWithinLimit(m[@"title"], 240) || [ids containsObject:m[@"id"]]) continue;
        BOOL meta = m[@"familyId"] || m[@"familyTitle"] || m[@"modeId"] || m[@"modeTitle"];
        if (meta && !(CGXModelStringWithinLimit(m[@"familyId"], 128) && CGXModelStringWithinLimit(m[@"familyTitle"], 240) && CGXModelStringWithinLimit(m[@"modeId"], 128) && CGXModelStringWithinLimit(m[@"modeTitle"], 240))) continue;
        NSArray *efforts = ParseThinkingEfforts(m[@"efforts"]); if (!efforts) continue;
        NSString *key = meta ? [@"f:" stringByAppendingString:m[@"familyId"]] : [@"m:" stringByAppendingString:m[@"id"]];
        NSString *pair = [NSString stringWithFormat:@"%@\n%@", key, meta ? m[@"modeId"] : m[@"id"]];
        if ([pairs containsObject:pair]) continue;
        [ids addObject:m[@"id"]]; [pairs addObject:pair]; [admitted addObject:m]; if (meta) *structured = YES;
        NSMutableDictionary *mode = [NSMutableDictionary dictionaryWithDictionary:@{@"id": meta ? m[@"modeId"] : m[@"id"], @"title": meta ? m[@"modeTitle"] : @"", @"modelId": m[@"id"], @"efforts": efforts}];
        id def = m[@"defaultEffort"]; if (CGXModelStringWithinLimit(def, 64) && [[efforts valueForKey:@"id"] containsObject:def]) mode[@"defaultEffort"] = def;
        NSMutableDictionary *family = byKey[key];
        if (!family) { family = [NSMutableDictionary dictionaryWithDictionary:@{@"id": meta ? m[@"familyId"] : m[@"id"], @"title": meta ? m[@"familyTitle"] : m[@"title"], @"modes": [NSMutableArray array]}]; byKey[key] = family; [families addObject:family]; }
        [family[@"modes"] addObject:mode];
    }
    NSMutableArray *out = [NSMutableArray array];
    // Some catalogs label both the auto route and explicit instant "Instant".
    // Disambiguate the presentation without changing either selectable model.
    for (NSDictionary *f in families) {
        NSMutableDictionary *automatic = nil;
        NSString *instant = nil;
        for (NSMutableDictionary *mode in f[@"modes"]) {
            if ([mode[@"id"] isEqual:@"auto"]) automatic = mode;
            if ([mode[@"id"] isEqual:@"instant"]) instant = mode[@"title"];
        }
        if (instant && [automatic[@"title"] isEqual:instant])
            automatic[@"title"] = [instant stringByAppendingString:@" (Auto)"];
    }
    for (NSDictionary *f in families) [out addObject:@{@"id": f[@"id"], @"title": f[@"title"], @"modes": [[f[@"modes"] copy] autorelease]}];
    return out;
}

@interface CGXModelCatalog () { CGXAPICore *_core; NSUInteger _epoch; NSArray *_items, *_families; NSString *_chosen, *_effort, *_issue, *_serverDefault; BOOL _busy, _loaded, _structured, _dropped; id<CGXChatModelDelegate> _delegate; }
@end
@implementation CGXModelCatalog
@synthesize delegate = _delegate, items = _items, families = _families, chosenModelId = _chosen, chosenEffort = _effort, busy = _busy, loaded = _loaded, structured = _structured, choiceDropped = _dropped, issue = _issue, catalogDefaultModelId = _serverDefault;
- (id)initWithCore:(CGXAPICore *)core { if ((self = [super init])) { _core = [core retain]; _items = [@[] retain]; _families = [@[] retain]; } return self; }
- (void)dealloc { _delegate = nil; _epoch++; [_core release]; [_items release]; [_families release]; [_chosen release]; [_effort release]; [_issue release]; [_serverDefault release]; [super dealloc]; }
- (void)setIssue:(NSString *)i { NSString *n = [i copy]; [_issue release]; _issue = n; }
- (void)changed { [_delegate chatModelDidChange:self]; [[NSNotificationCenter defaultCenter] postNotificationName:CGXModelCatalogDidChangeNotification object:self]; }
// Copies before releases: a reload passes the catalog's own _chosen/_effort back in.
- (void)setChosen:(NSString *)modelId effort:(NSString *)effort { NSString *m = [modelId copy], *e = modelId ? [effort copy] : nil; [_chosen release]; _chosen = m; [_effort release]; _effort = e; }
- (NSDictionary *)familyForModel:(NSString *)modelId {
    for (NSDictionary *f in _families) for (NSDictionary *m in f[@"modes"]) if ([m[@"modelId"] isEqual:modelId]) return f;
    return nil;
}
- (NSDictionary *)modeForModel:(NSString *)modelId {
    for (NSDictionary *f in _families) for (NSDictionary *m in f[@"modes"]) if ([m[@"modelId"] isEqual:modelId]) return m;
    return nil;
}
- (BOOL)effort:(NSString *)effort validFor:(NSString *)modelId { return !effort || [[[self modeForModel:modelId][@"efforts"] valueForKey:@"id"] containsObject:effort]; }
- (BOOL)load {
    if (_busy) return NO;
    _busy = YES; [self setIssue:nil]; NSUInteger epoch = ++_epoch;
    [_core perform:@"models.list" parameters:@{} event:nil completion:^(NSDictionary *r, NSError *e) {
        if (epoch != _epoch) return; _busy = NO;
        if (e) [self setIssue:CGXRequestIssueCode(e)];
        else {
            NSMutableArray *ok = [NSMutableArray array]; BOOL structured = NO; NSArray *families = GroupModelFamilies(r[@"items"], ok, &structured);
            [_items release]; _items = [ok copy]; [_families release]; _families = [families retain]; _structured = structured; _loaded = YES;
            id def = r[@"selectedModelId"]; NSString *d = (CGXModelStringWithinLimit(def, 128) && [self modeForModel:def]) ? [def copy] : nil; [_serverDefault release]; _serverDefault = d;
            // A choice the new catalog no longer offers falls back explicitly: a missing mode to
            // Default, a missing effort to the mode's default effort. Valid choices are kept.
            _dropped = NO;
            if (_chosen && ![self modeForModel:_chosen]) { [self setChosen:nil effort:nil]; _dropped = YES; }
            else if (_chosen && ![self effort:_effort validFor:_chosen]) { [self setChosen:_chosen effort:nil]; _dropped = YES; } }
        [self changed];
    }];
    [self changed];
    return YES;
}
- (BOOL)select:(NSString *)modelId { return [self selectModel:modelId effort:nil]; }
// One local models.select; the reply must confirm the exact model and effort.
- (BOOL)perform:(NSString *)modelId effort:(NSString *)effort done:(void (^)(void))done {
    _busy = YES; _dropped = NO; [self setIssue:nil]; NSUInteger epoch = ++_epoch;
    NSMutableDictionary *p = [NSMutableDictionary dictionaryWithObject:modelId forKey:@"modelId"];
    if (_structured) p[@"thinkingEffort"] = effort ?: (id)[NSNull null]; // explicit: a null resets a previous effort
    void (^finish)(void) = [[done copy] autorelease];
    [_core perform:@"models.select" parameters:p event:nil completion:^(NSDictionary *r, NSError *e) {
        if (epoch != _epoch) return; _busy = NO;
        id got = r[@"thinkingEffort"]; if (got == [NSNull null]) got = nil;
        if (e || ![r[@"modelId"] isEqual:modelId] || (got != effort && ![got isEqual:effort])) [self setIssue:e ? CGXRequestIssueCode(e) : @"invalid_response"];
        else finish();
        [self changed];
    }];
    [self changed];
    return YES;
}
- (BOOL)selectModel:(NSString *)modelId effort:(NSString *)effort {
    if (_busy || !CGXModelStringWithinLimit(modelId, 128) || ![self modeForModel:modelId] || ![self effort:effort validFor:modelId]) return NO;
    NSString *m = [[modelId copy] autorelease], *f = [[effort copy] autorelease];
    return [self perform:m effort:f done:^{ [self setChosen:m effort:f]; }];
}
- (BOOL)canUseDefault { return !_chosen || _serverDefault != nil; }
- (BOOL)useDefault {
    if (_busy) return NO;
    if (!_chosen) return YES;
    // The provider keeps the last models.select for planned generations (temporary, files, edit…).
    // Going back selects the catalog's own default with no effort (local, no account request); if
    // the catalog named none, the choice cannot be undone honestly and stays.
    if (!_serverDefault) { [self setIssue:@"default_unknown"]; [self changed]; return NO; }
    return [self perform:[[_serverDefault copy] autorelease] effort:nil done:^{ [self setChosen:nil effort:nil]; }];
}
- (BOOL)needsModelChoice { return _loaded && _items.count && !_chosen && !_serverDefault; }
- (NSString *)sendModelId { return _chosen ?: @"web-current"; }
- (NSString *)sendThinkingEffort { return _chosen ? _effort : nil; }
- (NSString *)titleForModel:(NSString *)modelId effort:(NSString *)effortId {
    NSDictionary *f = [self familyForModel:modelId], *m = [self modeForModel:modelId]; if (!f) return nil;
    NSMutableArray *parts = [NSMutableArray arrayWithObject:f[@"title"]];
    if ([m[@"title"] length]) [parts addObject:m[@"title"]];
    for (NSDictionary *e in m[@"efforts"]) if ([e[@"id"] isEqual:effortId]) [parts addObject:e[@"title"]];
    return [parts componentsJoinedByString:@" · "];
}
- (NSString *)title { return _chosen ? [self titleForModel:_chosen effort:_effort] : nil; }
- (void)reset { _epoch++; _busy = NO; _loaded = NO; _structured = NO; _dropped = NO; [_items release]; _items = [@[] retain]; [_families release]; _families = [@[] retain]; [self setChosen:nil effort:nil]; [_serverDefault release]; _serverDefault = nil; [self setIssue:nil]; }
@end
