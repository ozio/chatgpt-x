#import "CGXCodexAutomations.h"

typedef struct { NSString *s; NSUInteger i, n; int depth; } TOMLScan;

static unichar Peek(TOMLScan *t, NSUInteger k) { return t->i + k < t->n ? [t->s characterAtIndex:t->i + k] : 0; }
static BOOL Starts(TOMLScan *t, NSString *x) { return t->i + x.length <= t->n && [[t->s substringWithRange:NSMakeRange(t->i, x.length)] isEqualToString:x]; }
static void Spaces(TOMLScan *t) { while (t->i < t->n && (Peek(t, 0) == ' ' || Peek(t, 0) == '\t')) t->i++; }
// Whitespace, newlines and comments between array or table items.
static void Gaps(TOMLScan *t) {
    for (;;) {
        unichar c = Peek(t, 0);
        if (c == ' ' || c == '\t' || c == '\r' || c == '\n') t->i++;
        else if (c == '#') { while (t->i < t->n && Peek(t, 0) != '\n') t->i++; }
        else return;
    }
}
static id Value(TOMLScan *t);

static NSString *Basic(TOMLScan *t, BOOL multi) {
    NSMutableString *out = [NSMutableString string];
    t->i += multi ? 3 : 1;
    if (multi && Peek(t, 0) == '\r') t->i++;
    if (multi && Peek(t, 0) == '\n') t->i++;
    while (t->i < t->n) {
        unichar c = Peek(t, 0);
        if (multi ? Starts(t, @"\"\"\"") : c == '"') { t->i += multi ? 3 : 1; return out; }
        if (!multi && (c == '\n' || c == '\r')) return nil;
        if (c != '\\') { [out appendFormat:@"%C", c]; t->i++; continue; }
        unichar e = Peek(t, 1); t->i += 2;
        switch (e) {
            case 'n': [out appendString:@"\n"]; break;
            case 't': [out appendString:@"\t"]; break;
            case 'r': [out appendString:@"\r"]; break;
            case 'b': [out appendString:@"\b"]; break;
            case 'f': [out appendString:@"\f"]; break;
            case '"': [out appendString:@"\""]; break;
            case '\\': [out appendString:@"\\"]; break;
            case 'u': case 'U': {
                NSUInteger len = e == 'u' ? 4 : 8; if (t->i + len > t->n) return nil;
                unsigned code = 0; NSScanner *sc = [NSScanner scannerWithString:[t->s substringWithRange:NSMakeRange(t->i, len)]];
                if (![sc scanHexInt:&code] || !sc.isAtEnd) return nil; t->i += len;
                if (code > 0xFFFF) { code -= 0x10000; unichar pair[2] = { (unichar)(0xD800 + (code >> 10)), (unichar)(0xDC00 + (code & 0x3FF)) }; [out appendString:[NSString stringWithCharacters:pair length:2]]; }
                else { unichar u = (unichar)code; [out appendString:[NSString stringWithCharacters:&u length:1]]; }
                break;
            }
            case '\n': case '\r': case ' ': case '\t':
                if (!multi) return nil;
                while (t->i < t->n && (Peek(t, 0) == ' ' || Peek(t, 0) == '\t' || Peek(t, 0) == '\n' || Peek(t, 0) == '\r')) t->i++;
                break;
            default: return nil;
        }
    }
    return nil;
}
static NSString *Literal(TOMLScan *t, BOOL multi) {
    t->i += multi ? 3 : 1;
    if (multi && Peek(t, 0) == '\n') t->i++;
    NSUInteger start = t->i;
    while (t->i < t->n) {
        if (multi ? Starts(t, @"'''") : Peek(t, 0) == '\'') { NSString *v = [t->s substringWithRange:NSMakeRange(start, t->i - start)]; t->i += multi ? 3 : 1; return v; }
        if (!multi && Peek(t, 0) == '\n') return nil;
        t->i++;
    }
    return nil;
}
static NSString *Key(TOMLScan *t) {
    unichar c = Peek(t, 0);
    if (c == '"') return Basic(t, NO);
    if (c == '\'') return Literal(t, NO);
    NSUInteger start = t->i;
    while (t->i < t->n) { c = Peek(t, 0); if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' || c == '-') t->i++; else break; }
    return t->i > start ? [t->s substringWithRange:NSMakeRange(start, t->i - start)] : nil;
}
static id Scalar(TOMLScan *t) {
    NSUInteger start = t->i;
    while (t->i < t->n) { unichar c = Peek(t, 0); if (c == ',' || c == ']' || c == '}' || c == '\n' || c == '\r' || c == '#' || c == ' ' || c == '\t') break; t->i++; }
    NSString *w = [[t->s substringWithRange:NSMakeRange(start, t->i - start)] stringByReplacingOccurrencesOfString:@"_" withString:@""];
    if ([w isEqualToString:@"true"]) return [NSNumber numberWithBool:YES];
    if ([w isEqualToString:@"false"]) return [NSNumber numberWithBool:NO];
    NSScanner *sc = [NSScanner scannerWithString:w]; long long n = 0; double d = 0;
    if ([sc scanLongLong:&n] && sc.isAtEnd) return [NSNumber numberWithLongLong:n];
    sc = [NSScanner scannerWithString:w];
    if (w.length && [sc scanDouble:&d] && sc.isAtEnd) return [NSNumber numberWithDouble:d];
    return w.length ? w : nil; // dates and other bare values stay text
}
static NSDictionary *Inline(TOMLScan *t) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary]; t->i++;
    Spaces(t); if (Peek(t, 0) == '}') { t->i++; return d; }
    for (;;) {
        Spaces(t); NSString *k = Key(t); Spaces(t);
        if (!k || Peek(t, 0) != '=') return nil; t->i++; Spaces(t);
        id v = Value(t); if (!v) return nil; [d setObject:v forKey:k]; Spaces(t);
        if (Peek(t, 0) == ',') { t->i++; continue; }
        if (Peek(t, 0) == '}') { t->i++; return d; }
        return nil;
    }
}
static NSArray *Array(TOMLScan *t) {
    NSMutableArray *a = [NSMutableArray array]; t->i++;
    for (;;) {
        Gaps(t); if (Peek(t, 0) == ']') { t->i++; return a; }
        id v = Value(t); if (!v || a.count >= 256) return nil; [a addObject:v]; Gaps(t);
        if (Peek(t, 0) == ',') { t->i++; continue; }
        if (Peek(t, 0) == ']') { t->i++; return a; }
        return nil;
    }
}
static id Value(TOMLScan *t) {
    if (++t->depth > 6) return nil;
    id v = nil; unichar c = Peek(t, 0);
    if (Starts(t, @"\"\"\"")) v = Basic(t, YES);
    else if (c == '"') v = Basic(t, NO);
    else if (Starts(t, @"'''")) v = Literal(t, YES);
    else if (c == '\'') v = Literal(t, NO);
    else if (c == '[') v = Array(t);
    else if (c == '{') v = Inline(t);
    else v = Scalar(t);
    t->depth--; return v;
}

