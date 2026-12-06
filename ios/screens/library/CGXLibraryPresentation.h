// Library file, folder and source presentation.
#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif
// Filter values of library.browse (service values, in menu order).
NSArray *CGXLibraryCategories(void);   // images documents spreadsheets presentations pdfs
NSArray *CGXLibrarySources(void);      // uploaded generated
NSString *CGXLibraryCategoryTitle(NSString *category); // nil → «All types»
NSString *CGXLibrarySourceTitle(NSString *source);     // nil → «All sources»
// library.browse parameters WITHOUT pageToken (CGXOperationPager adds it): {directoryId (id|null),
// query (trimmed, ≤256, "" when none), category (|null), source (|null), includeHidden: NO}.
// An unknown category/source becomes null; an invalid directory ID → nil.
NSDictionary *CGXLibraryBrowseParameters(NSString *directoryId, NSString *query, NSString *category, NSString *source);
// library.mounted.browse without pageToken {provider, directoryId}; library.mounted.search
// {provider, query}. nil: provider not one of the five / missing directory / empty query.
NSDictionary *CGXLibraryMountedBrowseParameters(NSString *provider, NSString *directoryId);
NSDictionary *CGXLibraryMountedSearchParameters(NSString *provider, NSString *query);
// library.favorite.set without operationId: {id, isFavorited}; nil for an invalid ID.
NSDictionary *CGXLibraryFavoriteParameters(NSString *nodeId, BOOL favorited);

// A validated WorkspaceCollectionNode (id, kind file|directory, name present) or nil.
NSDictionary *CGXLibraryNode(id raw);
BOOL CGXLibraryIsFolder(NSDictionary *node);
BOOL CGXLibraryIsPicture(NSDictionary *node);          // mediaType image/*
NSString *CGXLibraryNodeGlyph(NSDictionary *node);     // folder | photo | file
NSString *CGXLibraryKindTitle(NSDictionary *node);     // «Folder», «Image», «PDF», «File»…
NSString *CGXLibraryAccessTitle(NSString *access);     // Yours / Shared with you / Connected source / Unknown
// Remote changes of this node may be offered: canMutate YES, not shared/mounted, not a root.
BOOL CGXLibraryCanMutate(NSDictionary *node);
// «Library › A › B» from library.folder.path items (root nodes are not repeated).
NSString *CGXLibraryPathText(NSArray *pathItems);

// «Move to folder…»: nil when node may be moved to destinationId (nil/NSNull: the top level of
// the Library), else a localized reason. destinationPath: the FRESH library.folder.path items of
// a non-null destination (its last item must be that destination); a folder is refused into
// itself or any folder inside it; the current parent is refused as «already there».
NSString *CGXLibraryMoveProblem(NSDictionary *node, id destinationId, NSArray *destinationPath);
// Folder/item name for library.folder.create / library.node.rename: trimmed, 1…240 UTF-16
// units, no line breaks or slashes; nil with *problem (localized) otherwise.
NSString *CGXLibraryName(NSString *text, NSString **problem);

// Connected sources: provider of an external node ID (external-gdrive:… → google_drive), or nil.
NSString *CGXLibraryProviderOfId(NSString *nodeId);
NSArray *CGXLibraryProviders(void);                     // google_drive box dropbox sharepoint onedrive
NSString *CGXLibraryProviderTitle(NSString *provider);  // product names (not translated)
// library.favorites.list item kinds.
NSString *CGXLibraryFavoriteKindTitle(NSString *kind);  // nil → «All»
NSString *CGXLibraryFavoriteKindGlyph(NSString *kind);
NSArray *CGXLibraryFavoriteKinds(void);                 // file assistant_response place product image other
#ifdef __cplusplus
}
#endif
