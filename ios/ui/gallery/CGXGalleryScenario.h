// Named gallery scenarios (ChatGPTXKit only, CGX_UI_GALLERY=1). A scenario is a
// preset that lists, explicitly, the capabilities its examples show; pages ask
// CGXGalleryHas(capability) and never compare scenarios by order. Mirrors the
// chat presets of the prototype (design/uxui/js/presets.js, same IDs).
//
// IDs are stable and used by the switcher, routes (?scenario=<id>) and the stored
// choice (NSUserDefaults "CGXGalleryScenario"). The old numeric stage (route
// ?stage=6…10, stored "CGXFeatureStage") is read only at the compatibility
// boundary: CGXGalleryScenarioForLegacyStage().
#import <Foundation/Foundation.h>

typedef enum {
    // Reliable text
    CGXGalleryCapMarkdown,          // answers render Markdown (else plain text)
    CGXGalleryCapHoldMenu,          // “Copy | Select Text” hold menus, “Select Text” screen
    CGXGalleryCapSafeRetry,         // “!” / “?” badges with retry and history check
    CGXGalleryCapStop,              // “Stop” while an answer streams
    CGXGalleryCapDictation,         // microphone in the composer
    // Model, attachments, voice
    CGXGalleryCapModelPicker,       // model in the title (▾), model choice list
    CGXGalleryCapTemporaryChat,     // temporary chat toggle and graphite bar
    CGXGalleryCapEditMessage,       // “Edit” on own messages
    CGXGalleryCapAttachments,       // “+” with camera, photos, files; composer tray; bubble attachments
    CGXGalleryCapWebSearch,         // web search mode, answer sources
    CGXGalleryCapChatSearch,        // search field in the drawer
    CGXGalleryCapAnswerActions,     // copy and regenerate under an answer, answer versions
    CGXGalleryCapReasoning,         // reasoning steps while thinking and after
    CGXGalleryCapVoice,             // turn-by-turn voice, voice button instead of “Send”
    CGXGalleryCapDictationRecovery, // dictation cancel and failure states
    CGXGalleryCapTranslate,         // translate screen and drawer row
    CGXGalleryCapFileDownloads,     // file parts with download → open
    // Library and tools
    CGXGalleryCapCopyCode,          // “Copy” on code blocks
    CGXGalleryCapReadAloud,         // speak an answer, playback controls
    CGXGalleryCapSharing,           // share an answer, chat links
    CGXGalleryCapContinueAnswer,    // “Continue” on an interrupted answer
    CGXGalleryCapExpandComposer,    // “⤢” on a tall composer
    CGXGalleryCapLiveDictation,     // recognised text while dictating
    CGXGalleryCapRichParts,         // image, chart, research, app action, email, questions, report
    CGXGalleryCapLibrary,           // library screen, “From library”
    CGXGalleryCapProjects,          // projects in the drawer
    CGXGalleryCapChatManagement,    // pin and swipe to delete
    CGXGalleryCapAccountPlan,       // plan in the account header
    CGXGalleryCapImageViewer,       // full-screen image viewer
    CGXGalleryCapTranslateOptions,  // language choice and copy/share in translate
    CGXGalleryCapAccountSettings,   // grouped settings forms
    // All features
    CGXGalleryCapMoreActions,       // “More” under an answer
    CGXGalleryCapPDFExport,         // save research and reports as PDF
    CGXGalleryCapMailSend,          // send an email draft
    CGXGalleryCapImagesAndGPTs,     // images and GPTs screens and drawer rows
    CGXGalleryCapScheduledTasks,    // tasks in the drawer
    CGXGalleryCapLockedChats,       // locked chats with a PIN
    CGXGalleryCapNewProject,        // create a project from the drawer
    CGXGalleryCapGlobalSearch,      // “Search everywhere”
    CGXGalleryCapSignUp,            // sign-up on the welcome screen
    CGXGalleryCapVoiceTranscript,   // voice transcript, settings and limit
    CGXGalleryCapScanner,           // document scanner
    CGXGalleryCapImageTools,        // open an answer image in the viewer, edit it
    CGXGalleryCapLibraryOrganize,   // library folders, favorites, deleted, grid
    CGXGalleryCapExtraModes,        // audio and work modes in “+”
    CGXGalleryCapCount
} CGXGalleryCapability;

#ifdef __cplusplus
extern "C" {
#endif
extern NSString *const CGXGalleryScenarioDidChangeNotification;
NSArray *CGXGalleryScenarioIDs(void);                    // switcher order: core, text, media, tools, full
NSString *CGXGalleryScenarioCurrent(void);               // stored choice, else the default (media)
void CGXGallerySetScenario(NSString *scenarioID);        // unknown IDs are ignored; stores and posts
NSString *CGXGalleryScenarioShortTitle(NSString *scenarioID); // segment title (“Tools”)
NSString *CGXGalleryScenarioTitle(NSString *scenarioID);      // full title (“Library and tools”)
BOOL CGXGalleryScenarioHas(NSString *scenarioID, CGXGalleryCapability capability);
BOOL CGXGalleryHas(CGXGalleryCapability capability);      // in the current scenario
// Compatibility boundary: 10 → core, 9 → text, 8 → media, 7 → tools, 6 → full.
// Values outside 6…10 are clamped first, as the old stage switch did.
NSString *CGXGalleryScenarioForLegacyStage(int stage);
#ifdef __cplusplus
}
#endif