NSDictionary *CGXCodexParseTOML(NSString *text) {
    if (![text isKindOfClass:NSString.class] || text.length > 65536) return nil;
    TOMLScan t = { text, 0, text.length, 0 };
    NSMutableDictionary *root = [NSMutableDictionary dictionary], *table = root;
    for (;;) {
        Gaps(&t); if (t.i >= t.n) return root;
        if (Peek(&t, 0) == '[') {
            // [table]: values below it go into a nested dictionary (array tables are not used).
            t.i++; if (Peek(&t, 0) == '[') return nil; Spaces(&t); NSString *name = Key(&t); Spaces(&t);
            if (!name || Peek(&t, 0) != ']') return nil; t.i++;
            table = [NSMutableDictionary dictionary]; [root setObject:table forKey:name];
        } else {
            NSString *k = Key(&t); Spaces(&t);
            if (!k || Peek(&t, 0) != '=') return nil; t.i++; Spaces(&t);
            id v = Value(&t); if (!v) return nil; [table setObject:v forKey:k];
        }
        Spaces(&t); if (Peek(&t, 0) == '#') while (t.i < t.n && Peek(&t, 0) != '\n') t.i++;
        unichar c = Peek(&t, 0); if (c && c != '\n' && c != '\r') return nil;
    }
}

