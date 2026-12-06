// Library management entry points beyond CGXAccountFeatureNavigation.h.
#import "../common/CGXChatNavigator.h"
#import <UIKit/UIKit.h>
#import "../../api/CGXAPICore.h"

#ifdef __cplusplus
extern "C" {
#endif
// A Library file found by the global search (libraryItemId): the node card of the Library
// browser (library.node.get {id, kind:"file"}) with the same actions (rename, move, favorite,
// delete), each only when granted and the node can be changed. nil when library.node.get is
// not callable or the ID is not a string.
UIViewController *CGXCreateLibraryItem(CGXAPICore *core, NSString *libraryItemId, id<CGXChatNavigator> navigator);
#ifdef __cplusplus
}
#endif
