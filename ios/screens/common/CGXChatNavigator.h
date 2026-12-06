#import <Foundation/Foundation.h>

// Implemented by CGXChatRootController: navigation that only the window root can do.
@protocol CGXChatNavigator <NSObject>
- (void)chatOpenConversation:(NSString *)identifier title:(NSString *)title;          // existing history.get path
- (void)chatConversation:(NSString *)identifier changed:(NSString *)change;            // renamed|pinned|archived|unarchived|deleted|moved
- (BOOL)chatAttachLibraryDraft:(NSDictionary *)draft item:(NSDictionary *)item;       // library.attach Draft → current composer
- (NSString *)chatCurrentDraftId;                                                      // the open chat's prepared draft, or nil
- (void)chatComposeText:(NSString *)text;                                              // route compose?text=…: into the field, never sent
- (void)chatOpenProject:(NSString *)projectId;
- (void)chatNewChatInProject:(NSDictionary *)project;                                  // projects.newDraft/send path
- (void)chatShowHome;                                                                   // route home: back to the open chat (draft kept), never a new chat
- (void)chatRouteToConversation:(NSString *)identifier;                                // route conversation: refused while the open chat has an unsent draft/files
@optional
- (void)chatNewChatWithGPT:(NSDictionary *)gpt;                                        // a new chat whose messages go to this GPT (gpts.send)
- (void)chatOpenLibraryItem:(NSString *)libraryItemId;                                  // a file found by the global search
@end