static NSString *Str(id v, NSUInteger max) { return [v isKindOfClass:NSString.class] && [v length] && [v length] <= max ? v : nil; }

NSDictionary *CGXCodexAutomationRecord(NSDictionary *toml, NSString *folder) {
    if (![toml isKindOfClass:NSDictionary.class]) return nil;
    NSString *ident = Str(toml[@"id"], 128) ?: Str(folder, 128), *name = Str(toml[@"name"], 512), *kind = Str(toml[@"kind"], 32), *status = Str(toml[@"status"], 32), *rrule = Str(toml[@"rrule"], 1024);
    if (!ident || !name || !kind || !status || !rrule) return nil;
    if ([status isEqualToString:@"DISABLED"]) status = @"PAUSED";
    NSMutableDictionary *r = [NSMutableDictionary dictionaryWithObjectsAndKeys:ident, @"id", name, @"name", kind, @"kind", status, @"status", rrule, @"rrule", nil];
    NSString *prompt = [toml[@"prompt"] isKindOfClass:NSString.class] ? toml[@"prompt"] : @"";
    r[@"prompt"] = prompt.length > 4000 ? [[prompt substringToIndex:[prompt rangeOfComposedCharacterSequenceAtIndex:4000].location] stringByAppendingString:@"…"] : prompt;
    for (NSString *k in @[@"model", @"reasoning_effort", @"target_thread_id", @"execution_environment", @"notification_policy"]) { NSString *v = Str(toml[k], 256); if (v) r[k] = v; }
    NSMutableArray *cwds = [NSMutableArray array];
    if ([toml[@"cwds"] isKindOfClass:NSArray.class]) for (id c in toml[@"cwds"]) if (Str(c, 4096) && [c hasPrefix:@"/"] && cwds.count < 16) [cwds addObject:c];
    r[@"cwds"] = cwds;
    NSDictionary *target = [toml[@"target"] isKindOfClass:NSDictionary.class] ? toml[@"target"] : nil;
    if (Str(target[@"type"], 32)) r[@"target_type"] = target[@"type"];
    if (Str(target[@"project_id"], 256)) r[@"project_id"] = target[@"project_id"];
    for (NSString *k in @[@"created_at", @"updated_at"]) if ([toml[k] isKindOfClass:NSNumber.class]) r[k] = toml[k];
    return r;
}

NSDictionary *CGXCodexParseRRule(NSString *rrule) {
    if (![rrule isKindOfClass:NSString.class] || rrule.length > 1024) return nil;
    NSString *s = [rrule hasPrefix:@"RRULE:"] ? [rrule substringFromIndex:6] : rrule;
    NSMutableDictionary *r = [NSMutableDictionary dictionary];
    NSSet *lists = [NSSet setWithObjects:@"BYDAY", @"BYHOUR", @"BYMINUTE", @"BYMONTHDAY", @"BYMONTH", @"BYSECOND", nil];
    for (NSString *part in [s componentsSeparatedByString:@";"]) {
        NSRange eq = [part rangeOfString:@"="]; if (eq.location == NSNotFound) continue;
        NSString *k = [[part substringToIndex:eq.location] uppercaseString], *v = [part substringFromIndex:eq.location + 1];
        if ([lists containsObject:k]) {
            NSMutableArray *a = [NSMutableArray array];
            for (NSString *x in [v componentsSeparatedByString:@","]) if (x.length) [a addObject:[k isEqualToString:@"BYDAY"] ? x.uppercaseString : (id)[NSNumber numberWithInteger:x.integerValue]];
            r[k] = a;
        } else if ([k isEqualToString:@"INTERVAL"] || [k isEqualToString:@"COUNT"]) r[k] = [NSNumber numberWithInteger:v.integerValue];
        else r[k] = v.uppercaseString;
    }
    return r[@"FREQ"] ? r : nil;
}
