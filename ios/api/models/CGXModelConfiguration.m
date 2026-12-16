#import "CGXModelConfiguration.h"

static NSDictionary *D(id value) { return [value isKindOfClass:NSDictionary.class] ? value : nil; }
static id Present(id value) { return value==NSNull.null ? nil : value; }
static BOOL Text(id value,NSUInteger cap) { return [value isKindOfClass:NSString.class] && [value length] && [value length]<=cap; }
static NSString *Name(id value,NSUInteger cap) {
 if (![value isKindOfClass:NSString.class]) return nil;
 NSString *trimmed=[value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
 return Text(trimmed,cap) ? trimmed : nil;
}
static NSString *Label(NSDictionary *value,NSArray *keys,NSString *fallback) {
 for (NSString *key in keys) { NSString *text=Name(value[key],240); if (text) return text; }
 return fallback;
}
static id Fail(NSError **error,NSString *code) { if (error) *error=CGXAPIError(code,@"none"); return nil; }
static NSArray *Lanes(void) { return @[@"auto",@"instant",@"thinking",@"thinking_mini",@"pro"]; }
static NSArray *Efforts(void) { return @[@"zero",@"min",@"standard",@"extended",@"xhigh",@"max",@"ultra"]; }
static BOOL Bool(id value) { return CGXAPISchemaCheck(value,@{@"type":@"boolean"},@{}); }
static BOOL Flag(NSDictionary *value,NSString *key) { return !Present(value[key]) || Bool(value[key]); }
static NSArray *Rows(id value,NSUInteger cap) {
 if (!Present(value)) return @[];
 return [value isKindOfClass:NSArray.class] && [value count]<=cap ? value : nil;
}
static void AddEffort(NSMutableArray *efforts,NSString *identifier,NSString *title) {
 for (NSDictionary *effort in efforts) if ([effort[@"id"] isEqual:identifier]) return;
 [efforts addObject:@{@"id":identifier,@"title":title}];
}

static NSString *CategorySlug(NSDictionary *category) {
 NSString *slug=Name(category[@"default_model"],128);
 if (!slug) for (id value in Rows(category[@"supported_models"],128)) { if (value==NSNull.null) continue; return Name(value,128); }
 return slug;
}
static NSString *PresetSlug(NSDictionary *preset,NSArray *slugs,NSArray *categories) {
 if ([preset[@"lane"] isEqual:@"instant"]) for (id value in categories) {
  NSDictionary *category=D(value); NSString *slug=CategorySlug(category);
  if (![category[@"disabled_by_admin"]isEqual:@YES] && [category[@"model_lane"]isEqual:@"auto"] && slug && [slugs containsObject:slug]) return slug;
 }
 return Name(preset[@"model_slug"],128);
}

static NSDictionary *ProjectModels(id raw,BOOL temporary,BOOL chat,NSError **error) {
 NSDictionary *root=D(CGXAPIJSONSnapshot(raw,4*1024*1024));
 NSArray *versions=Rows(root[@"versions"],32),*categories=Rows(root[@"categories"],128),*models=Rows(root[@"models"],128),*groups=Rows(root[@"internal_groups"],32);
 if (!root || !versions || !categories || !models || !groups) return Fail(error,@"unknown_wire_shape");
 NSMutableDictionary *bySlug=[NSMutableDictionary dictionary]; NSMutableSet *internal=[NSMutableSet set],*adminBlocked=[NSMutableSet set];
 for (id value in categories) {
  if (value==NSNull.null) continue;
  NSDictionary *category=D(value); NSArray *supported=Rows(category[@"supported_models"],128);
  if (!category || !supported || !Flag(category,@"disabled_by_admin")) return Fail(error,@"unknown_wire_shape");
  if (![category[@"disabled_by_admin"]isEqual:@YES]) continue;
  NSString *slug=CategorySlug(category); if (slug) [adminBlocked addObject:slug];
  for (id member in supported) {
   if (member==NSNull.null) continue;
   NSString *blocked=Name(member,128); if (!blocked) return Fail(error,@"unknown_wire_shape");
   [adminBlocked addObject:blocked];
  }
 }
 for (id value in groups) {
  if (value==NSNull.null) continue;
  NSDictionary *group=D(value); NSArray *identifiers=Rows(group[@"model_ids"],128);
  if (!group || !identifiers) return Fail(error,@"unknown_wire_shape");
  for (id value in identifiers) { if (value==NSNull.null) continue; NSString *identifier=Name(value,128); if (!identifier) return Fail(error,@"unknown_wire_shape"); [internal addObject:identifier]; }
 }
 NSMutableSet *seenModels=[NSMutableSet set];
 for (id value in models) {
  if (value==NSNull.null) continue;
  NSDictionary *model=D(value); NSString *slug=Name(model[@"slug"],128);
  NSArray *tags=Rows(model[@"tags"],64);
  BOOL valid=slug && tags && Flag(model,@"is_work_mode_model") && Flag(model,@"configurable_thinking_effort");
  for (id tag in tags) if (!Text(tag,128)) valid=NO;
  if (slug && [seenModels containsObject:slug]) valid=NO;
  if (slug) [seenModels addObject:slug];
  // A bad row cannot grant access, including through a second copy of
  // the same slug. Independent chat options remain usable.
  if (!valid) {
   if (!chat) return Fail(error,@"unknown_wire_shape");
   if (slug) [bySlug removeObjectForKey:slug];
   continue;
  }
  bySlug[slug]=model;
 }
 NSMutableArray *items=[NSMutableArray array],*admission=[NSMutableArray array],*versionOrder=[NSMutableArray array];
 NSMutableDictionary *admitted=[NSMutableDictionary dictionary],*versionSlugs=[NSMutableDictionary dictionary]; NSMutableSet *families=[NSMutableSet set]; NSString *presetDefault=nil;
 for (id value in versions) {
  if (value==NSNull.null) continue;
  NSDictionary *version=D(value); NSString *family=Name(version[@"id"],128);
  NSArray *rawSlugs=Rows(version[@"slugs"],128),*rawPresets=Rows(version[@"intelligence_presets"],64);
  if (!version || !family || [families containsObject:family] || !rawSlugs || !rawPresets || !Flag(version,@"disabled") || !Flag(version,@"enabled")) return Fail(error,@"unknown_wire_shape");
  [families addObject:family];
  if ([version[@"disabled"] isEqual:@YES] || [version[@"enabled"] isEqual:@NO]) continue;
  NSMutableArray *slugs=[NSMutableArray array],*presets=[NSMutableArray array];
  BOOL historyOff=NO;
  for (id value in rawSlugs) {
   if (value==NSNull.null) continue;
   NSString *slug=Name(value,128); if (!slug) return Fail(error,@"unknown_wire_shape");
   [slugs addObject:slug]; if ([Rows(bySlug[slug][@"tags"],64) containsObject:@"history_off_approved"]) historyOff=YES;
  }
  if (slugs.count && (!temporary || historyOff)) [versionOrder addObject:family];
  BOOL hasPresetRows=NO;
  for (id value in rawPresets) {
   if (value==NSNull.null) continue;
   hasPresetRows=YES;
   // TFzY's nullable/catch schema drops invalid preset records. An absent or
   // null preset_type is the original default, not an unavailable preset.
   NSDictionary *preset=D(value); if (preset && Name(preset[@"model_slug"],128)) [presets addObject:preset];
  }
  // Only a public, available Instant preset can supply the implicit Auto route.
  // An explicit Auto preset (including an unavailable one) takes precedence.
  BOOL explicitAuto=NO;
  for (NSDictionary *preset in presets) {
   if ([preset[@"lane"]isEqual:@"auto"]) explicitAuto=YES;
   if (!Present(preset[@"lane"])) {
    for (id rawCategory in categories) {
     NSDictionary *category=D(rawCategory);
     if ([category[@"model_lane"]isEqual:@"auto"] && [CategorySlug(category)isEqual:Name(preset[@"model_slug"],128)]) explicitAuto=YES;
    }
   }
  }
  if (!presetDefault && presets.count) presetDefault=explicitAuto?Name(presets[0][@"model_slug"],128):PresetSlug(presets[0],slugs,categories);
  versionSlugs[family]=slugs;
  NSMutableArray *choices=[[categories mutableCopy]autorelease]; NSMutableSet *candidateSlugs=[NSMutableSet setWithArray:slugs];
  for (NSDictionary *preset in presets) {
   NSString *slug=Name(preset[@"model_slug"],128),*lane=Name(preset[@"lane"],128);
   if (!slug || ![Lanes() containsObject:lane?:@""]) continue;
   if ([adminBlocked containsObject:slug]) continue;
   [candidateSlugs addObject:slug]; BOOL exists=NO;
   for (id value in categories) {
    NSDictionary *category=D(value); if (!category) continue;
    NSString *known=CategorySlug(category);
    if ([known isEqual:slug] && [category[@"model_lane"]isEqual:lane]) exists=YES;
   }
   // TFzY.M gets its model/lane directly from a preset even when no matching
   // category exists. This is an internal projection, not a fabricated wire row.
   if (!exists) [choices addObject:@{@"default_model":slug,@"model_lane":lane,@"supported_models":@[slug],@"title":Label(preset,@[@"title"],lane)}];
  }
  NSString *familyTitle=Label(version,@[@"display_text_for_intelligence",@"display_text",@"display_text_full"],family);
  NSMutableSet *seen=[NSMutableSet set];
  for (id value in choices) {
   if (value==NSNull.null) continue;
   NSDictionary *category=D(value); if (!category || !Flag(category,@"disabled_by_admin")) return Fail(error,@"unknown_wire_shape");
   if ([category[@"disabled_by_admin"] isEqual:@YES]) continue;
   NSArray *supported=Rows(category[@"supported_models"],128); if (!supported) return Fail(error,@"unknown_wire_shape");
   NSString *slug=Name(category[@"default_model"],128),*lane=Name(category[@"model_lane"],128);
   // TFzY.P: a null default falls back to the first non-null supported model.
   if (!slug) for (id value in supported) { if (value==NSNull.null) continue; slug=Name(value,128); if (!slug) return Fail(error,@"unknown_wire_shape"); break; }
   if (!slug || ![Lanes() containsObject:lane?:@""] || ![candidateSlugs containsObject:slug] || [seen containsObject:[NSString stringWithFormat:@"%@:%@",slug,lane]]) continue;
   NSDictionary *model=bySlug[slug]; NSArray *tags=Rows(model[@"tags"],64);
   if (!model || [model[@"is_work_mode_model"] isEqual:@YES] || [adminBlocked containsObject:slug] || [internal containsObject:slug] || [tags containsObject:@"hidden"] || (temporary && ![tags containsObject:@"history_off_approved"])) continue;
   // Without presets the ordinary chat endpoint admits only an explicit,
   // grouped default. The merged settings endpoint also lists other categories.
   // A list containing only null placeholders is empty. Keep non-null
   // malformed and unavailable rows distinct from an absent list.
   BOOL noPresets=chat ? !hasPresetRows : !rawPresets.count;
   if (chat && (![slugs containsObject:slug] || (noPresets &&
       (![slug isEqual:Name(root[@"default_model_slug"],128)] || ![supported containsObject:slug])))) continue;
   BOOL available=noPresets; NSMutableArray *allowed=[NSMutableArray array];
   for (NSDictionary *preset in presets) {
    id kind=Present(preset[@"preset_type"]); if (kind && ![kind isEqual:@"available"]) continue;
    NSString *presetLane=Name(preset[@"lane"],128),*presetSlug=Name(preset[@"model_slug"],128);
    BOOL match=[presetSlug isEqual:slug] && (!presetLane || [presetLane isEqual:lane]);
    // TFzY.M collapses the Instant preset onto the version's auto category;
    // mNEt independently selects the explicit Instant category for Auto-off.
    if (!explicitAuto && [lane isEqual:@"auto"] && [presetLane isEqual:@"instant"] &&
        [slug isEqual:PresetSlug(preset,slugs,categories)] && [slugs containsObject:presetSlug]) {
     NSDictionary *source=bySlug[presetSlug];
     match=source && ![source[@"is_work_mode_model"]isEqual:@YES] &&
       ![Rows(source[@"tags"],64)containsObject:@"hidden"] &&
       ![internal containsObject:presetSlug] && ![adminBlocked containsObject:presetSlug];
    }
    if (!match) continue;
    available=YES; id effort=Present(preset[@"thinking_effort"]);
    if (![Efforts() containsObject:effort?:@""]) continue;
    // A fixed preset is itself the source admission. Slider configurability
    // and model.thinking_efforts do not veto TFzY.M's preset thinking_effort.
    AddEffort(allowed,effort,Label(preset,@[@"title"],effort));
   }
   if (!available) continue;
   [seen addObject:[NSString stringWithFormat:@"%@:%@",slug,lane]];
   NSString *title=Label(model,@[@"title"],slug),*modeTitle=Label(category,@[@"human_category_name",@"title",@"human_category_short_name"],lane);
   id defaultEffort=Present(model[@"default_thinking_effort"]); BOOL known=NO;
   for (NSDictionary *effort in allowed) if ([effort[@"id"] isEqual:defaultEffort]) known=YES;
   if (!known) defaultEffort=NSNull.null;
   NSDictionary *item=@{@"id":slug,@"title":title,@"familyId":family,@"familyTitle":familyTitle,@"lane":lane,@"efforts":allowed,@"defaultEffort":defaultEffort};
   [items addObject:item]; if (items.count>128) return Fail(error,@"size_limit");
   NSMutableDictionary *existing=admitted[slug];
   if (!existing) {
    existing=[NSMutableDictionary dictionaryWithDictionary:@{@"id":slug,@"title":title,@"capabilities":@[],@"familyId":family,@"familyTitle":familyTitle,@"modeId":lane,@"modeTitle":modeTitle,@"efforts":[NSMutableArray array],@"defaultEffort":defaultEffort}];
    admitted[slug]=existing; [admission addObject:existing]; if (admission.count>100) return Fail(error,@"size_limit");
   }
   // LocalProvider admits by slug, so every source-admitted version must share
   // the union of advertised efforts while each version DTO remains exact.
   for (NSDictionary *effort in allowed) AddEffort(existing[@"efforts"],effort[@"id"],effort[@"title"]);
  }
 }
 // TFzY.p chooses the first preset option, then the reversed category
 // projection, then the raw model map. Do not replace this with DTO row order.
 NSString *defaultModel=Name(root[@"default_model_slug"],128) ?: presetDefault;
 if (chat) {
  // A retired default or an unavailable first preset need not break Send.
  // Only an unambiguous Auto route that passed every admission check can
  // substitute. Never guess a paid mode, effort or model from list order.
  if (!defaultModel || !admitted[defaultModel]) {
   defaultModel=nil;
   for (NSDictionary *item in items) {
    if (![item[@"lane"]isEqual:@"auto"]) continue;
    if (defaultModel && ![defaultModel isEqual:item[@"id"]]) { defaultModel=nil; break; }
    defaultModel=item[@"id"];
   }
  }
  return CGXAPIJSONSnapshot(@{@"items":admission,@"selectedModelId":defaultModel?:(id)NSNull.null},1024*1024);
 }
 if (!defaultModel) for (id value in categories.reverseObjectEnumerator) { NSDictionary *category=D(value); if ([category[@"disabled_by_admin"]isEqual:@YES]) continue; defaultModel=CategorySlug(category); if (defaultModel) break; }
 if (!defaultModel) for (id value in models) { defaultModel=Name(D(value)[@"slug"],128); if (defaultModel) break; }
 if (!defaultModel) defaultModel=@"auto"; // Exact TFzY fallback; never admitted without a real source row.
 return CGXAPIJSONSnapshot(@{@"dto":@{@"items":items},@"items":items,@"admission":@{@"items":admission,@"selectedModelId":NSNull.null},@"defaultModelId":defaultModel,@"versionOrder":versionOrder,@"versionSlugs":versionSlugs,@"temporary":@(temporary)},1024*1024);
}

NSDictionary *CGXModelConfiguration(id raw,BOOL temporary,NSError **error) {
 return ProjectModels(raw,temporary,NO,error);
}

NSDictionary *CGXChatModelCatalog(id raw,NSError **error) {
 if (![D(raw)[@"models"]isKindOfClass:NSArray.class]) return Fail(error,@"unknown_wire_shape");
 return ProjectModels(raw,NO,YES,error);
}

static BOOL AllowsEffort(NSDictionary *item,id effort) {
 if (!effort) return YES;
 for (NSDictionary *candidate in item[@"efforts"]) if ([candidate[@"id"]isEqual:effort]) return YES;
 return NO;
}
static NSDictionary *FindItem(NSArray *items,NSString *family,NSString *lane,id effort,NSArray *slugs) {
 if (slugs) {
  for (NSString *slug in slugs) for (NSDictionary *item in items) if ([item[@"id"]isEqual:slug] && [item[@"familyId"]isEqual:family] && [item[@"lane"]isEqual:lane] && AllowsEffort(item,effort)) return item;
 } else for (NSDictionary *item in items) if ([item[@"familyId"]isEqual:family] && [item[@"lane"]isEqual:lane] && AllowsEffort(item,effort)) return item;
 return nil;
}

NSDictionary *CGXConversationConfigurationResolveModel(NSDictionary *graph,NSDictionary *parameters,BOOL prefersAuto,BOOL paidEligible,NSError **error) {
 NSArray *items=Rows(D(graph)[@"items"],128); if (!D(graph) || !D(parameters) || !items || !Bool(graph[@"temporary"])) return Fail(error,@"unknown_wire_shape");
 NSDictionary *selected=nil; NSString *family=Present(parameters[@"versionId"]),*lane=Present(parameters[@"lane"]); id effort=Present(parameters[@"thinkingEffort"]);
 if (family) {
  if (!Text(family,128) || ![Lanes() containsObject:lane?:@""]) return Fail(error,@"invalid_request");
  NSArray *slugs=([lane isEqual:@"auto"]||[lane isEqual:@"instant"])?Rows(D(graph[@"versionSlugs"])[family],128):nil;
  selected=FindItem(items,family,lane,effort,slugs);
 } else {
  // mNEt uses the first eligible source version, not the first surviving lane
  // from a later version. If that version has no desired lane, use the default.
  NSArray *order=Rows(graph[@"versionOrder"],32); NSString *first=order.count?order[0]:(items.count?D(items[0])[@"familyId"]:nil);
  if (paidEligible && first) selected=FindItem(items,first,prefersAuto?@"auto":@"instant",nil,Rows(D(graph[@"versionSlugs"])[first],128));
  if (!selected) for (NSDictionary *item in items) if ([item[@"id"] isEqual:graph[@"defaultModelId"]]) { if (!selected || [item[@"familyId"] isEqual:@"latest"]) selected=item; }
 }
 if (!selected) return Fail(error,@"capability_unavailable");
 if (effort) { BOOL admitted=NO; for (NSDictionary *item in selected[@"efforts"]) if ([item[@"id"] isEqual:effort]) admitted=YES; if (!admitted) return Fail(error,@"capability_unavailable"); }
 return @{@"modelId":selected[@"id"],@"familyId":selected[@"familyId"],@"lane":selected[@"lane"],@"thinkingEffort":effort?:(id)NSNull.null,@"temporary":graph[@"temporary"]};
}

BOOL CGXModelPlanInputsValid(NSDictionary *selection,NSDictionary *parameters) {
 return D(selection) && D(parameters) && Text(selection[@"modelId"],128) && Bool(selection[@"temporary"]) && Text(parameters[@"text"],16000) &&
        (!Present(selection[@"thinkingEffort"]) || [Efforts()containsObject:selection[@"thinkingEffort"]]);
}
