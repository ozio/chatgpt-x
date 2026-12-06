#import "CGXLibraryPresentation.h"
#import "../../localization/CGXLocalization.h"

static NSString *Str(id v, NSUInteger max) { return [v isKindOfClass:NSString.class] && [v length] && [v length] <= max ? v : nil; }
static NSString *Trim(NSString *s) { return [s isKindOfClass:NSString.class] ? [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @""; }
static id OrNull(id v) { return v ?: (id)NSNull.null; }

NSArray *CGXLibraryCategories(void) { return @[@"images", @"documents", @"spreadsheets", @"presentations", @"pdfs"]; }
NSArray *CGXLibrarySources(void) { return @[@"uploaded", @"generated"]; }
NSString *CGXLibraryCategoryTitle(NSString *c) {
    if ([c isEqual:@"images"]) return CGXL(@"Images");
    if ([c isEqual:@"documents"]) return CGXL(@"Documents");
    if ([c isEqual:@"spreadsheets"]) return CGXL(@"Spreadsheets");
    if ([c isEqual:@"presentations"]) return CGXL(@"Presentations");
    if ([c isEqual:@"pdfs"]) return CGXL(@"PDF files");
    return CGXL(@"All types");
}
NSString *CGXLibrarySourceTitle(NSString *s) {
    if ([s isEqual:@"uploaded"]) return CGXL(@"Uploaded by you");
    if ([s isEqual:@"generated"]) return CGXL(@"Created by ChatGPT");
    return CGXL(@"All sources");
}

NSDictionary *CGXLibraryBrowseParameters(NSString *directoryId, NSString *query, NSString *category, NSString *source) {
    if (directoryId && !Str(directoryId, 128)) return nil;
    NSString *q = Trim(query) ?: @""; if (q.length > 256) q = [q substringToIndex:256];
    id c = category && [CGXLibraryCategories() containsObject:category] ? category : (id)NSNull.null;
    id s = source && [CGXLibrarySources() containsObject:source] ? source : (id)NSNull.null;
    NSMutableDictionary *p = [NSMutableDictionary dictionary];
    p[@"directoryId"] = OrNull(directoryId); p[@"query"] = q; p[@"category"] = c; p[@"source"] = s; p[@"includeHidden"] = @NO;
    return p;
}
NSArray *CGXLibraryProviders(void) { return @[@"google_drive", @"box", @"dropbox", @"sharepoint", @"onedrive"]; }
NSDictionary *CGXLibraryMountedBrowseParameters(NSString *provider, NSString *directoryId) {
    NSString *d = Str(directoryId, 4096);
    if (!provider || ![CGXLibraryProviders() containsObject:provider] || !d) return nil;
    return [NSDictionary dictionaryWithObjectsAndKeys:provider, @"provider", d, @"directoryId", nil];
}
NSDictionary *CGXLibraryMountedSearchParameters(NSString *provider, NSString *query) {
    NSString *q = Trim(query);
    if (!provider || ![CGXLibraryProviders() containsObject:provider] || !q.length) return nil;
    if (q.length > 256) q = [q substringToIndex:256];
    return [NSDictionary dictionaryWithObjectsAndKeys:provider, @"provider", q, @"query", nil];
}
NSDictionary *CGXLibraryFavoriteParameters(NSString *nodeId, BOOL favorited) {
    return Str(nodeId, 128) ? @{@"id": nodeId, @"isFavorited": @(favorited)} : nil;
}

NSDictionary *CGXLibraryNode(id raw) {
    if (![raw isKindOfClass:NSDictionary.class] || !Str(raw[@"id"], 4096) || ![@[@"file", @"directory"] containsObject:raw[@"kind"] ?: @""] || ![raw[@"name"] isKindOfClass:NSString.class]) return nil;
    return raw;
}
BOOL CGXLibraryIsFolder(NSDictionary *n) { return [n[@"kind"] isEqual:@"directory"]; }
BOOL CGXLibraryIsPicture(NSDictionary *n) { return !CGXLibraryIsFolder(n) && [Str(n[@"mediaType"], 128) hasPrefix:@"image/"]; }
NSString *CGXLibraryNodeGlyph(NSDictionary *n) { return CGXLibraryIsFolder(n) ? @"folder" : CGXLibraryIsPicture(n) ? @"photo" : @"file"; }
NSString *CGXLibraryKindTitle(NSDictionary *n) {
    if (CGXLibraryIsFolder(n)) return CGXL(@"Folder");
    NSString *m = [Str(n[@"mediaType"], 128) lowercaseString];
    if ([m hasPrefix:@"image/"]) return CGXL(@"Image");
    if ([m isEqual:@"application/pdf"]) return CGXL(@"PDF");
    if ([m rangeOfString:@"sheet"].location != NSNotFound || [m rangeOfString:@"excel"].location != NSNotFound || [m isEqual:@"text/csv"]) return CGXL(@"Spreadsheet");
    if ([m hasPrefix:@"text/"] || [m rangeOfString:@"document"].location != NSNotFound || [m rangeOfString:@"msword"].location != NSNotFound) return CGXL(@"Document");
    if ([m rangeOfString:@"presentation"].location != NSNotFound || [m rangeOfString:@"powerpoint"].location != NSNotFound) return CGXL(@"Presentation");
    return CGXL(@"File");
}
NSString *CGXLibraryAccessTitle(NSString *a) {
    if ([a isEqual:@"owned"]) return CGXL(@"Yours");
    if ([a isEqual:@"shared"]) return CGXL(@"Shared with you");
    if ([a isEqual:@"mounted"]) return CGXL(@"Connected source");
    return CGXL(@"Unknown");
}
BOOL CGXLibraryCanMutate(NSDictionary *n) {
    return CGXLibraryNode(n) && [n[@"canMutate"] isEqual:@YES] && ![n[@"isRoot"] isEqual:@YES] && ![n[@"access"] isEqual:@"shared"] && ![n[@"access"] isEqual:@"mounted"];
}
NSString *CGXLibraryPathText(NSArray *items) {
    NSMutableArray *names = [NSMutableArray arrayWithObject:CGXL(@"Library")];
    for (NSDictionary *n in [items isKindOfClass:NSArray.class] ? items : @[]) {
        if (!CGXLibraryNode(n) || [n[@"isRoot"] isEqual:@YES]) continue;
        [names addObject:Str(n[@"name"], 240) ?: CGXL(@"Untitled")];
    }
    return [names componentsJoinedByString:@" › "];
}

NSString *CGXLibraryMoveProblem(NSDictionary *node, id destination, NSArray *path) {
    if (!CGXLibraryCanMutate(node)) return CGXL(@"This item cannot be moved from ChatGPT X.");
    NSString *dest = destination == NSNull.null ? nil : Str(destination, 128);
    if (destination && destination != NSNull.null && !dest) return CGXL(@"The destination folder could not be checked.");
    NSString *parent = Str(node[@"parentId"], 4096);
    if (CGXLibraryIsFolder(node) && [dest isEqual:node[@"id"]]) return CGXL(@"A folder cannot be moved into itself.");
    if ((!dest && !parent) || (dest && [dest isEqual:parent])) return CGXL(@"It is already in this folder.");
    if (!dest) return nil; // the top level of the Library
    NSDictionary *last = [path isKindOfClass:NSArray.class] && path.count ? CGXLibraryNode(path.lastObject) : nil;
    if (![last[@"id"] isEqual:dest] || !CGXLibraryIsFolder(last)) return CGXL(@"The destination folder could not be checked.");
    if (CGXLibraryIsFolder(node)) for (NSDictionary *n in path) if ([n isKindOfClass:NSDictionary.class] && [n[@"id"] isEqual:node[@"id"]]) return CGXL(@"A folder cannot be moved into a folder inside it.");
    return nil;
}
NSString *CGXLibraryName(NSString *text, NSString **problem) {
    NSString *t = Trim(text), *why = nil;
    if (!t.length) why = CGXL(@"Enter a name.");
    else if (t.length > 240) why = CGXL(@"The name is too long.");
    else if ([t rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/\\\n\r\t"]].location != NSNotFound) why = CGXL(@"The name cannot contain slashes or line breaks.");
    if (why) { if (problem) *problem = why; return nil; }
    return t;
}

NSString *CGXLibraryProviderOfId(NSString *nodeId) {
    if (![Str(nodeId, 4096) hasPrefix:@"external-"]) return nil;
    NSString *rest = [nodeId substringFromIndex:9]; NSRange colon = [rest rangeOfString:@":"]; if (colon.location == NSNotFound) return nil;
    NSString *slug = [rest substringToIndex:colon.location]; NSString *p = [slug isEqual:@"gdrive"] ? @"google_drive" : slug;
    return [CGXLibraryProviders() containsObject:p] && ![slug isEqual:@"google_drive"] ? p : nil;
}
NSString *CGXLibraryProviderTitle(NSString *p) {
    if ([p isEqual:@"google_drive"]) return @"Google Drive";
    if ([p isEqual:@"box"]) return @"Box";
    if ([p isEqual:@"dropbox"]) return @"Dropbox";
    if ([p isEqual:@"sharepoint"]) return @"SharePoint";
    if ([p isEqual:@"onedrive"]) return @"OneDrive";
    return CGXL(@"Unknown source");
}
NSArray *CGXLibraryFavoriteKinds(void) { return @[@"file", @"assistant_response", @"place", @"product", @"image", @"other"]; }
NSString *CGXLibraryFavoriteKindTitle(NSString *k) {
    if ([k isEqual:@"file"]) return CGXL(@"Files");
    if ([k isEqual:@"assistant_response"]) return CGXL(@"Saved answers");
    if ([k isEqual:@"place"]) return CGXL(@"Places");
    if ([k isEqual:@"product"]) return CGXL(@"Products");
    if ([k isEqual:@"image"]) return CGXL(@"Images");
    if ([k isEqual:@"other"]) return CGXL(@"Other");
    return CGXL(@"All");
}
NSString *CGXLibraryFavoriteKindGlyph(NSString *k) {
    if ([k isEqual:@"file"]) return @"file";
    if ([k isEqual:@"assistant_response"]) return @"text";
    if ([k isEqual:@"place"]) return @"location";
    if ([k isEqual:@"product"]) return @"bag";
    if ([k isEqual:@"image"]) return @"photo";
    return @"star";
}
