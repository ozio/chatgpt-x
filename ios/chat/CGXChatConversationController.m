#import "CGXIncident.h"
#import "../api/CGXAPISchema.h"
#import "CGXChatRemoteImages.h"
#import "../api/CGXAPIWire.h"
#import "../screens/conversation-catalog/CGXConversationActions.h"
#import "CGXImageViewerController.h"
#import "CGXVisualAnswerView.h"
#import "../screens/common/CGXOperationAccess.h"
#import "../screens/attachments/CGXAttachmentDownloads.h"
#import "../screens/attachments/CGXAttachmentViews.h"
#import "../screens/attachments/CGXDraftAttachments.h"
#import "../screens/attachments/CGXFilePresentation.h"
#import "../screens/common/CGXActionSheet.h"
#import "../screens/common/CGXChatCapabilities.h"
#import "../screens/common/CGXChatModelDelegate.h"
#import "../screens/conversation-catalog/CGXConversationSourceRows.h"
#import "../screens/generation/CGXGenerationPresentation.h"
#import "../screens/models/CGXModelCatalog.h"
#import "../screens/models/CGXModelPicker.h"
#import "../screens/translation/CGXTranslateController.h"
#import "voice/CGXVoiceConversationController.h"
#import "CGXInstalledState.h"
#import "../screens/conversation-interactions/CGXConversationExtensionActions.h"
#import "../screens/conversation-interactions/CGXFollowUpShelf.h"
// Conversation screen assembled from the ChatGPT X UI kit (ios/ui): jade title
// with the real send status lamp, linen message list (reused cells, cached row
// heights), Messages-style composer with inline dictation, honest delivery
// badges and banners. Feature slots follow what this build can really do;
// nothing appears as a disabled "soon" control.
#import "../localization/CGXLocalization.h"
#import "CGXChatConversationController.h"
#import "CGXChatUIState.h"
#import "CGXChatScreens.h"
#import "../screens/generation/CGXGenerationActions.h"
#import "../screens/messages/CGXMessagePresentation.h"
#import "../screens/dictation/CGXDictationModel.h"
#import "../screens/messages/CGXMessageTextController.h"
#import "../screens/conversation-interactions/CGXConversationInteractions.h"
#import "../screens/conversation-interactions/CGXConversationFeatureActions.h"
#import "../core/CGXContent.h"
#import <objc/runtime.h>
#import "CGXTaskPartView.h"
#import "CGXChartViewController.h"
// Eligible answers still return 404 on the separate suggestions route.
// Follow-ups embedded in the answer work independently.
static const BOOL CGXEnableFollowUpShelf = NO;
static char CGXChatFileKey; // an answer file's view → its file row ({fileId, name, sandboxPath?})
static const NSInteger CGXChatRunCardTag=7410; // a code run's card: above the answer's text
#import "CGXImagePartView.h"
#import "CGXTheme.h"
#import "CGXRevealController.h"
#import "CGXGlyph.h"
#import "CGXTitleView.h"
#import "CGXBannerView.h"
#import "CGXUserMessageView.h"
#import "CGXMarkdownView.h"
#import "CGXAnswerCardView.h"
#import "CGXComposerView.h"
#import "CGXEmptyChatView.h"
#import "CGXPartPlaceholderView.h"
#import "CGXHUD.h"
#import "CGXButton.h"
#import "CGXActivitySheet.h"
#import "CGXFilePartView.h"
#import "CGXRefreshControl.h"
#import "CGXScrollToBottomButton.h"
#import "CGXBottomRefreshView.h"
#import "CGXChatFavicons.h"
#import "CGXChatPictureActions.h"
#ifdef CGX_PERF_PROBE
#import "CGXChatPerfProbe.h"
// Spans of render: and of a row's measuring, sampled by the probe (docs/performance.md); empty elsewhere.
#define PSPAN0 CFAbsoluteTime _ps=CFAbsoluteTimeGetCurrent();
#define PSPAN(k) {CFAbsoluteTime _n=CFAbsoluteTimeGetCurrent();CGXPerfProbeSample(k,_n-_ps);_ps=_n;}
#else
#define PSPAN0
#define PSPAN(k)
#endif

enum { CGXSheetRetry = 1, CGXSheetCheck, CGXSheetLink, CGXSheetMore, CGXSheetSources };
// Implemented in CGXConversationInteractions.m: the row's image preview states (pure reads, nil without images).
@interface CGXConversationInteractions(CGXChatImagePreviewRevision)
- (NSString*)imagePreviewRevisionForRow:(NSDictionary*)row;
@end

#pragma mark - Cell

@interface CGXChatMessageCell:UITableViewCell{UIView*_item;}
@property(nonatomic,retain)UIView*item;
@end
@implementation CGXChatMessageCell
@synthesize item=_item;
- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString*)identifier{if((self=[super initWithStyle:style reuseIdentifier:identifier])){self.selectionStyle=UITableViewCellSelectionStyleNone;self.backgroundColor=UIColor.clearColor;self.contentView.backgroundColor=UIColor.clearColor;self.backgroundView=[[[UIView alloc]init]autorelease];self.backgroundView.backgroundColor=UIColor.clearColor;}return self;}
// Answer cards move between cells as rows shift, so the item this cell remembers may
// already sit in another cell: remove it only from this cell, and re-add an item that
// was taken away. Removing it blindly blanked the answer in the cell now showing it.
- (void)setItem:(UIView*)item{if(item==_item&&(!item||item.superview==self.contentView))return;if(_item!=item&&_item.superview==self.contentView)[_item removeFromSuperview];UIView*old=_item;_item=[item retain];[old release];if(item&&item.superview!=self.contentView){[item removeFromSuperview];[self.contentView addSubview:item];}[self setNeedsLayout];}
- (void)layoutSubviews{[super layoutSubviews];_item.frame=self.contentView.bounds;}
- (void)dealloc{[_item release];[super dealloc];}
@end

#pragma mark - Controller

@interface CGXChatConversationController()<UITableViewDataSource,UITableViewDelegate,UIActionSheetDelegate,UIPopoverControllerDelegate,UIDocumentInteractionControllerDelegate,CGXComposerViewDelegate,CGXAnswerCardViewDelegate,CGXUserMessageViewDelegate,CGXCodeBlockViewDelegate,CGXDictationModelDelegate,CGXActivitySheetDelegate,CGXChatModelDelegate,CGXConversationInteractionHost,CGXVoiceConversationHost>{
 CGXAPICore*_core;CGXChatConversationState*_state;CGXGenerationActions*_actions;CGXDictationModel*_dictation;
 id<CGXChatConversationHost>_host;NSString*_conversationTitle;NSDictionary*_summary;
 UITableView*_table;CGXRefreshControl*_refresh;CGXBottomRefreshView*_bottomRefresh;CGXScrollToBottomButton*_toBottom;NSString*_lastRowSignature;CFMutableSetRef _configuredRows;CGXComposerView*_composer;CGXTitleView*_titleView;CGXBannerView*_banner;CGXEmptyChatView*_empty;
 CGXAnswerCardView*_measureCard;CGXUserMessageView*_measureUser;NSMutableDictionary*_heights;NSMutableSet*_reasoningOpen;CGFloat _heightsWidth;
 NSArray*_rows;id<CGXAPITask>_request,_stopRequest;NSUInteger _epoch,_stopEpoch;NSString*_notice,*_stopIssue;
 NSDictionary *_sendReport;
 NSString *_incidentOperation;
 CGFloat _keyboardHeight;CGRect _keyboardFrame;NSUInteger _editorEpoch;BOOL _busy,_draftPrepared,_sendRequested,_sessionReady,_disposed,_stickToBottom,_stopped,_dictationDone,_dictationInserted;
 NSUInteger _windowStart;BOOL _windowSet;NSMutableDictionary*_cards,*_visualRevisions,*_partCache;CGXImagePartView*_imageMaking;double _imageMakingSince;UIDocumentInteractionController*_fileOpen;NSString*_fileOpenFolder;BOOL _fileOpenSending;NSMutableArray*_cardOrder;NSMutableArray*_rowHeights; // per-row heights of _rows (NSNull: not measured yet)
 NSDictionary*_pendingRecovery;NSString*_recoveryOperation;BOOL _recoveryLatched,_hydrateLatched,_recoveryHydrate,_hydrating,_recoveryOff;
 NSString*_branchNode;UIView*_sourcesFocus;NSTimer*_historyPoll;NSUInteger _historyPolls,_historyReads,_historyRefreshes,_historyReadSuccesses;NSTimer*_streamTimer,*_clock;UIActionSheet*_openSheet;NSDate*_sendStarted,*_dictationStarted;NSDictionary*_sheetRow;NSURL*_sheetURL;NSArray*_sheetSources;
 // Draft files, downloads, shared model catalog, explicit web search mode, search status polling.
 UIActivityIndicatorView*_historySpinner;
 CGXDraftAttachments*_files;CGXAttachmentDownloads*_downloads;CGXModelCatalog*_catalog;NSTimer*_statusPoll;NSArray*_plusActions;NSString*_traySignature;
 BOOL _webSearch,_chipShown,_wantsPicker;
 CGXConversationInteractions*_conversationInteractions;CGXFollowUpShelf*_shelf;NSString*_shelfArmed; // Owns tools, preview, playback and other interactions tied to this conversation.
 CGXVoiceConversationController*_voiceConversation;
 CGXConversationExtensionActions*_extensionActions; CGXReadAloudBar *_readAloud;
 CGXConversationFeatureActions*_accountFeatureActions; // Conversation actions detached before release
 UIPopoverController*_popover;
 UIBarButtonItem*_modelBarItem,*_actionsBarItem;
 NSString*_padModelTitle;
 CGXChatPictureActions*_pictureActions; // answer pictures: viewer, long press, Save, Copy, Share
}
@end

static const NSInteger CGXChatImagePlaceholderTag = 7301; // an answer image's placeholder, until its view arrives
// The service's recap of a reasoning answer ("Thought for 9s", "Worked for 1m 5s") in the
// reader's language; another recap text as it is; nil without one.
static NSString*CGXChatRecapTitle(id recap){
 if(![recap isKindOfClass:NSString.class]||![recap length])return nil;
 static NSRegularExpression*re;if(!re)re=[[NSRegularExpression alloc]initWithPattern:@"^(Thought|Worked) for (?:(\\d+)\\s*m(?:in)?\\s*)?(?:(\\d+)\\s*s(?:ec(?:onds?)?)?)?\\s*$" options:NSRegularExpressionCaseInsensitive error:NULL];
 NSTextCheckingResult*m=[re firstMatchInString:recap options:0 range:NSMakeRange(0,[recap length])];
 if(!m||([m rangeAtIndex:2].location==NSNotFound&&[m rangeAtIndex:3].location==NSNotFound))return recap;
 BOOL worked=[[[recap substringWithRange:[m rangeAtIndex:1]]lowercaseString]isEqual:@"worked"];
 NSInteger min=[m rangeAtIndex:2].location==NSNotFound?0:[[recap substringWithRange:[m rangeAtIndex:2]]integerValue],sec=[m rangeAtIndex:3].location==NSNotFound?0:[[recap substringWithRange:[m rangeAtIndex:3]]integerValue];
 if(worked)return min?[NSString stringWithFormat:CGXL(@"Worked for %ld min %ld s"),(long)min,(long)sec]:[NSString stringWithFormat:CGXL(@"Worked for %ld s"),(long)sec];
 return min?[NSString stringWithFormat:CGXL(@"Thought for %ld min %ld s"),(long)min,(long)sec]:[NSString stringWithFormat:CGXL(@"Thought for %ld s"),(long)sec];
}
// What a code run's card shows changes with its status, code and output: a run seen live
// redraws as it moves on.
static NSUInteger CGXChatRunsSignature(NSArray *runs){NSUInteger h=runs.count;for(NSDictionary*r in runs)if([r isKindOfClass:NSDictionary.class])h=h*31+[r[@"status"]hash]*7+[r[@"code"]length]*3+[r[@"output"]count]+[[r[@"output"]lastObject][@"text"]length]*13+[r[@"images"]count]*17;return h;}
@implementation CGXChatConversationController
@synthesize host=_host;

- (id)initWithCore:(CGXAPICore*)core conversationId:(NSString*)identifier{
 if((self=[super init])){
  _sessionReady=YES;_stickToBottom=YES;_core=[core retain];_state=[[CGXChatConversationState alloc]initWithConversationId:identifier];_actions=[[CGXGenerationActions alloc]initWithState:_state];
  NSString *recording=CGXChatCanRecord(core)?[NSUserDefaults.standardUserDefaults objectForKey:CGXActiveRecordingPreferenceKey]:nil;
  _dictation=[[CGXDictationModel alloc]initWithCore:core recordingId:recording];_dictation.delegate=self;
  _heights=[NSMutableDictionary new];_reasoningOpen=[NSMutableSet new];_cards=[NSMutableDictionary new];_partCache=[NSMutableDictionary new];_visualRevisions=[NSMutableDictionary new];_cardOrder=[NSMutableArray new];_rowHeights=[NSMutableArray new];
  _files=[[CGXDraftAttachments alloc]initWithCore:core];_files.delegate=self;_downloads=[[CGXAttachmentDownloads alloc]initWithCore:core];_downloads.delegate=self;_conversationInteractions=[[CGXConversationInteractions alloc]initWithCore:core host:self];_accountFeatureActions=[[CGXConversationFeatureActions alloc]initWithCore:core host:self interactions:_conversationInteractions];_extensionActions=[[CGXConversationExtensionActions alloc]initWithCore:core host:self];
  if(CGXEnableFollowUpShelf){_shelf=[[CGXFollowUpShelf alloc]initWithCore:core];_shelf.delegate=self;}
  NSNotificationCenter*nc=NSNotificationCenter.defaultCenter;
  for(NSString*name in @[CGXThemeTextSizeDidChangeNotification,CGXThemeAppearanceDidChangeNotification])[nc addObserver:self selector:@selector(lookChanged:)name:name object:nil];
  [nc addObserver:self selector:@selector(revealLayoutChanged:)name:CGXRevealControllerLayoutDidChangeNotification object:nil];
  [nc addObserver:self selector:@selector(memoryWarning:)name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
 }return self;
}
- (NSString*)conversationId{return _state.conversationId;}
- (BOOL)temporary{return _state.temporary;}
- (CGXModelCatalog*)catalog{return _catalog;}
- (void)setCatalog:(CGXModelCatalog*)c{if(c==_catalog)return;_accountFeatureActions.catalog=c;if(_catalog.delegate==(id)self)_catalog.delegate=nil;[_catalog release];_catalog=[c retain];if(self.isViewLoaded&&self.view.window)_catalog.delegate=self;[self renderTitle];}
- (NSString*)conversationTitle{return _conversationTitle;}
- (void)setConversationTitle:(NSString*)t{if(t==_conversationTitle||[t isEqual:_conversationTitle])return;[_conversationTitle release];_conversationTitle=[t copy];[self renderTitle];}

#pragma mark View

- (UIBarButtonItem*)barGlyph:(NSString*)glyph action:(SEL)action label:(NSString*)label identifier:(NSString*)identifier{
 UIBarButtonItem*i=[[[UIBarButtonItem alloc]initWithImage:[CGXGlyph imageNamed:glyph size:20 color:UIColor.whiteColor]style:UIBarButtonItemStyleBordered target:self action:action]autorelease];i.accessibilityLabel=label;(void)identifier;return i;
}
- (void)loadView{
 UIView*v=[[[UIView alloc]initWithFrame:UIScreen.mainScreen.applicationFrame]autorelease];v.backgroundColor=[CGXTheme contentBackgroundColor];self.view=v;
 _table=[[UITableView alloc]initWithFrame:v.bounds style:UITableViewStylePlain];_table.delegate=self;_table.dataSource=self;_table.separatorStyle=UITableViewCellSeparatorStyleNone;_table.backgroundColor=UIColor.clearColor;_table.backgroundView=nil;_table.accessibilityIdentifier=@"chat.messages";_table.contentInset=UIEdgeInsetsMake(10,0,0,0);[v addSubview:_table];
 _empty=[[CGXEmptyChatView alloc]initWithFrame:CGRectZero];_empty.title=CGXL(@"What can I help with?");CGXEmptyChatViewSetMessage(_empty);[_empty.temporarySwitch addTarget:self action:@selector(temporaryChanged:)forControlEvents:UIControlEventValueChanged];_empty.temporarySwitch.accessibilityIdentifier=@"chat.temporary";[v addSubview:_empty];
 _historySpinner=[[UIActivityIndicatorView alloc]initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];_historySpinner.hidesWhenStopped=YES;_historySpinner.accessibilityIdentifier=@"chat.history.loading";_historySpinner.accessibilityLabel=CGXL(@"Loading conversation…");[v addSubview:_historySpinner];
 _readAloud=[_extensionActions readAloudBar];[v addSubview:_readAloud];
 _composer=[[CGXComposerView alloc]initWithFrame:CGRectMake(0,0,v.bounds.size.width,46)];_composer.delegate=self;_composer.placeholder=CGXL(@"Message");_composer.textView.accessibilityIdentifier=@"chat.composer";_composer.sendButton.accessibilityIdentifier=@"chat.send";_composer.micButton.accessibilityIdentifier=@"chat.dictation.open";[v addSubview:_composer];
 [_composer.dictationView.cancelButton addTarget:self action:@selector(dictationCancel)forControlEvents:UIControlEventTouchUpInside];[_composer.dictationView.doneButton addTarget:self action:@selector(dictationDone)forControlEvents:UIControlEventTouchUpInside];
 _composer.dictationView.cancelButton.accessibilityIdentifier=@"chat.dictation.discard";_composer.dictationView.doneButton.accessibilityIdentifier=@"chat.dictation.done";
 _titleView=[[CGXTitleView alloc]initWithFrame:CGRectMake(0,0,[CGXTitleView defaultWidth],44)];_titleView.variant=CGXBarVariantJade;_titleView.animatesSubtitleAppearance=YES;[_titleView addTarget:self action:@selector(titleTapped)forControlEvents:UIControlEventTouchUpInside];self.navigationItem.titleView=_titleView;
 self.navigationItem.leftBarButtonItem=[self barGlyph:@"menu" action:@selector(toggleDrawer)label:CGXL(@"Chats")identifier:@"chat.drawer"];
 self.navigationItem.rightBarButtonItem=[self barGlyph:@"compose" action:@selector(newChat)label:CGXL(@"New chat")identifier:@"chat.new"];
 _refresh=[[CGXRefreshControl alloc]init];[_refresh addTarget:self action:@selector(refreshConversation:)forControlEvents:UIControlEventValueChanged];[_refresh attachToTableView:_table inViewController:self];_table.alwaysBounceVertical=YES;
 // Pull up at the end of the chat: the same history read as the pull at the top, where new messages appear.
 _bottomRefresh=[[CGXBottomRefreshView alloc]initWithFrame:CGRectZero];_bottomRefresh.accessibilityIdentifier=@"chat.refresh.bottom";[_bottomRefresh addTarget:self action:@selector(refreshFromBottom:)forControlEvents:UIControlEventValueChanged];[_bottomRefresh attachToScrollView:_table];
 _toBottom=[[CGXScrollToBottomButton alloc]initWithFrame:(CGRect){CGPointZero,[CGXScrollToBottomButton preferredSize]}];_toBottom.accessibilityIdentifier=@"chat.scroll.bottom";[_toBottom addTarget:self action:@selector(scrollToLatest)forControlEvents:UIControlEventTouchUpInside];[v addSubview:_toBottom];
 _measureCard=[[CGXAnswerCardView alloc]initWithFrame:CGRectMake(0,0,320,100)];_measureUser=[[CGXUserMessageView alloc]initWithFrame:CGRectMake(0,0,320,100)];
 [self render:YES];
}
static void CGXEmptyChatViewSetMessage(CGXEmptyChatView*e){e.message=e.temporary?CGXL(@"This chat is not saved in your history and is not used for training. It disappears when you leave it."):CGXL(@"Ask anything. The answer appears as it is written.");}
- (void)viewDidLoad{
 [super viewDidLoad];[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(faviconsLoaded:) name:CGXChatFaviconDidLoadNotification object:nil];_keyboardFrame=CGRectNull;for(NSString*name in @[UIKeyboardWillChangeFrameNotification,UIKeyboardWillHideNotification])[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboard:)name:name object:nil];
 if(_recoveryHydrate)[self hydrateRecoveredHistory];else if(_state.conversationId&&!_state.loaded)[self loadConversation]; // a restored send hydrates (once) instead
 if([@[@"recoverable",@"stopped",@"transcribing",@"failed",@"uncertain",@"transcribed"]containsObject:_dictation.phase])[self showDictation];
 [self importDeploymentDraft]; // a new chat is loaded now; an existing one after history.get
}
// One-shot developer-install handoff of an unsent draft (CGXChatUIState.h): only into the matching,
// loaded, idle conversation with an empty draft; local only, nothing is prepared or sent.
- (void)importDeploymentDraft{
 if(_disposed||_recoveryHydrate||_pendingRecovery||_busy)return;
 NSString*status=[_state importDeploymentDraftAtPath:CGXChatDeploymentDraftPath()];
 if(![status hasPrefix:@"imported"])return;
 if(self.isViewLoaded){_composer.text=_state.text;[self renderComposer];[self layout];} // the field was empty (state mirrors it)
}
- (CGXBarVariant)barVariant{return _state.temporary?CGXBarVariantTemporary:CGXBarVariantJade;}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];if(!_webSearch)[_conversationInteractions refreshModeChip];if(!_state.conversationId&&!_state.messages.count&&_sessionReady)[_accountFeatureActions newChatOpened];[CGXTheme styleNavigationBar:self.navigationController.navigationBar variant:[self barVariant]];_titleView.variant=[self barVariant];_catalog.delegate=self;if([self updateKeyboardInset])[self layout];[self render:NO];}
- (void)viewWillDisappear:(BOOL)animated{[super viewWillDisappear:animated];[_historyPoll invalidate];_historyPoll=nil;}
- (void)viewDidAppear:(BOOL)animated{[super viewDidAppear:animated];
#ifdef CGX_PERF_PROBE
 CGXPerfProbeMark(@"conversationAppeared");
#endif
[self scheduleRemoteHistory];if([self updateKeyboardInset])[UIView animateWithDuration:.25 animations:^{[self layout];}];} // back in the window: a keyboard still up is measured against this view now
- (void)viewDidLayoutSubviews{[super viewDidLayoutSubviews];[self layout];}
- (void)layout{
 if(!self.isViewLoaded)return;CGFloat w=self.view.bounds.size.width,h=MAX(0,self.view.bounds.size.height-_keyboardHeight);
 CGFloat ch=[_composer heightForWidth:w];_composer.frame=CGRectMake(0,h-ch,w,ch);
 CGFloat bh=_banner?[_banner heightForWidth:w]:0;_banner.frame=CGRectMake(0,0,w,bh);CGFloat ph=_readAloud.presented?[_readAloud heightForWidth:w]:0;_readAloud.frame=CGRectMake(0,bh,w,ph);
 CGRect old=_table.frame;_table.frame=CGRectMake(0,bh+ph,w,MAX(0,h-ch-bh-ph));
 _historySpinner.center=CGPointMake(CGRectGetMidX(_table.frame),CGRectGetMidY(_table.frame));
 CGSize bs=[CGXScrollToBottomButton preferredSize];_toBottom.frame=CGRectMake(w-bs.width-6,CGRectGetMaxY(_table.frame)-bs.height-6,bs.width,bs.height);[self.view bringSubviewToFront:_toBottom];
 // A docked landscape iPad keyboard can leave just 305 pt above the composer.
 // Measure the full variant independently so repeated layouts never toggle modes.
 CGFloat room=h-ch-bh-ph;
 BOOL compactEmpty=_keyboardHeight>0&&(!CGXIsPad()||[_empty fullHeightForWidth:w]>room);
 _empty.compact=compactEmpty;
 CGFloat eh=[_empty heightForWidth:w];_empty.frame=CGRectMake(0,bh+ph+MAX(0,floor((room-eh)/(compactEmpty?2:2.5))),w,eh);_empty.alpha=compactEmpty&&eh>room?0:1;
 if(w!=_heightsWidth){[_heights removeAllObjects];[self forgetRowHeights];_heightsWidth=w;[_table reloadData];}
 if(!CGRectEqualToRect(old,_table.frame)&&_stickToBottom)[self scrollToBottom:NO];
}
// Keyboard inset (tests/chat-keyboard). `keyboard` is the last end frame in screen coordinates (CGRectNull
// after WillHide); `inView` is the same frame in this view, meaningful only while the view is in a window.
// A hidden keyboard takes nothing, nor one that slid off the screen sideways with a navigation pop: its edge
// still touches the bounds, a zero-width but non-null intersection that used to keep the full height.
// Detached (a pushed Library search or the modal editor owns the keyboard) a visible keyboard is not
// measured against this view: the inset stays until the view is back (viewWillAppear/viewDidAppear).
static CGFloat CGXChatKeyboardInset(CGFloat current,BOOL inWindow,CGRect screen,CGRect keyboard,CGRect bounds,CGRect inView){
 CGRect shown=CGRectIntersection(screen,keyboard);
 if(CGRectIsNull(shown)||shown.size.width<1||shown.size.height<1)return 0;
 if(!inWindow)return current;
 return MIN(bounds.size.height,MAX(0,CGRectGetMaxY(bounds)-CGRectGetMinY(inView)));
}
- (BOOL)updateKeyboardInset{
 if(!self.isViewLoaded)return NO;UIWindow*w=self.view.window;CGFloat old=_keyboardHeight;
 _keyboardHeight=CGXChatKeyboardInset(old,w!=nil,UIScreen.mainScreen.bounds,_keyboardFrame,self.view.bounds,w&&!CGRectIsNull(_keyboardFrame)?[self.view convertRect:_keyboardFrame fromView:nil]:CGRectNull);
 return _keyboardHeight!=old;
}
- (void)keyboard:(NSNotification*)note{
 NSValue*v=note.userInfo[UIKeyboardFrameEndUserInfoKey];if([note.name isEqual:UIKeyboardWillHideNotification])_keyboardFrame=CGRectNull;else if(v)_keyboardFrame=v.CGRectValue;else return;
 if(!self.isViewLoaded)return;if(!self.view.window){if([self updateKeyboardInset])[self layout];return;} // offscreen: no animation or scroll
 [self updateKeyboardInset];NSTimeInterval d=[note.userInfo[UIKeyboardAnimationDurationUserInfoKey]doubleValue];UIViewAnimationCurve c=[note.userInfo[UIKeyboardAnimationCurveUserInfoKey]integerValue];
 [UIView animateWithDuration:d delay:0 options:(UIViewAnimationOptions)(c<<16)|UIViewAnimationOptionBeginFromCurrentState animations:^{[self layout];if(_keyboardHeight>0)[self scrollToBottom:NO];}completion:nil];
}
- (BOOL)shouldAutorotate{return YES;}
- (NSUInteger)supportedInterfaceOrientations{return CGXIsPad()?UIInterfaceOrientationMaskAll:UIInterfaceOrientationMaskPortrait;}
- (void)revealLayoutChanged:(NSNotification*)n{(void)n;[self renderActionsButton];}
- (void)popoverControllerDidDismissPopover:(UIPopoverController*)popover{if(popover==_popover){_popover.delegate=nil;[_popover release];_popover=nil;}}
- (void)dismissActivePopover{if(_popover){_popover.delegate=nil;[_popover dismissPopoverAnimated:NO];[_popover release];_popover=nil;}}
- (void)forgetRowHeights{for(NSUInteger i=0;i<_rowHeights.count;i++)_rowHeights[i]=NSNull.null;}
- (void)lookChanged:(NSNotification*)n{(void)n;[_heights removeAllObjects];[self forgetRowHeights];if(!self.isViewLoaded)return;self.view.backgroundColor=[CGXTheme contentBackgroundColor];if(self.navigationController)[CGXTheme styleNavigationBar:self.navigationController.navigationBar variant:[self barVariant]];[_rows release];_rows=nil;[_cards removeAllObjects];[_cardOrder removeAllObjects];[self render:NO];} // stage/size/appearance change the cells, not the rows

#pragma mark State → UI

- (BOOL)richText{return YES;}           // chat.rich_text
- (BOOL)copyAvailable{return YES;}      // chat.copy_text / chat.select_text
- (BOOL)retryAvailable{return YES;}     // chat.retry
- (BOOL)stopAvailable{return YES;}      // chat.stop
- (BOOL)dictationAvailable{return CGXChatCanRecord(_core);} // audio.dictation
- (BOOL)sourcesAvailable{return YES;}   // chat.sources
- (BOOL)actionBarAvailable{return YES;} // answer action bar (copy)
- (BOOL)shareAvailable{return YES;}     // chat.share_text (system share sheet)
- (BOOL)expandAvailable{return YES;}    // full-screen composer
// Show these controls when the composed Core offers their operations.
- (BOOL)supportsFeature:(NSString*)feature{return CGXChatSupportsFeature(_core,feature);}
- (BOOL)temporaryAvailable{return[self supportsFeature:CGXChatFeatureTemporary]&&!_state.conversationId&&!_state.messages.count&&!_state.sending&&!_files.items.count;}
- (BOOL)editAvailable{return[self supportsFeature:CGXChatFeatureEdit];}
- (BOOL)regenerateAvailable{return[self supportsFeature:CGXChatFeatureRegenerate];}
- (BOOL)modelsAvailable{return[self supportsFeature:CGXChatFeatureModels]&&_catalog!=nil;}
- (BOOL)statusAvailable{return[self supportsFeature:CGXChatFeatureStatus];}
- (BOOL)translateAvailable{return[self supportsFeature:CGXChatFeatureTranslate];}
- (BOOL)webSearchAvailable{return[self supportsFeature:CGXChatFeatureWebSearch]&&!_state.temporary;}
- (BOOL)downloadAvailable{return[self supportsFeature:CGXChatFeatureDownload]&&_state.conversationId&&!_state.temporary;}
static BOOL CGXChatPickerSource(UIImagePickerControllerSourceType type){static int known[3]={-1,-1,-1};if((int)type<0||(int)type>2)return NO;if(known[type]<0)known[type]=[UIImagePickerController isSourceTypeAvailable:type]?1:0;return known[type]==1;} // asked once: renders run per stream chunk
- (BOOL)cameraAvailable{return[self supportsFeature:CGXChatFeatureCamera]&&CGXChatPickerSource(UIImagePickerControllerSourceTypeCamera);}
- (BOOL)photosAvailable{return[self supportsFeature:CGXChatFeaturePhotos]&&CGXChatPickerSource(UIImagePickerControllerSourceTypePhotoLibrary);}
- (BOOL)filesAvailable{return[self supportsFeature:CGXChatFeatureFiles];}
- (BOOL)attachAvailable{return[self cameraAvailable]||[self photosAvailable]||[self filesAvailable];}
- (BOOL)plusAvailable{if([self attachAvailable]||[self webSearchAvailable])return YES;NSMutableArray*i=[NSMutableArray array],*a=[NSMutableArray array];[_conversationInteractions addPlusItems:i actions:a];[_accountFeatureActions addPlusItems:i actions:a];return[self attachAvailable]||[self webSearchAvailable]||a.count>0;}

- (NSArray*)buildRows{
 NSMutableArray*rows=[NSMutableArray array];NSArray*messages=_state.messages;NSUInteger n=messages.count;
 // Edit / New answer: O(1) per row (a real ID in an editable branch; a variant needs an earlier user message).
 BOOL editRows=[self editAvailable]&&_state.branchEditable,regenRows=[self regenerateAvailable]&&_state.branchEditable;NSUInteger firstUser=NSNotFound;
 if(regenRows)for(NSUInteger k=0;k<n;k++)if([messages[k][@"role"]isEqual:@"user"]){firstUser=k;break;}
 // Like Messages on iOS 6: a long chat opens with its last 40 messages and an
 // "earlier" row (iOS 6 measures every row height before the first frame).
 if(!_windowSet&&_state.loaded){_windowStart=n>40?n-40:0;_windowSet=YES;}
 if(_windowStart>n)_windowStart=0;
 if(_windowStart>0)[rows addObject:@{@"kind":@"earlier",@"id":@"earlier",@"count":@(_windowStart)}];
 for(NSUInteger i=_windowStart;i<n;i++){NSDictionary*m=messages[i];BOOL last=i+1==n,lastPair=i+2>=n;
  NSMutableDictionary*r=[NSMutableDictionary dictionaryWithDictionary:m];r[@"index"]=@(i);r[@"reasoningExpanded"]=@([_reasoningOpen containsObject:r[@"id"]]);
  if([m[@"role"]isEqual:@"user"]){
   CGXDeliveryState d=CGXDeliverySent;NSString*meta=nil;
   if(lastPair&&_state.sending&&[_state.phase isEqual:@"dispatching"]){d=CGXDeliverySending;meta=CGXL(@"Sending…");}
   else if(last&&_state.uncertain){d=CGXDeliveryUncertain;meta=CGXL(@"Delivery not confirmed");} // with an answer card below, the card itself says what happened and offers Retry
   else if(lastPair&&_stopped&&!_state.sending){d=CGXDeliveryStopped;meta=CGXL(@"Response stopped");}
   r[@"kind"]=@"user";r[@"delivery"]=@(d);if(meta)r[@"meta"]=meta;if(editRows&&![m[@"id"]hasPrefix:@"local-"])r[@"editable"]=@YES;
   if([m[@"images"]count]){NSString*p=[_conversationInteractions imagePreviewRevisionForRow:r];if(p)r[@"conversationServicePreview"]=p;} // a sent picture arriving redraws its bubble
  }else{
   CGXAnswerState s=CGXAnswerDone;NSString*note=nil;
   if(last&&(_state.sending||[m[@"pending"]boolValue]))s=[m[@"text"]length]?CGXAnswerStreaming:CGXAnswerThinking;
   [r removeObjectForKey:@"liveRuns"];if(last&&s!=CGXAnswerDone&&![m[@"runs"]count]&&[m[@"liveRuns"]count]){r[@"runs"]=m[@"liveRuns"];r[@"runsLive"]=@YES;} // code runs as they happen, until the read-back brings them
   [r removeObjectForKey:@"makingImage"];if(last&&s==CGXAnswerThinking&&[m[@"makingImage"]boolValue])r[@"makingImage"]=@YES; // a tool turn making an image: it develops in the answer
   else if(last&&_state.uncertain){s=CGXAnswerCut;NSString*g=_state.generationPhase;note=[g isEqual:@"failed"]?CGXL(@"The service could not finish the answer"):[g isEqual:@"interrupted"]?CGXL(@"The service interrupted the answer"):CGXL(@"The answer was not received completely");
    // The problem belongs to this answer: its note says what happened and offers Check, instead of a banner over the chat.
    if(!_state.sending){note=_notice?[_notice stringByAppendingString:CGXL(@" The send result is unknown.")]:[NSString stringWithFormat:@"%@.%@",note,CGXL(@" The send result is unknown.")];r[@"checkAction"]=@YES;}}
   else if(last&&_stopped){s=CGXAnswerCut;note=CGXL(@"Response stopped");}
   else if([m[@"interrupted"]boolValue]){s=CGXAnswerCut;note=CGXL(@"The web search result is unknown. It was not repeated.");}
   else if([m[@"partial"]boolValue]){s=CGXAnswerCut;note=CGXL(@"The answer stopped before the end");}
   r[@"kind"]=@"answer";r[@"state"]=@(s);NSString*readAloudRevision=[_extensionActions answerRevisionForRow:r];if(readAloudRevision)r[@"readAloudRevision"]=readAloudRevision;if(note)r[@"note"]=note;
   // generation.status: only the phase the service reported, no invented reasoning text.
   if(last&&(_state.sending||_state.awaitingRemoteResponse)&&s==CGXAnswerThinking){r[@"reasoning"]=[m[@"waiting"]boolValue]?CGXL(@"Waiting for the answer…"):CGXGenerationStatusTitle(_state.generationPhase)?:CGXL(@"Thinking…");}else if(m[@"reasoningRecap"]||[m[@"reasoningSteps"]count])r[@"reasoning"]=CGXChatRecapTitle(m[@"reasoningRecap"])?:CGXL(@"Reasoning summary");
   // A preview change (tap → loading → shown/failed) is row data: render reconfigures only this row. Not in heightKey (fixed height).
   if([m[@"images"]count]){for(NSUInteger source=i;source>0;source--){NSDictionary*u=messages[source-1];if([u[@"role"]isEqual:@"user"]&&[u[@"text"]length]){r[@"imageCaption"]=u[@"text"];break;}}NSString*p=[_conversationInteractions imagePreviewRevisionForRow:r];if(p)r[@"conversationServicePreview"]=p;}
   if(last&&s==CGXAnswerDone){NSString*handoffRevision=[_accountFeatureActions answerRevisionForRow:r isLast:YES];if(handoffRevision)r[@"handoffRevision"]=handoffRevision;} // The Work handoff offer affects answer height.
   // The follow-up shelf of the latest finished answer (one request of its own), when the answer has no follow-ups in it.
   // Only for an answer that arrived here (after a send), not for one a reopened chat shows.
   [r removeObjectForKey:@"shelf"];if(last&&s==CGXAnswerDone&&!_state.sending&&!_state.uncertain&&_state.conversationId){
    if(_shelfArmed&&([_shelfArmed isEqual:@"new"]||[_shelfArmed isEqual:_state.conversationId])&&[m[@"id"]isKindOfClass:NSString.class]&&![m[@"id"]hasPrefix:@"local-"]&&![m[@"id"]hasPrefix:@"pending:"]){if([m[@"followupShelf"]isEqual:@YES]){[_shelfArmed release];_shelfArmed=nil;if(![m[@"followups"]count])[_shelf itemsForMessage:m[@"id"]conversation:_state.conversationId];else[_shelf noteSkipped:@"own_followups"];}
     else[_shelf noteSkipped:@"not_eligible"];} // stays armed: the read-back may still mark it
    NSArray*shelf=[_shelf cachedItemsForMessage:m[@"id"]];if(shelf.count)r[@"shelf"]=shelf;}
   if([m[@"files"]count]){NSMutableArray*d=[NSMutableArray array];for(NSDictionary*f in m[@"files"])[d addObject:[_downloads stateForFile:f[@"fileId"]message:m[@"id"]]];r[@"downloads"]=d;}
   if(s==CGXAnswerDone&&regenRows&&firstUser<i&&![m[@"id"]hasPrefix:@"local-"])r[@"regenerate"]=@YES;
  }
  [rows addObject:r];
 }
 // With safe retry available, a send refused before dispatch appears as a failed bubble.
 [rows addObjectsFromArray:[_conversationInteractions rows]]; // a running or unresolved tool generation (tool, continue, project chat)
 if([self retryAvailable]&&_actions.canRetry&&_actions.submittedText.length)[rows addObject:@{@"kind":@"user",@"id":@"failed-send",@"text":_actions.submittedText,@"delivery":@(CGXDeliveryFailed),@"meta":CGXL(@"Not sent · tap “!”"),@"failed":@YES}];
 return rows;
}

- (void)configureUser:(CGXUserMessageView*)v row:(NSDictionary*)r index:(NSUInteger)index{
 v.tag=(NSInteger)index;v.delegate=self;v.text=r[@"text"];v.delivery=(CGXDeliveryState)[r[@"delivery"]intValue];v.metaText=r[@"meta"];v.copyMenuEnabled=[self copyAvailable];v.editMenuEnabled=[r[@"editable"]boolValue];v.tint=_state.temporary?CGXBubbleGraphite:CGXBubbleGreen;UIView*live=v==_measureUser?nil:v;v.attachments=CGXMessageBubbleAttachmentsWithImages(r,^UIImage*(NSString*file){return[_conversationInteractions sentImageForFile:file row:r view:live];}); // measuring: a pure read
 v.isAccessibilityElement=YES;v.accessibilityIdentifier=@"chat.message.user";v.accessibilityLabel=[NSString stringWithFormat:@"%@. %@",CGXL(@"You"),r[@"text"]?:@""];v.accessibilityHint=r[@"meta"];
 v.pagerCount=[r[@"variants"][@"count"]unsignedIntegerValue];v.pagerIndex=[r[@"variants"][@"index"]unsignedIntegerValue]; // edited prompts
}
// Icons arrive one host at a time (from disk or the network): apply them all once per run-loop pass.
- (void)faviconsLoaded:(NSNotification *)note { (void)note; if (_disposed || !self.isViewLoaded) return; [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(applyFavicons) object:nil]; [self performSelector:@selector(applyFavicons) withObject:nil afterDelay:0]; }
- (void)applyFavicons { if (_disposed || !self.isViewLoaded) return; for (NSIndexPath *p in [_table indexPathsForVisibleRows]) { CGXChatMessageCell *cell=(id)[_table cellForRowAtIndexPath:p]; if ([cell.item isKindOfClass:CGXAnswerCardView.class] && (NSUInteger)p.row < _rows.count) { NSDictionary *row=_rows[p.row]; CGXAnswerCardView *card=(CGXAnswerCardView *)cell.item; card.actionBar.sourceIcons=CGXChatSourceIcons(row[@"sources"],NO); if (card.pillIcons) card.pillIcons=CGXChatPillIcons([self resolvedAnswerForRow:row][@"citations"],NO); [card redrawSiteIcons]; } } }
- (void)configureAnswer:(CGXAnswerCardView*)c row:(NSDictionary*)r index:(NSUInteger)index{
 c.tag=(NSInteger)index;c.delegate=self;c.codeDelegate=self;c.assistantName=@"ChatGPT";
 c.textMode=[self richText]?CGXAnswerTextMarkdown:CGXAnswerTextPlain;c.copyCodeEnabled=YES;BOOL hasText=[[r[@"text"]stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]length]>0;c.copyMenuEnabled=hasText&&[self copyAvailable];c.selectMenuEnabled=hasText&&[self copyAvailable];
 c.state=(CGXAnswerState)[r[@"state"]intValue];c.cutNoteText=r[@"note"]?:CGXL(@"The answer is incomplete");c.cutActionTitle=[r[@"checkAction"]boolValue]?CGXL(@"Check"):nil;c.continueAvailable=NO;c.showsReasoning=r[@"reasoning"]!=nil;c.reasoningTitle=r[@"reasoning"];c.reasoningSteps=r[@"reasoningSteps"];c.reasoningExpanded=[r[@"reasoningExpanded"]boolValue];
 NSMutableSet *citationURLs=[NSMutableSet set];for(NSDictionary *source in r[@"sources"])if([source[@"url"]isKindOfClass:NSString.class])[citationURLs addObject:source[@"url"]];c.citationURLs=citationURLs;
 NSDictionary*answer=[self resolvedAnswerForRow:r];c.pillIcons=[answer[@"citations"]count]?CGXChatPillIcons(answer[@"citations"],c!=_measureCard):nil;c.text=answer[@"text"];c.pictures=answer[@"pictures"];c.visual=[self richText]?r[@"visual"]:nil; // a visual answer runs natively; the text is its fallback
 NSMutableArray*followUpLabels=[NSMutableArray array];for(NSDictionary*f in [self listedFollowUpsForRow:r resolved:answer])[followUpLabels addObject:f[@"label"]];c.followUps=followUpLabels;c.followUpsEnabled=[self followUpsActiveForRow:r];
 // The placeholders and file cards built here are kept per message while their inputs stay the same: a
 // cell scrolling back in, a stream tick or a download step no longer rebuilds them (the height card
 // always gets its own, as it must not take views off a card on screen).
 BOOL download=[self downloadAvailable]&&![r[@"id"]hasPrefix:@"local-"];NSString*partsKey=[NSString stringWithFormat:@"%@|%lu|%@|%@|%d|%@|%lu",r[@"unsupported"],(unsigned long)[r[@"images"]count],r[@"files"],r[@"downloads"],download,r[@"detached"],(unsigned long)CGXChatRunsSignature(r[@"runs"])];
 NSArray*cachedParts=nil;if(c!=_measureCard&&r[@"id"]){NSArray*hit=_partCache[r[@"id"]];if([hit[0]isEqual:partsKey])cachedParts=hit[1];}
 NSMutableArray*parts=cachedParts?[NSMutableArray arrayWithArray:cachedParts]:[NSMutableArray array];
 if(!cachedParts){
  for(NSString*type in r[@"unsupported"]){BOOL image=[type rangeOfString:@"image"].location!=NSNotFound;[parts addObject:[[[CGXPartPlaceholderView alloc]initWithGlyph:(image?@"photo":@"file")tile:(image?CGXTileBlue:CGXTileGray)title:(image?CGXL(@"Image"):CGXL(@"Answer element"))text:[CGXPartPlaceholderView defaultText]]autorelease]];}
  for(NSDictionary*i in r[@"images"]){(void)i;CGXPartPlaceholderView*p=[[[CGXPartPlaceholderView alloc]initWithGlyph:@"photo"tile:CGXTileBlue title:CGXL(@"Image")text:[CGXPartPlaceholderView defaultText]]autorelease];p.tag=CGXChatImagePlaceholderTag;[parts addObject:p];}
 // Answer files: assets.download into the private vault; elsewhere an honest placeholder.
 NSArray*files=r[@"files"];
 for(NSUInteger k=0;k<files.count;k++){NSDictionary*f=files[k];
  if(!download){UIView*ph=[[[CGXPartPlaceholderView alloc]initWithGlyph:@"file"tile:CGXTileGray title:([f[@"name"]length]?f[@"name"]:CGXL(@"File"))text:[CGXPartPlaceholderView defaultText]]autorelease];objc_setAssociatedObject(ph,&CGXChatFileKey,f,OBJC_ASSOCIATION_RETAIN_NONATOMIC);[parts addObject:ph];continue;}
  NSDictionary*state=k<[r[@"downloads"]count]?r[@"downloads"][k]:@{};CGXFilePartView*part=CGXAttachmentFileView(f,state);
  if(f[@"sandboxPath"]&&[state[@"state"]isEqual:@"unavailable"])part.detail=CGXL(@"The file stayed in the code sandbox. Open this chat on the web to download it.");
  objc_setAssociatedObject(part.actionButton,@selector(downloadTapped:),@{@"fileId":f[@"fileId"],@"messageId":r[@"id"],@"assetId":state[@"assetId"]?:@"",@"name":part.fileName?:@""},OBJC_ASSOCIATION_RETAIN_NONATOMIC);[part.actionButton addTarget:self action:([state[@"state"]isEqual:@"saved"]?@selector(openFileTapped:):@selector(downloadTapped:))forControlEvents:UIControlEventTouchUpInside];objc_setAssociatedObject(part,&CGXChatFileKey,f,OBJC_ASSOCIATION_RETAIN_NONATOMIC);[parts addObject:part];}
 // Code the answer ran (Python tool): a card per run with its last lines of output; the
 // whole run (code, output, charts) opens on the Analysis results page.
 NSUInteger runNumber=0;for(NSDictionary*run in r[@"runs"]){runNumber++;[parts addObject:[self runCard:run number:runNumber of:[r[@"runs"]count] live:c!=_measureCard]];}
 if([r[@"detached"]boolValue])[parts addObject:[[[CGXPartPlaceholderView alloc]initWithGlyph:@"globe"tile:CGXTileBlue title:CGXL(@"Web search")text:CGXL(@"A separate web search, not part of this conversation. The service may keep it as its own chat.")]autorelease]];
  if(c!=_measureCard&&r[@"id"]){if(_partCache.count>=100)[_partCache removeAllObjects];_partCache[r[@"id"]]=@[partsKey,[[parts copy]autorelease]];}
 }
 [_conversationInteractions configureAnswerRow:r card:c parts:parts isLast:[r[@"index"]isKindOfClass:NSNumber.class]&&[r[@"index"]unsignedIntegerValue]+1==_state.messages.count measuring:c==_measureCard]; // continue, images, audio, research card; the height card never takes live views
 [_accountFeatureActions configureAnswerRow:r parts:parts isLast:[r[@"index"]isKindOfClass:NSNumber.class]&&[r[@"index"]unsignedIntegerValue]+1==_state.messages.count measuring:c==_measureCard]; // Work handoff offer
 // An image being made: an instant photo that develops while the service works. It gives no
 // percentage, so the print follows an estimate (most images take under a minute) and the bar
 // is a barber pole. One view for the chat, so the develop runs on across renders.
 c.partsWhileRunning=[r[@"makingImage"]boolValue]||[r[@"runsLive"]boolValue];
 if(c.partsWhileRunning){CGXImagePartView*v=nil;
  if(c==_measureCard)v=[[[CGXImagePartView alloc]initWithFrame:CGRectMake(0,0,280,280)]autorelease];
  else{if(!_imageMaking){_imageMaking=[[CGXImagePartView alloc]initWithFrame:CGRectMake(0,0,280,280)];_imageMakingSince=CFAbsoluteTimeGetCurrent();_imageMaking.accessibilityIdentifier=@"chat.image.making";}v=_imageMaking;}
  v.progressUnknown=NO;v.making=YES; /* a plain bar on the app's estimate */[parts addObject:v];}
 // Pictures the answer puts between its paragraphs (answer["parts"]) leave the bottom row for their place.
 NSMutableArray*inlineViews=nil;NSArray*placed=answer[@"parts"];
 NSMutableArray*imageViews=[NSMutableArray array];for(UIView*v in parts)if([v isKindOfClass:CGXImagePartView.class]||v.tag==CGXChatImagePlaceholderTag)[imageViews addObject:v];
 if(placed.count&&[self richText]){
  if(imageViews.count==[r[@"images"]count]){inlineViews=[NSMutableArray array];for(NSUInteger k=0;k<imageViews.count;k++)[inlineViews addObject:[placed containsObject:@(k)]?imageViews[k]:(id)[NSNull null]];for(id v in inlineViews)if(v!=[NSNull null])[parts removeObjectIdenticalTo:v];}}
 // A picture a code run drew goes on that run's card, under its output, instead of the bottom row.
 if(imageViews.count==[r[@"images"]count])for(UIView*card in [[parts copy]autorelease]){if(card.tag!=CGXChatRunCardTag)continue;NSDictionary*run=objc_getAssociatedObject(card,@selector(runCard:number:of:live:));
  NSMutableArray*media=[NSMutableArray array];for(NSUInteger k=0;k<imageViews.count;k++){id file=r[@"images"][k][@"fileId"];if([run[@"images"]containsObject:file]&&[parts containsObject:imageViews[k]])[media addObject:imageViews[k]];}
  [parts removeObjectsInArray:media];((CGXTaskPartView*)card).mediaViews=media;}
 // Questions or an approval the answer waits for: a button under the last answer, not only in «⋯»
 // (the measuring card gets the same button, so heights match).
 BOOL lastRow=[r[@"index"]isKindOfClass:NSNumber.class]&&[r[@"index"]unsignedIntegerValue]+1==_state.messages.count;
 if(lastRow&&([r[@"pendingQuestions"]isEqual:@YES]||[r[@"pendingAction"]isEqual:@YES])&&[[_conversationInteractions moreTitlesForRow:r isLast:YES]containsObject:CGXL(@"Questions and actions")]){
  UIView*questions=[_conversationInteractions pendingViewForRow:r measuring:c==_measureCard]; // read once: the questions themselves, in the answer
  if(questions)[parts addObject:questions];else{
  CGXButton*b=[CGXButton buttonWithStyle:CGXButtonStyleLargeGreen title:([r[@"pendingQuestions"]isEqual:@YES]?CGXL(@"Answer the questions"):CGXL(@"Review the action"))];
  if(c!=_measureCard){b.accessibilityIdentifier=@"chat.pending.open";[b addTarget:self action:@selector(pendingTapped:)forControlEvents:UIControlEventTouchUpInside];}
  [parts addObject:b];}}
 // A code-sandbox file's card goes under the paragraph that links it (![](cgx-part:N) after the
 // pictures' numbers), not at the bottom; one the text does not link stays there. A visual answer
 // shows its own tree, not this text, so its files stay at the bottom.
 if([self richText]&&[c.text length]&&!r[@"visual"]){NSString*text=c.text;NSUInteger count=[r[@"images"]count];NSMutableArray*placedViews=inlineViews?[NSMutableArray arrayWithArray:inlineViews]:[NSMutableArray array];while(placedViews.count<count)[placedViews addObject:[NSNull null]];
  for(UIView*v in [[parts copy]autorelease]){NSDictionary*f=objc_getAssociatedObject(v,&CGXChatFileKey);if(!f[@"sandboxPath"])continue;
   NSString*moved=CGXChatPlacePartAfterLink(text,f[@"fileId"],placedViews.count);if(!moved)continue;text=moved;[placedViews addObject:v];[parts removeObjectIdenticalTo:v];}
  if(placedViews.count>count){c.text=text;inlineViews=placedViews;}}
 // Code runs happened before the answer was written: their cards go above its text.
 NSMutableArray*leading=[NSMutableArray array];for(UIView*v in parts)if(v.tag==CGXChatRunCardTag)[leading addObject:v];[parts removeObjectsInArray:leading];
 c.leadingPartViews=leading;c.partViews=parts;c.inlinePartViews=inlineViews;
 NSUInteger actions=0;BOOL lastAnswer=[r[@"index"]isKindOfClass:NSNumber.class]&&[r[@"index"]unsignedIntegerValue]+1==_state.messages.count;if(hasText&&[self actionBarAvailable]&&[self copyAvailable])actions|=CGXAnswerActionCopy;if([[_conversationInteractions moreTitlesForRow:r isLast:lastAnswer]count]||[[_accountFeatureActions moreTitlesForRow:r isLast:lastAnswer]count])actions|=CGXAnswerActionMore;c.actionBar.speaking=[_extensionActions isSpeakingRow:r];if([_extensionActions canReadRow:r])actions|=CGXAnswerActionSpeak;if((hasText&&[self shareAvailable])||[_conversationInteractions canExportImagesForRow:r])actions|=CGXAnswerActionShare;actions|=CGXAnswerActionMore;
 c.actionBar.actions=actions;c.actionBar.sourcesCount=[self sourcesAvailable]?[r[@"sources"]count]:0;c.actionBar.memoryShown=CGXContentUsesMemory(r[@"text"])&&[[_accountFeatureActions moreTitlesForRow:r isLast:lastAnswer]containsObject:CGXL(@"Memory used")]; // the answer drew on memory: "Memory" opens the same list as «⋯» → Memory used
 c.actionBar.sourceIcons=CGXChatSourceIcons(r[@"sources"],c!=_measureCard);c.actionBar.pagerCount=[r[@"variants"][@"count"]unsignedIntegerValue];c.actionBar.pagerIndex=[r[@"variants"][@"index"]unsignedIntegerValue];
 c.accessibilityIdentifier=@"chat.message.assistant";
}
// The answer as the card shows it: citation pills (cgxcite:<n> → citations[n]), pictures of
// its references (![](cgx-picture:<n>) → pictures[n]); CGXContentResolveAnswer.
- (NSDictionary*)resolvedAnswerForRow:(NSDictionary*)r{
 NSArray*markers=r[@"markers"]; // follow-ups of an older answer stay in the text as words, not links
 if([r[@"followups"]count]&&![self followUpsActiveForRow:r]){NSMutableArray*m=[NSMutableArray array];for(NSDictionary*x in markers){if(x[@"followup"]){NSMutableDictionary*y=[[x mutableCopy]autorelease];y[@"plain"]=@YES;[m addObject:y];}else[m addObject:x];}markers=m;}
 return CGXContentResolveAnswer(r[@"text"],r[@"sources"],markers);}
// Suggested follow-ups (CGXChatMessageExtras "followups"): those the text did not place go in
// a list under the answer. They act only on the latest finished answer, and a tap puts the
// prompt in the message field (after the draft, if there is one); it never sends.
- (BOOL)followUpsActiveForRow:(NSDictionary*)r{return[r[@"kind"]isEqual:@"answer"]&&[r[@"index"]isKindOfClass:NSNumber.class]&&[r[@"index"]unsignedIntegerValue]+1==_state.messages.count&&[r[@"state"]intValue]==CGXAnswerDone&&!_state.sending&&!_state.uncertain;}
- (NSArray*)listedFollowUpsForRow:(NSDictionary*)r resolved:(NSDictionary*)answer{NSArray*all=r[@"followups"],*placed=answer[@"followups"];NSMutableArray*out=[NSMutableArray array];for(NSUInteger k=0;k<all.count;k++)if(![placed containsObject:@(k)]&&[all[k][@"label"]isKindOfClass:NSString.class])[out addObject:all[k]];if([self followUpsActiveForRow:r])for(NSDictionary*f in r[@"shelf"])if([f[@"label"]isKindOfClass:NSString.class])[out addObject:f];return out;}
- (void)useFollowUp:(NSDictionary*)f row:(NSDictionary*)r{
 NSString*prompt=[f[@"prompt"]isKindOfClass:NSString.class]?f[@"prompt"]:nil;if(!prompt.length||!r||![self followUpsActiveForRow:r])return;
 if(![self interactionIdle]){[CGXHUD showText:CGXL(@"Wait until the answer is finished, then try again.")kind:CGXHUDTextOnly inView:self.view.window seconds:1.6];return;}
 NSString*current=_state.text?:@"",*trimmed=[current stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
 if([trimmed isEqual:prompt]||[current hasSuffix:prompt])return; // already there: a second tap adds nothing
 NSString*draft=trimmed.length?[current stringByAppendingFormat:@"%@%@",[current hasSuffix:@"\n\n"]?@"":[current hasSuffix:@"\n"]?@"\n":@"\n\n",prompt]:prompt;
 if(draft.length>16000){[CGXHUD showText:CGXL(@"The message is too long to add this suggestion.")kind:CGXHUDTextOnly inView:self.view.window seconds:1.6];return;}
 [self interactionSetDraftText:draft];UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,CGXL(@"Added to the message"));}
- (void)answerCard:(CGXAnswerCardView*)c didSelectFollowUpAtIndex:(NSUInteger)index{NSDictionary*r=[self rowForView:c];NSArray*listed=r?[self listedFollowUpsForRow:r resolved:[self resolvedAnswerForRow:r]]:nil;if(index<listed.count)[self useFollowUp:listed[index]row:r];}
- (NSString*)heightKey:(NSDictionary*)r{NSString*t=[r[@"kind"]isEqual:@"answer"]?[self resolvedAnswerForRow:r][@"text"]:r[@"text"]?:@"";return[NSString stringWithFormat:@"%@|%@|%lu|%lu|%@|%@|%@|%lu|%lu|%@|%lu|%lu|%lu|%@|%@",r[@"kind"],r[@"id"],(unsigned long)t.length,(unsigned long)t.hash,r[@"state"]?:@"",r[@"delivery"]?:@"",r[@"meta"]?:@"",(unsigned long)[r[@"unsupported"]count],(unsigned long)[r[@"sources"]count],[NSString stringWithFormat:@"%@%@%@",r[@"reasoning"]?:@"",r[@"reasoningExpanded"]?:@NO,r[@"reasoningSteps"]?:@[]],(unsigned long)[r[@"downloads"]description].hash,(unsigned long)([r[@"images"]count]+[r[@"files"]count]+([r[@"makingImage"]boolValue]?1000:0)),(unsigned long)[r[@"attachments"]count],r[@"note"]?:@"",[NSString stringWithFormat:@"%@%@%@",r[@"detached"]?:@"",r[@"toolOperation"]?:@"",[NSString stringWithFormat:@"%@%@%@",[NSString stringWithFormat:@"%@/%lu",r[@"handoffRevision"]?:@"",(unsigned long)[_conversationInteractions pendingRevisionForMessageId:r[@"id"]]],r[@"readAloudRevision"]?:@"",[NSString stringWithFormat:@"v%@f%lu%d r%lu%@",_visualRevisions[r[@"id"]]?:@0,(unsigned long)([r[@"followups"]count]+100*[r[@"shelf"]count]),[self followUpsActiveForRow:r],(unsigned long)CGXChatRunsSignature(r[@"runs"]),r[@"runsLive"]?:@""]]]];}
- (CGFloat)heightForRow:(NSDictionary*)r index:(NSUInteger)i{
 if([r[@"kind"]isEqual:@"earlier"])return 52;
 // A streaming row's height is never cached (its text changes every tick): skip the key, which resolves
 // citations and hashes the whole answer.
 BOOL streaming=[r[@"state"]isEqual:@(CGXAnswerStreaming)];
 NSString*key=streaming?nil:[self heightKey:r];NSNumber*cached=key?_heights[key]:nil;if(cached)return cached.floatValue;CGFloat w=_table.bounds.size.width?:320,h;
 // A plain answer (text only, no image, file, player, tool or Work card) is measured with the card that
 // will show it: the Markdown views are built once instead of once for the height and again on screen.
 if([r[@"kind"]isEqual:@"user"]){[self configureUser:_measureUser row:r index:i];h=[_measureUser heightForWidth:w];}else{CGXAnswerCardView*c=([self plainAnswerRow:r]||r[@"visual"]||(r[@"id"]&&_cards[r[@"id"]]))?[self cardForRow:r]:_measureCard; // a shown card keeps per-view choices (a diagram switched to its code) the shared one lacks
  // render: just configured this very row on this card (the table asks for its height in endUpdates).
  if(!(c!=_measureCard&&_configuredRows&&CFSetContainsValue(_configuredRows,r)))[self configureAnswer:c row:r index:i];h=[c heightForWidth:w];}
 // Streaming text changes every chunk: do not grow the cache with intermediate keys.
 if(key)_heights[key]=@(h);return h;
}

- (BOOL)plainAnswerRow:(NSDictionary*)r{return[r[@"id"]isKindOfClass:NSString.class]&&![r[@"images"]count]&&![r[@"files"]count]&&![r[@"unsupported"]count]&&!r[@"toolOperation"]&&!r[@"handoffRevision"]&&![r[@"detached"]boolValue];}
// Built answer cards are kept per message (up to 100, least recently used first out): scrolling back
// does not rebuild Markdown. A card on screen is never dropped; only 8 keep their bitmaps (trimCardBitmaps).
- (CGXAnswerCardView*)cardForRow:(NSDictionary*)r{
 NSString*identifier=r[@"id"];CGXAnswerCardView*c=identifier?_cards[identifier]:nil;
 if(!c){c=[[[CGXAnswerCardView alloc]initWithFrame:CGRectMake(0,0,_table.bounds.size.width?:320,100)]autorelease];if(identifier){_cards[identifier]=c;[_cardOrder addObject:identifier];while(_cardOrder.count>100){NSString*old=_cardOrder[0];CGXAnswerCardView*o=_cards[old];if(!o.window){o.delegate=nil;o.codeDelegate=nil;[_cards removeObjectForKey:old];}[_cardOrder removeObjectAtIndex:0];}}}
 else{[_cardOrder removeObject:identifier];[_cardOrder addObject:identifier];}
 return c;
}
- (NSSet*)visibleCards{NSMutableSet*v=[NSMutableSet set];for(UITableViewCell*cell in _table.visibleCells)if([cell isKindOfClass:CGXChatMessageCell.class]&&((CGXChatMessageCell*)cell).item)[v addObject:((CGXChatMessageCell*)cell).item];return v;}
// Memory warning: built cards that are not on screen go (rebuilt when needed); heights stay (they are
// small). A card held by a cell waiting for reuse is not on screen either.
- (void)memoryWarning:(NSNotification*)n{(void)n;if(!self.isViewLoaded)return;NSSet*shown=[self visibleCards];for(NSString*k in _cards.allKeys){CGXAnswerCardView*c=_cards[k];if(![shown containsObject:c]){[c discardRenderedText];c.delegate=nil;c.codeDelegate=nil;[_cards removeObjectForKey:k];[_cardOrder removeObject:k];}}[_measureCard discardRenderedText];[_partCache removeAllObjects];}
// Cards kept for scrolling back hold their text bitmaps (about 2.5 MB for a screen of text). Only the
// most recently shown keep them; older ones keep their views and draw again if they come back.
- (void)trimCardBitmaps{NSUInteger keep=8,n=_cardOrder.count;if(n<=keep)return;NSSet*shown=[self visibleCards];for(NSUInteger i=0;i+keep<n;i++){CGXAnswerCardView*c=_cards[_cardOrder[i]];if(c&&![shown containsObject:c])[c discardRenderedText];}}
- (void)renderTitle{
 if(!_titleView)return;NSString*title=_state.temporary?CGXL(@"Temporary chat"):_conversationTitle.length?_conversationTitle:(_state.conversationId?CGXL(@"Chat"):CGXL(@"New chat"));
 BOOL auth=[_summary[@"authenticated"]boolValue];NSString*sub=nil;BOOL caret=NO;
 if(_state.loaded&&_sessionReady&&[self modelsAvailable]){
  if(auth&&!_catalog.loaded&&!_catalog.busy&&!_catalog.issue){_catalog.delegate=self;[_catalog load];}
  if(_catalog.loaded){sub=_catalog.title?:[_catalog titleForModel:_catalog.catalogDefaultModelId effort:nil];if(!sub.length&&_catalog.items.count)sub=CGXL(@"Choose a model");caret=sub.length>0;}
 }
 if(CGXIsPad()){
  BOOL modelChanged=(sub!=_padModelTitle)&&![sub isEqual:_padModelTitle];
  if(modelChanged){[_padModelTitle release];_padModelTitle=[sub copy];}
  [_titleView setTitle:title subtitle:nil lamp:CGXLampOK showsLamp:NO caret:NO];
  _titleView.variant=[self barVariant];_titleView.accessibilityTraits=UIAccessibilityTraitHeader;_titleView.accessibilityHint=nil;
  _titleView.accessibilityLabel=title;_titleView.accessibilityIdentifier=@"chat.conversation.status";
  if(modelChanged)[self renderActionsButton];
 }else{
  [_titleView setTitle:title subtitle:sub lamp:CGXLampOK showsLamp:NO caret:caret];_titleView.variant=[self barVariant];_titleView.accessibilityTraits=caret?UIAccessibilityTraitButton:UIAccessibilityTraitStaticText;_titleView.accessibilityHint=caret?CGXL(@"Chooses the model for the next messages"):nil;
  _titleView.accessibilityLabel=sub?[NSString stringWithFormat:@"%@, %@",title,sub]:title;_titleView.accessibilityIdentifier=@"chat.conversation.status";
 }
 if(_state.sending&&!_clock){_clock=[NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(clockTick)userInfo:nil repeats:YES];}
 else if(!_state.sending&&_clock&&!(_composer.dictating&&[_dictation.phase isEqual:@"recording"])){[_clock invalidate];_clock=nil;} // the dictation counter shares this timer
}
- (void)clockTick{[self renderTitle];
 if(_imageMaking){BOOL shown=NO;for(NSDictionary*r in _rows)if([r[@"makingImage"]boolValue])shown=YES;
  if(!shown){[_imageMaking release];_imageMaking=nil;}else{double t=CFAbsoluteTimeGetCurrent()-_imageMakingSince;[_imageMaking setProgress:.92*(1-exp(-t/45))];}}if(_composer.dictating&&[_dictation.phase isEqual:@"recording"])_composer.dictationView.elapsed=_dictationStarted?-_dictationStarted.timeIntervalSinceNow:0;}

- (BOOL)uncertainShownInAnswer{for(NSDictionary*r in _rows.reverseObjectEnumerator)if([r[@"kind"]isEqual:@"answer"])return [r[@"checkAction"]boolValue];return NO;}
- (void)renderBanner{
 BOOL auth=[_summary[@"authenticated"]boolValue];NSString*text=nil,*action=nil;CGXBannerKind kind=CGXBannerError;SEL sel=NULL;
 if(_summary&&!auth&&![_summary[@"state"]isEqual:@"validating"]){kind=CGXBannerWarning;text=CGXL(@"The session has expired. Your draft and chats are safe.");action=CGXL(@"Log in");sel=@selector(signIn);}
 else if(_state.uncertain&&!_state.sending&&[self uncertainShownInAnswer]){} // the last answer says it and offers Check
 else if(_state.uncertain&&!_state.sending){kind=CGXBannerWarning;text=_notice?[_notice stringByAppendingString:CGXL(@" The send result is unknown.")]:CGXL(@"The send result is unknown. Check it before sending again.");action=CGXL(@"Check");sel=@selector(reconcile);}
 else if([_conversationInteractions runUncertain]&&!_state.sending){kind=CGXBannerWarning;text=CGXL(@"The result is unknown. It is not sent again; check it before continuing.");action=CGXL(@"Check");sel=@selector(reconcileConversationInteraction);}
 else if(_notice&&_state.rejectedRequest&&!_state.sending){kind=CGXBannerError;text=_notice;action=CGXL(@"Try again");sel=@selector(repeatRejected);} // proven not dispatched: a new explicit operation
 else if(_notice){kind=CGXBannerError;text=_notice;if(!_state.loaded&&_state.conversationId){action=CGXL(@"Retry");sel=@selector(loadConversation);}}
 (void)0;
 if(!text){[_banner removeFromSuperview];[_banner release];_banner=nil;return;}
 if(!_banner||_banner.kind!=kind||![[_banner.actionButton titleForState:UIControlStateNormal]?:@"" isEqual:action?:@""]){[_banner removeFromSuperview];[_banner release];_banner=[[CGXBannerView alloc]initWithKind:kind text:text actionTitle:action];if(sel)[_banner.actionButton addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];_banner.actionButton.accessibilityIdentifier=sel==@selector(reconcile)?@"chat.reconcile":sel==@selector(repeatRejected)?@"chat.repeat":@"chat.banner.action";[self.view addSubview:_banner];}
 _banner.text=text;_banner.accessibilityIdentifier=@"chat.banner";
}

- (void)renderComposer{
 BOOL files=_files.items.count>0;BOOL blocked=!_sessionReady||!_state.loaded||_busy||_state.sending||_state.uncertain||_state.remoteGenerationActive||_conversationInteractions.running||[_actions.diagnostics[@"blocked"]boolValue]||_state.text.length>16000||(files&&[_files blocksSend])||(files&&_webSearch);
 NSString*draft=[self displayDraft];if(![_composer.text isEqual:draft]&&!_composer.textView.isFirstResponder)_composer.text=draft;
 _composer.showsPlus=[self plusAvailable];_composer.plusButton.enabled=_sessionReady&&!_state.sending&&!_state.uncertain;_composer.plusButton.accessibilityIdentifier=@"chat.plus";_composer.voiceAvailable=CGXVoiceConversationAvailable(_core)&&!blocked&&!_state.temporary&&!files&&!_webSearch&&!_conversationInteractions.wantsSend&&[_dictation.phase isEqual:@"idle"];_composer.expandAvailable=[self expandAvailable];
 NSArray*items=_files.items;NSString*signature=[NSString stringWithFormat:@"%@|%@",items,_webSearch&&files?@"conflict":_files.notice?:@""];
 if(![signature isEqual:_traySignature]){[_traySignature release];_traySignature=[signature copy];_composer.attachments=CGXDraftTrayAttachments(items);_composer.trayNote=_webSearch&&files?CGXL(@"Web search sends text only. Remove the files or turn web search off."):_files.notice;}
 if(_webSearch!=_chipShown){_chipShown=_webSearch;[_composer setModeChipTitle:_webSearch?CGXL(@"Web search"):nil glyph:@"globe" color:CGXChipBlue];if(!_webSearch)[_conversationInteractions refreshModeChip];}
 _composer.dictationView.cancelsRecognition=[self supportsFeature:CGXChatFeatureDictationCancel];
 _composer.dictationView.failureText=_dictation.uncertain?CGXL(@"The recognition result is unknown. It is not repeated, so the recording is not uploaded twice. Cancel deletes it."):nil;
 _composer.showsMic=[self dictationAvailable];_composer.micButton.enabled=_sessionReady&&_state.loaded&&!_busy&&!_state.sending&&!_state.uncertain&&[_dictation.phase isEqual:@"idle"]&&!_dictation.busy;
 _composer.stopAvailable=([self stopAvailable]&&(_actions.canStop||_stopRequest!=nil))||_conversationInteractions.running;_composer.streaming=_state.sending||_conversationInteractions.running;_composer.preparing=_busy&&_sendRequested;
 // beginSend requires non-whitespace text (API text minLength 1): files alone do not make Send available.
 if(![[_composer.text?:@"" stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]length])blocked=YES;
 _composer.sendBlocked=blocked;_composer.editable=!_state.uncertain;
 CGXApplyControlAccessibility(_composer.sendButton,_composer.sendMode==CGXSendModeStop?CGXL(@"Stop generating"):CGXL(@"Send"),_composer.sendMode==CGXSendModeStop?CGXL(@"Asks ChatGPT to stop the response"):@"",_composer.sendEnabled);
 _composer.sendButton.accessibilityIdentifier=_composer.sendMode==CGXSendModeStop?@"chat.stop":@"chat.send";
 CGXApplyControlAccessibility(_composer.micButton,CGXL(@"Dictation"),CGXL(@"Opens dictation. Recording starts with a separate button"),_composer.micButton.enabled);
}

- (void)render:(BOOL)scroll{
 // While a safe Retry waits, its reserved draft keeps temporary/model/files (the journal replays them).
 CGXSyncGenerationRetryLock(_state,_actions,_files,[self retryAvailable]);
 if(!self.isViewLoaded)return;
 PSPAN0 NSArray*rows=[self buildRows];BOOL structural=rows.count!=_rows.count;PSPAN(@"r1buildRows")
 // Heights of rows that did not change carry over (matched by ID): a stream tick or a reload no longer
 // rebuilds every row's height key (citation resolving, hashing the whole text) for each row.
 NSMutableArray*heights=[NSMutableArray arrayWithCapacity:rows.count];NSMutableDictionary*previous=[NSMutableDictionary dictionaryWithCapacity:_rows.count];
 for(NSUInteger i=0;i<_rows.count&&i<_rowHeights.count;i++){id k=_rows[i][@"id"];if(k&&_rowHeights[i]!=NSNull.null)previous[k]=@[_rows[i],_rowHeights[i]];}
 for(NSDictionary*r in rows){NSArray*p=r[@"id"]?previous[r[@"id"]]:nil;[heights addObject:(p&&[p[0]isEqual:r])?p[1]:NSNull.null];}
 [_rowHeights setArray:heights];
 if(!structural)for(NSUInteger i=0;i<rows.count;i++){NSDictionary*a=rows[i],*b=_rows[i];if(![a[@"id"]isEqual:b[@"id"]]||![a[@"kind"]isEqual:b[@"kind"]]){structural=YES;break;}}
 NSArray*old=[_rows retain];[_rows release];_rows=[rows retain];
 if(_imageMaking){BOOL making=NO;for(NSDictionary*r in rows)if([r[@"makingImage"]boolValue])making=YES;if(!making){[_imageMaking release];_imageMaking=nil;}} // the print is gone with its stage
 PSPAN(@"r2diffPrep") if(structural||!old)[_table reloadData];
 else{
  NSMutableArray*changed=[NSMutableArray array];for(NSUInteger i=0;i<rows.count;i++)if(![rows[i]isEqual:old[i]])[changed addObject:[NSIndexPath indexPathForRow:(NSInteger)i inSection:0]];
  if(changed.count){CFMutableSetRef configured=CFSetCreateMutable(NULL,0,NULL); // row pointers; rows stay alive in _rows
   for(NSIndexPath*p in changed){CGXChatMessageCell*cell=(id)[_table cellForRowAtIndexPath:p];if(cell){[self configureCell:cell index:(NSUInteger)p.row];CFSetAddValue(configured,rows[(NSUInteger)p.row]);}}PSPAN(@"r3configure")
   _configuredRows=configured;[UIView setAnimationsEnabled:NO];[_table beginUpdates];[_table endUpdates];[UIView setAnimationsEnabled:YES];_configuredRows=NULL;CFRelease(configured);PSPAN(@"r4updates")}
 }
 [old release];
 BOOL loadingHistory=_state.conversationId&&!_state.loaded&&!_notice&&_sessionReady;
 _table.hidden=loadingHistory;_historySpinner.activityIndicatorViewStyle=[CGXTheme isDark]?UIActivityIndicatorViewStyleWhite:UIActivityIndicatorViewStyleGray;
 if(loadingHistory)[_historySpinner startAnimating];else[_historySpinner stopAnimating];
 _empty.hidden=rows.count>0||_state.conversationId!=nil;_empty.showsTemporaryToggle=[self temporaryAvailable];_empty.temporarySwitch.on=_state.temporary;
 if(_empty.temporary!=_state.temporary){_empty.temporary=_state.temporary;_empty.title=_state.temporary?CGXL(@"Temporary chat"):CGXL(@"What can I help with?");CGXEmptyChatViewSetMessage(_empty);}
 _refresh.enabled=_sessionReady&&_state.conversationId!=nil&&!_busy&&!_state.sending&&!_state.uncertain&&!_conversationInteractions.running;_refresh.hidden=_state.conversationId==nil;BOOL playerShown=_readAloud.presented;[_extensionActions readAloudBar];[self renderTitle];[self renderBanner];[self renderComposer];[self renderActionsButton];if(playerShown!=_readAloud.presented&&self.view.window)[UIView animateWithDuration:[CGXReadAloudBar presentationDuration]delay:0 options:UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionCurveEaseInOut animations:^{[self layout];[_readAloud layoutIfNeeded];}completion:nil];else[self layout]; // read-aloud player slides in/out with the chat
 PSPAN(@"r5chrome") if(scroll||_stickToBottom)[self scrollToBottom:NO];PSPAN(@"r6scroll")
 // Something new below while the reader is further up: a dot on the scroll-to-bottom button.
 NSDictionary*lastRow=rows.lastObject;NSString*signature=lastRow?[NSString stringWithFormat:@"%@|%lu|%@",lastRow[@"id"],(unsigned long)[lastRow[@"text"]length],lastRow[@"state"]?:@""]:nil;
 if(_lastRowSignature&&signature&&![signature isEqual:_lastRowSignature]&&!_stickToBottom&&!scroll)_toBottom.hasNewContent=YES;
 [_lastRowSignature release];_lastRowSignature=[signature copy];
 _bottomRefresh.enabled=_refresh.enabled&&!_refresh.hidden;[self updateScrollButton:NO];
#ifdef CGX_PERF_PROBE
 if(_state.loaded&&_rows.count&&self.view.window)CGXPerfProbeMark(@"conversationRowsShown");
#endif
}
- (void)scrollToBottom:(BOOL)animated{NSInteger n=[_table numberOfRowsInSection:0];if(n>0)[_table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:n-1 inSection:0]atScrollPosition:UITableViewScrollPositionBottom animated:animated];}
- (void)scrollViewDidScroll:(UIScrollView*)s{if(s!=_table)return;[_bottomRefresh scrollViewDidScroll:s];[self updateScrollButton:YES];if(!s.isDragging)return;_stickToBottom=s.contentOffset.y+s.bounds.size.height>=s.contentSize.height-24;}
- (void)scrollViewDidEndDragging:(UIScrollView*)s willDecelerate:(BOOL)decelerate{(void)decelerate;if(s==_table)[_bottomRefresh scrollViewDidEndDragging:s];}
// Distance from the newest message, in points (0 at the bottom).
- (CGFloat)distanceFromBottom{UIEdgeInsets i=_table.contentInset;CGFloat max=MAX(-i.top,_table.contentSize.height+i.bottom-_table.bounds.size.height);return MAX(0,max-_table.contentOffset.y);}
// The button appears once the reader is most of a screen above the newest message and goes away close
// to it (two thresholds, so it does not flicker at the edge).
- (void)updateScrollButton:(BOOL)animated{
 CGFloat d=[self distanceFromBottom],h=_table.bounds.size.height;BOOL show=_rows.count>0&&!_table.hidden&&(_toBottom.shown?d>h*.35:d>h*.8);
 if(!show&&d<24)_toBottom.hasNewContent=NO;[_toBottom setShown:show animated:animated&&self.view.window!=nil];
}
- (void)scrollToLatest{
 _stickToBottom=YES;_toBottom.hasNewContent=NO;NSInteger n=[_table numberOfRowsInSection:0];if(n<1)return;
 // A long way up: jump to one screen above the end first, so the animation does not build every row between.
 UIEdgeInsets i=_table.contentInset;CGFloat max=MAX(-i.top,_table.contentSize.height+i.bottom-_table.bounds.size.height),h=_table.bounds.size.height;
 if(max-_table.contentOffset.y>h*2)[_table setContentOffset:CGPointMake(0,max-h)animated:NO];
 [self scrollToBottom:YES];[_toBottom setShown:NO animated:YES];
 UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification,nil);
}
- (void)scrollViewWillBeginDragging:(UIScrollView*)s{if(s==_table&&_composer.textView.isFirstResponder&&!_composer.text.length)[_composer resignFirstResponder];}

#pragma mark Table

- (NSInteger)tableView:(UITableView*)t numberOfRowsInSection:(NSInteger)s{(void)t;(void)s;return (NSInteger)_rows.count;}
- (CGFloat)tableView:(UITableView*)t heightForRowAtIndexPath:(NSIndexPath*)p{(void)t;NSUInteger i=(NSUInteger)p.row;
 while(_rowHeights.count<_rows.count)[_rowHeights addObject:NSNull.null];id cached=_rowHeights[i];if(cached!=NSNull.null)return[cached floatValue];
 PSPAN0 CGFloat h=[self heightForRow:_rows[i]index:i];PSPAN(@"heightForRow")if(![_rows[i][@"state"]isEqual:@(CGXAnswerStreaming)])_rowHeights[i]=@(h);return h;}
- (void)configureCell:(CGXChatMessageCell*)cell index:(NSUInteger)i{
 NSDictionary*r=_rows[i];
 if([r[@"kind"]isEqual:@"earlier"]){
  UIView*box=cell.item;UIButton*b=(UIButton*)[box viewWithTag:77];
  if(!b){box=[[[UIView alloc]initWithFrame:cell.contentView.bounds]autorelease];b=[CGXButton buttonWithStyle:CGXButtonStylePill title:CGXL(@"Load earlier messages")];b.tag=77;[b addTarget:self action:@selector(showEarlier)forControlEvents:UIControlEventTouchUpInside];b.accessibilityIdentifier=@"chat.messages.earlier";[box addSubview:b];cell.item=box;}
  CGSize ts=[[b titleForState:UIControlStateNormal]sizeWithFont:b.titleLabel.font];b.frame=CGRectMake(floor(((_table.bounds.size.width?:320)-ts.width-36)/2),13,ts.width+36,26);return;
 }
 if([r[@"kind"]isEqual:@"user"]){CGXUserMessageView*v=(id)cell.item;if(![v isKindOfClass:CGXUserMessageView.class]){v=[[[CGXUserMessageView alloc]initWithFrame:cell.contentView.bounds]autorelease];cell.item=v;}[self configureUser:v row:r index:i];}
 else{
  CGXAnswerCardView*c=[self cardForRow:r];BOOL fresh=c.superview!=cell.contentView;
  if(c.superview&&c.superview!=cell.contentView){for(UITableViewCell*other in _table.visibleCells)if([other isKindOfClass:CGXChatMessageCell.class]&&((CGXChatMessageCell*)other).item==c)((CGXChatMessageCell*)other).item=nil;[c removeFromSuperview];}
  cell.item=c;[self configureAnswer:c row:r index:i];if(fresh)[self trimCardBitmaps];}
 [cell setNeedsLayout];
}
- (UITableViewCell*)tableView:(UITableView*)t cellForRowAtIndexPath:(NSIndexPath*)p{
 NSString*identifier=_rows[(NSUInteger)p.row][@"kind"];CGXChatMessageCell*cell=[t dequeueReusableCellWithIdentifier:identifier];if(!cell)cell=[[[CGXChatMessageCell alloc]initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier]autorelease];
 [self configureCell:cell index:(NSUInteger)p.row];return cell;
}
- (void)showEarlier{
 if(!_windowStart)return;CGFloat oldHeight=_table.contentSize.height,offset=_table.contentOffset.y;_windowStart=_windowStart>40?_windowStart-40:0;_stickToBottom=NO;
 [_rows release];_rows=nil;[_rowHeights removeAllObjects];[self render:NO];[_table layoutIfNeeded];[_table setContentOffset:CGPointMake(0,MAX(-_table.contentInset.top,offset+_table.contentSize.height-oldHeight))animated:NO];
}
- (NSDictionary*)rowForView:(UIView*)v{NSUInteger i=(NSUInteger)v.tag;return i<_rows.count?_rows[i]:nil;}

// The field clears on Send, like Messages. The state keeps the submitted text
// as the draft until the receipt: a send refused before dispatch returns it to
// the field or to the failed "!" bubble when safe retry is available.
- (NSString*)displayDraft{
 NSString*t=_state.text?:@"";NSString*submitted=_actions.submittedText;if(!submitted.length||![t isEqual:submitted])return t;
 if(_state.sending||_state.uncertain||([self retryAvailable]&&_actions.canRetry))return @"";return t;
}

#pragma mark Requests (unchanged Core contract)

// The catalog choice (model + thinking effort) goes into the draft and every new generation
// request; the state refuses it while a safe Retry keeps the reserved draft's options.
- (void)syncModelChoice{BOOL m=[self modelsAvailable];[_state setModelId:m?_catalog.sendModelId:@"web-current"thinkingEffort:m?_catalog.sendThinkingEffort:nil];}
- (void)interactionBeginSend:(NSString *)operation {
 [self discardIncidentOperation];
 [_sendReport release];_sendReport=nil;
 _incidentOperation=[operation copy];
 CGXIncidentBeginSend(_incidentOperation);
}
- (void)interactionEndSend:(NSError *)error uncertain:(BOOL)uncertain {
 if(!_incidentOperation)return;
 [_sendReport release];
 _sendReport=[CGXIncidentEndSend(_incidentOperation,error,uncertain) retain];
 [_incidentOperation release];_incidentOperation=nil;
}
- (void)recordPreparationError:(NSError *)error {
 [self interactionBeginSend:CGXChatUUID()];
 [self interactionEndSend:error uncertain:NO];
 [self renderActionsButton];
}
- (void)prepareDraft{
 if(_busy||_draftPrepared)return;[self syncModelChoice];_busy=YES;[self render:NO];NSUInteger epoch=++_epoch;__block BOOL finished=NO;
 id<CGXAPITask>task=[_core perform:@"messages.newDraft"parameters:[_state draftRequest]event:nil completion:^(NSDictionary*result,NSError*error){finished=YES;if(epoch!=_epoch)return;[_request release];_request=nil;_busy=NO;_draftPrepared=result&&!error;if(_draftPrepared)_files.draftId=_state.draftId;if(error&&_sendRequested)[self recordPreparationError:error];
 BOOL send=_sendRequested&&_draftPrepared;_sendRequested=NO;if(error)[self setNotice:CGXChatErrorText(error)];[self render:NO];if(send)[self sendMessage];}];
 if(!finished&&epoch==_epoch)_request=[task retain];
}
- (void)setNotice:(NSString*)notice{if(notice==_notice||[notice isEqual:_notice])return;[_notice release];_notice=[notice copy];if(notice&&self.view.window)UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,notice);}
- (void)refreshFromBottom:(CGXBottomRefreshView*)control{if(_refresh.refreshing){[control endRefreshing];return;}[self refreshConversation:(id)control];}
- (void)refreshConversation:(CGXRefreshControl*)control {
 if(_busy||_state.sending||_state.uncertain||_conversationInteractions.running||!_sessionReady||!_state.conversationId){[control endRefreshing];return;}
 _historyRefreshes++;_historyPolls=0;[self loadConversation];
}
- (void)pollRemoteHistory:(NSTimer*)timer{(void)timer;_historyPoll=nil;if(!self.view.window||_disposed||!_sessionReady||!_state.awaitingRemoteResponse)return;_historyPolls++;[self loadConversation];}
- (void)scheduleRemoteHistory{
 [_historyPoll invalidate];_historyPoll=nil;if(!_state.awaitingRemoteResponse||_historyPolls>=4||!self.view.window||_disposed||!_sessionReady)return;
 const NSTimeInterval delays[]={5,10,20,30};_historyPoll=[NSTimer scheduledTimerWithTimeInterval:delays[_historyPolls]target:self selector:@selector(pollRemoteHistory:)userInfo:nil repeats:NO];
}
// The pager shows the next variant (an answer regenerated, a prompt edited): a local
// read of the same conversation at that variant's newest leaf. The server's head is
// unchanged; the next message is sent under the branch on screen.
- (void)showVariantOfRow:(NSDictionary*)r{
 NSDictionary*v=r[@"variants"];NSArray*nodes=v[@"nodes"];if(_busy||_state.sending||_state.uncertain||nodes.count<2)return;
 NSString*next=nodes[([v[@"index"]unsignedIntegerValue]+1)%nodes.count];[_branchNode release];_branchNode=[next copy];[self loadConversation];
}
- (void)loadConversation{
 if(_busy||_state.sending||_state.uncertain||!_state.conversationId)return;[_historyPoll invalidate];_historyPoll=nil;_historyReads++;_busy=YES;[self setNotice:nil];[self render:NO];NSUInteger epoch=++_epoch;__block BOOL finished=NO;NSString*identifier=[[_state.conversationId copy]autorelease];
 NSMutableDictionary*read=[NSMutableDictionary dictionaryWithObject:identifier forKey:@"conversationId"];if(_branchNode)read[@"currentNode"]=_branchNode; // the variant the reader shows
 id<CGXAPITask>task=[_core perform:@"history.get"parameters:read event:nil completion:^(NSDictionary*result,NSError*error){finished=YES;if(epoch!=_epoch)return;[_request release];_request=nil;_busy=NO;[_refresh endRefreshing];[_bottomRefresh endRefreshing];BOOL hydrating=_hydrating;_hydrating=NO;
  _windowSet=NO;if(error||![_state acceptConversation:result]){[self setNotice:error?CGXChatErrorText(error):CGXL(@"Could not read this conversation.")];if(hydrating)_recoveryHydrate=YES;} // rows (partial) stay; next activation reads again
  else{_historyReadSuccesses++;if([result[@"title"]isKindOfClass:NSString.class])self.conversationTitle=result[@"title"];[self importDeploymentDraft];[_accountFeatureActions conversationLoaded];[self scheduleRemoteHistory];}
  [self render:_stickToBottom];[_host conversationDidChange:self];[NSNotificationCenter.defaultCenter postNotificationName:@"CGXChatUIChanged"object:self];}];
 if(!finished&&epoch==_epoch)_request=[task retain];
}
- (void)sendMessage{
 if(_busy||!_sessionReady)return;_state.text=_composer.text;
 if([_conversationInteractions wantsSend]){if(_files.items.count){[self setNotice:CGXL(@"This mode sends text only. Remove the files first.")];[self render:NO];return;}[_conversationInteractions send];return;} // explicit tool / project chat operation, never messages.send
 // Resolve an ambiguous catalog before creating a failed bubble that locks
 // its model and files. Choosing a model never sends the draft implicitly.
 if([self modelsAvailable] && _catalog.needsModelChoice && !_state.optionsLocked){
  if(!_catalog.busy)[self titleTapped];
  return;
 }
 if(_webSearch&&[self webSearchAvailable]){[self searchWeb];return;} // explicit mode: search.web instead of messages.send
 [self syncModelChoice];
 if(_files.items.count){[_files checkStatus];if([_files blocksSend]||![_files.draftId isEqual:_state.draftId]){[self setNotice:CGXL(@"Wait until the files are ready, or remove the ones that were not uploaded.")];[self render:NO];return;}_state.attachments=[_files attachedAssetIds];_state.sentAttachments=[_files sentItems];}
 else{_state.attachments=@[];_state.sentAttachments=nil;}
 if(!_draftPrepared){if(![_state.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length||_state.text.length>16000)return;_sendRequested=YES;[self prepareDraft];return;}
 NSDictionary*parameters=[_state beginSend];if(!parameters){[self setNotice:CGXL(@"Enter a message of up to 16,000 characters.")];[self render:NO];return;}
 [self performMessage:@"messages.send"parameters:parameters];
}
- (void)performMessage:(NSString*)operation parameters:(NSDictionary*)parameters{
 BOOL planned=[operation isEqual:@"messages.edit"]||[operation isEqual:@"messages.regenerate"];
 if([operation isEqual:@"messages.send"]||planned){
  [_actions beganSend:parameters]; // Stop observes planned edit/regenerate too
  if(_shelf){[_shelfArmed release];_shelfArmed=[(_state.conversationId?:@"new")copy];}
 }
 if(![operation isEqual:@"messages.reconcile"]){[_recoveryOperation release];_recoveryOperation=[parameters[@"operationId"]copy];_recoveryOff=NO;_recoveryLatched=NO;[_pendingRecovery release];_pendingRecovery=nil;
  // A new send/retry/edit is a new operation: Stop and its "stopped" mark of the old one no longer apply
  // (this was inside the comment above before; reconcile keeps them as before).
  _stopEpoch++;[_stopRequest cancel];[_stopRequest release];_stopRequest=nil;_stopped=NO;[_stopIssue release];_stopIssue=nil;}
 if(![operation isEqual:@"messages.reconcile"]){
  [self interactionBeginSend:parameters[@"operationId"]];
 }
 _busy=YES;[self setNotice:nil];[_sendStarted release];_sendStarted=[NSDate new];_stickToBottom=YES;if(!planned&&[_composer.text isEqual:_actions.submittedText])_composer.text=@"";[self render:YES];NSUInteger epoch=++_epoch;__block BOOL finished=NO;
 id<CGXAPITask>task=[_core perform:operation parameters:parameters event:^(NSDictionary*event){if(epoch!=_epoch)return;[_actions receivedEvent:event];if([_state receiveEvent:event]){if(_state.conversationTitle)self.conversationTitle=_state.conversationTitle;[self scheduleStreamRender];}}
  completion:^(NSDictionary*result,NSError*error){finished=YES;if(epoch!=_epoch)return;[_request release];_request=nil;_busy=NO;[_streamTimer invalidate];_streamTimer=nil;
   [_state finishReceipt:result error:error];[_actions finished:result error:error];
   if(_incidentOperation){
    [self interactionEndSend:error uncertain:_state.uncertain];
   }else if([_state.phase isEqual:@"completed"]){
    [_sendReport release];_sendReport=nil;
   }
   // Retry replays only an ordinary Send; an edit/regenerate proven not dispatched is repeated as a new operation (banner).
   if(planned)[_actions beganSend:@{}];
   BOOL completed=[_state.phase isEqual:@"completed"],branch=completed&&([_state.kind isEqual:@"edit"]||[_state.kind isEqual:@"regenerate"]);
   if(completed&&[_state.kind isEqual:@"send"]){_draftPrepared=NO;if(_files.items.count)[_files clearAfterSend];}if(error)[self setNotice:CGXChatErrorText(error)];
   if(![_composer.text isEqual:[self displayDraft]]&&(!_composer.textView.isFirstResponder||!_composer.text.length))_composer.text=[self displayDraft];
   [self render:YES];[_host conversationDidChange:self];[NSNotificationCenter.defaultCenter postNotificationName:@"CGXChatUIChanged"object:self];
   // Check confirmed the send: the answer that did not arrive is read from history (a restored send hydrates once).
   if([operation isEqual:@"messages.reconcile"]&&[_state.phase isEqual:@"completed"]){if(_recoveryHydrate)[self hydrateRecoveredHistory];else if(!_state.temporary&&_state.conversationId)[self loadConversation];}
   if(branch&&!_state.temporary)[self loadConversation]; // the service's new branch replaces the local rows
   // A finished answer is read back once: code runs, their pictures and sandbox files exist only in history.
   else if(completed&&![operation isEqual:@"messages.reconcile"]&&!_state.temporary&&_state.conversationId)[self loadConversation];}];
 if(!finished&&epoch==_epoch)_request=[task retain];
}
// Stream chunks arrive faster than a long Markdown answer can be laid out on an
// iPhone 5: coalesce them to at most ~6 renders per second.
- (void)scheduleStreamRender{if(_streamTimer)return;_streamTimer=[NSTimer scheduledTimerWithTimeInterval:.16 target:self selector:@selector(streamTick)userInfo:nil repeats:NO];}
- (void)streamTick{_streamTimer=nil;
#ifdef CGX_PERF_PROBE
 CFAbsoluteTime t0=CFAbsoluteTimeGetCurrent();[self render:NO];CGXPerfProbeSample(@"streamRender",CFAbsoluteTimeGetCurrent()-t0);
#else
 [self render:NO];
#endif
}
- (void)retryMessage{if(_busy||!_sessionReady)return;NSDictionary*p=[_actions beginRetry];if(p)[self performMessage:@"messages.retry"parameters:p];}
- (void)stopMessage{
 if(!_sessionReady||_stopRequest)return;NSDictionary*p=[_actions beginStop];if(!p)return;_recoveryOff=YES;[_pendingRecovery release];_pendingRecovery=nil;/* explicit Stop ends automatic recovery */NSUInteger epoch=++_stopEpoch,sendEpoch=_epoch;__block BOOL done=NO;
 id<CGXAPITask>task=[_core perform:@"messages.stop"parameters:p event:nil completion:^(NSDictionary*r,NSError*e){done=YES;if(epoch!=_stopEpoch)return;[_stopRequest release];_stopRequest=nil;if(sendEpoch!=_epoch)return;
  [_stopIssue release];_stopIssue=[(e.userInfo[@"code"]?:@"")copy];BOOL confirmed=!e&&[r[@"serverStopConfirmed"]boolValue];_stopped=confirmed;
  [self setNotice:e?CGXChatErrorText(e):confirmed?(_state.temporary?CGXL(@"ChatGPT confirmed that the response stopped."):CGXL(@"ChatGPT confirmed that the response stopped. Check that the conversation was saved.")):CGXL(@"The response stop was not confirmed.")];
  [self render:NO];[NSNotificationCenter.defaultCenter postNotificationName:@"CGXChatUIChanged"object:self];}];
 if(!done&&epoch==_stopEpoch)_stopRequest=[task retain];[self render:NO];
}
// Check (banner / "?" badge): the same history-only messages.reconcile the
// automatic recovery uses; its state/message events update the partial answer.
- (void)reconcile{
 if(_busy||_state.sending||!_state.uncertain||!_sessionReady)return;NSDictionary*p=[_state beginRecovery];if(p)[self performMessage:@"messages.reconcile"parameters:p];
}

#pragma mark Message edits, regeneration, and web search

- (void)editMessage:(NSString*)identifier text:(NSString*)text{
 if(_busy||!_sessionReady)return;[self syncModelChoice];NSDictionary*p=[_state beginEditMessage:identifier text:text];
 if(!p){[self setNotice:CGXL(@"This message cannot be edited now.")];[self render:NO];return;}
 [self performMessage:@"messages.edit"parameters:p]; // the typed draft stays in the field
}
- (void)regenerate:(NSString*)identifier{
 if(_busy||!_sessionReady)return;[self syncModelChoice];NSDictionary*p=[_state beginRegenerate:identifier];if(p)[self performMessage:@"messages.regenerate"parameters:p];
}
- (void)repeatRejected{
 if(_busy||!_sessionReady)return;[self syncModelChoice];NSString*operation=[[_state.rejectedRequest[@"operation"]copy]autorelease];NSDictionary*p=[_state beginRepeatRejected];if(p)[self performMessage:operation parameters:p];
}
- (void)searchWeb{
 if(_busy||!_sessionReady)return;
 if(_files.items.count){[self renderComposer];return;}
 [self syncModelChoice]; // the title's model/effort also run the search
 NSDictionary*p=[_state beginWebSearch];if(!p){[self setNotice:CGXL(@"Enter a search query of up to 16,000 characters.")];[self render:NO];return;}
 [self interactionBeginSend:p[@"operationId"]];
 _busy=YES;[self setNotice:nil];[_sendStarted release];_sendStarted=[NSDate new];_stickToBottom=YES;[self render:YES];NSUInteger epoch=++_epoch;__block BOOL finished=NO;
 [self startStatusPoll];
 id<CGXAPITask>task=[_core perform:@"search.web"parameters:p event:nil completion:^(NSDictionary*r,NSError*e){finished=YES;if(epoch!=_epoch)return;[_request release];_request=nil;_busy=NO;[self stopStatusPoll];
  [_state finishWebSearch:r error:e];[self interactionEndSend:e uncertain:_state.uncertain];if(!e)_webSearch=NO; // the mode is per message
  [self setNotice:e?([e.userInfo[@"dispatch"]isEqual:@"none"]?CGXChatErrorText(e):CGXL(@"The web search may still have run. It was not repeated; check your chats before searching again.")):nil];
  if(![_composer.text isEqual:[self displayDraft]]&&(!_composer.textView.isFirstResponder||!_composer.text.length))_composer.text=[self displayDraft];
  [self render:YES];[_host conversationDidChange:self];[NSNotificationCenter.defaultCenter postNotificationName:@"CGXChatUIChanged"object:self];
  }]; // standalone: this chat's branch and parent are untouched, nothing to read back
 if(!finished&&epoch==_epoch)_request=[task retain];
}
// search.web has no event stream: poll the local generation.status (no network) for its truthful phase.
- (void)startStatusPoll{[self stopStatusPoll];if([self statusAvailable])_statusPoll=[[NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(pollStatus)userInfo:nil repeats:YES]retain];}
- (void)stopStatusPoll{[_statusPoll invalidate];[_statusPoll release];_statusPoll=nil;}
- (void)pollStatus{
 NSString*op=_state.operationId;if(!_state.sending||!op){[self stopStatusPoll];return;}
 [_core perform:@"generation.status"parameters:@{@"operationId":op}event:nil completion:^(NSDictionary*r,NSError*e){if(e||![op isEqual:_state.operationId])return;NSString*phase=[NSString stringWithFormat:@"%@|%@",_state.generationPhase,_state.phase];id last=[[_state.messages.lastObject retain]autorelease];
  // Polled once a second: redraw only when the phase or the thinking steps actually changed.
  if([_state receiveEvent:@{@"name":@"status",@"payload":r}]&&(![phase isEqual:[NSString stringWithFormat:@"%@|%@",_state.generationPhase,_state.phase]]||![last isEqual:_state.messages.lastObject]))[self render:NO];}];
}

#pragma mark Recovery of an interrupted send (question + partial persisted by the host)

static BOOL CGXRecoveryString(id v){return[v isKindOfClass:NSString.class]&&[(NSString*)v length]>0;}
- (BOOL)recoverySessionReady{return _sessionReady&&(!_summary||[_summary[@"authenticated"]boolValue]);}
- (BOOL)matchesRecoverySnapshot:(NSDictionary*)s{
 if(![s isKindOfClass:NSDictionary.class]||!CGXRecoveryString(s[@"operationId"]))return NO;
 return[_state.operationId isEqual:s[@"operationId"]]||[_recoveryOperation isEqual:s[@"operationId"]];
}
- (BOOL)restoreRecoverySnapshot:(NSDictionary*)s{
 if(_disposed||![s isKindOfClass:NSDictionary.class]||!CGXRecoveryString(s[@"operationId"])||_busy||_request||_state.sending||_state.uncertain||_state.messages.count||_state.text.length)return NO;
 if(_state.conversationId&&![_state.conversationId isEqual:s[@"conversationId"]])return NO;
 if(![_state restoreRecoverySnapshot:s])return NO;
 [_recoveryOperation release];_recoveryOperation=[s[@"operationId"]copy];_recoveryOff=NO;_draftPrepared=NO;_stopped=NO;_windowSet=NO;
 // The 2-row preview lacks older messages: read the full history once the send is final.
 _recoveryHydrate=_state.conversationId!=nil&&!_state.temporary; // a temporary chat is never read back from history
 // Stop stays available for the recovered operation (no network here).
 if(_state.operationId&&[s[@"request"]isKindOfClass:NSDictionary.class]){NSMutableDictionary*p=[[s[@"request"]mutableCopy]autorelease];p[@"operationId"]=_state.operationId;[_actions beganSend:p];}
 [self setNotice:nil];_stickToBottom=YES;[self render:YES];[_host conversationDidChange:self];[NSNotificationCenter.defaultCenter postNotificationName:@"CGXChatUIChanged"object:self];
 if(!_state.operationId&&self.isViewLoaded)[self hydrateRecoveredHistory]; // completed: final rows from history (else viewDidLoad does it)
 return YES;
}
- (BOOL)resumeRecoverySnapshot:(NSDictionary*)s{
 if(_disposed||![self matchesRecoverySnapshot:s])return NO;
 if(!_state.operationId){[self hydrateRecoveredHistory];return NO;} // already final
 // autoResume NO: keep the partial and the Check banner; never re-send.
 BOOL wanted=[s[@"autoResume"]boolValue]||([s[@"completed"]boolValue]&&_state.uncertain);
 if(!wanted||_recoveryOff||_recoveryLatched||!_state.conversationId||![_state.operationId isEqual:s[@"operationId"]])return NO;
 if(![self recoverySessionReady]){[_pendingRecovery release];_pendingRecovery=[s copy];return NO;}
 if(_busy||_state.sending||!_state.uncertain||[_actions.diagnostics[@"blocked"]boolValue])return NO;
 NSDictionary*p=[_state beginRecovery];if(!p)return NO;
 _recoveryLatched=YES;[_pendingRecovery release];_pendingRecovery=nil;
 [self performMessage:@"messages.reconcile"parameters:p];return YES;
}
- (void)hydrateRecoveredHistory{
 if(!_recoveryHydrate||_hydrateLatched||!_state.conversationId||_busy||_state.sending||_state.uncertain||![self recoverySessionReady])return;
 _recoveryHydrate=NO;_hydrateLatched=YES;_hydrating=YES;[self loadConversation]; // its completion clears _hydrating
}

#pragma mark Composer

- (void)composerViewTextDidChange:(CGXComposerView*)v{_state.text=v.text;[self renderComposer];}
- (void)composerView:(CGXComposerView*)v didChangeHeight:(CGFloat)h{(void)v;(void)h;[UIView animateWithDuration:.15 animations:^{[self layout];}];if(_stickToBottom)[self scrollToBottom:NO];}
- (void)composerViewDidTapSend:(CGXComposerView*)v{(void)v;[self sendMessage];}
- (void)composerViewDidTapStop:(CGXComposerView*)v{(void)v;if([_conversationInteractions stop])return;[self stopMessage];}
- (void)composerViewDidTapVoice:(CGXComposerView*)view{
 (void)view;if(!_composer.voiceAvailable||_state.text.length||_state.sending||_busy)return;
 [_composer resignFirstResponder];[_extensionActions stopPlayback];[self syncModelChoice];
 if(!_voiceConversation){_voiceConversation=[[CGXVoiceConversationController alloc]initWithCore:_core];_voiceConversation.host=self;}
 [self presentViewController:_voiceConversation animated:YES completion:^{[_voiceConversation beginInConversation:_state.conversationId model:_state.modelId effort:_state.thinkingEffort];}];
}
- (void)voiceConversation:(CGXVoiceConversationController*)voice endedInConversation:(NSString*)conversation{
 (void)voice;[self dismissViewControllerAnimated:YES completion:^{
  if(conversation&&!_state.conversationId&&!_state.text.length){[_state release];_state=[[CGXChatConversationState alloc]initWithConversationId:conversation];_draftPrepared=NO;}
  if([conversation isEqual:_state.conversationId]){[self loadConversation];[_host conversationDidChange:self];}
  [self render:NO];
 }];
}
- (void)composerViewDidTapMic:(CGXComposerView*)v{(void)v;if([_conversationInteractions streamingAvailable]){[_extensionActions stopPlayback];[_composer resignFirstResponder];[_conversationInteractions startStreaming];return;}[self dictationStart];}
// «+»: camera / photos / Open In files (assets.acquire → upload → attach), explicit web search, translation.
- (void)composerViewDidTapPlus:(CGXComposerView*)v{
 (void)v;if(![self plusAvailable])return;[_composer resignFirstResponder];NSMutableArray*items=[NSMutableArray array],*actions=[NSMutableArray array];
 if([self attachAvailable])[_files loadLimits];
 if([self cameraAvailable]){[items addObject:[CGXActivityItem itemWithTitle:CGXL(@"Camera")glyph:@"camera" tile:CGXTileGraphite]];[actions addObject:@"camera"];}
 if([self photosAvailable]){[items addObject:[CGXActivityItem itemWithTitle:CGXL(@"Photos")glyph:@"photo" tile:CGXTileBlue]];[actions addObject:@"photo_library"];}
 if([self filesAvailable]){[items addObject:[CGXActivityItem itemWithTitle:CGXL(@"Files")glyph:@"file" tile:CGXTileGray]];[actions addObject:@"document"];}
 if([self webSearchAvailable]){CGXActivityItem*i=[CGXActivityItem itemWithTitle:CGXL(@"Web search")glyph:@"globe" tile:CGXTileTeal];i.on=_webSearch;[items addObject:i];[actions addObject:@"search"];}
 [_conversationInteractions addPlusItems:items actions:actions];[_accountFeatureActions addPlusItems:items actions:actions];
 [_plusActions release];_plusActions=[actions copy];
 NSString*title=[self attachAvailable]?[NSString stringWithFormat:CGXL(@"Up to %lu files · %@ each"),(unsigned long)([_files.limits[@"maxCount"]unsignedIntegerValue]?:4),CGXFormatByteCount([_files.limits[@"maxBytes"]unsignedLongLongValue]?:8*1024*1024)]:nil;
 CGXActivitySheet*sheet=[[[CGXActivitySheet alloc]initWithTitle:title items:items]autorelease];sheet.delegate=self;sheet.accessibilityIdentifier=@"chat.plus.sheet";if(CGXIsPad())[sheet showFromRect:_composer.plusButton.frame inView:_composer];else[sheet showInView:self.view.window?:self.view];
}
- (void)activitySheet:(CGXActivitySheet*)sheet didSelectItemAtIndex:(NSUInteger)index{
 (void)sheet;if(index>=_plusActions.count)return;NSString*action=_plusActions[index];
 if([action isEqual:@"search"]){if(_conversationInteractions.toolMode||_conversationInteractions.sendMode)[_conversationInteractions clearToolMode];_webSearch=!_webSearch;[self renderComposer];[self layout];UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,_webSearch?CGXL(@"Web search is on for the next message"):CGXL(@"Web search is off"));return;}
 if([action isEqual:@"translate"]){[self openTranslation:_composer.text];return;}
 if([action isEqual:@"library"]&&!_draftPrepared&&!_busy)[self prepareDraft]; // Library attaches to this chat's draft
 if(([action hasPrefix:@"tool:"]||[action hasPrefix:@"account-feature:"])&&_webSearch){_webSearch=NO;[self renderComposer];} // one mode at a time
 if([_extensionActions handlePlusAction:action])return;
 if([_accountFeatureActions handlePlusAction:action])return;
 if([_conversationInteractions handlePlusAction:action])return;
 [self attachFrom:action replacing:nil];
}
- (void)composerViewDidClearMode:(CGXComposerView*)v{(void)v;_webSearch=NO;if(_conversationInteractions.toolMode)[_conversationInteractions clearToolMode];[self renderComposer];[self layout];}
- (void)attachFrom:(NSString*)source replacing:(NSString*)key{
 if(!_sessionReady||_state.sending||_state.uncertain||[self explainRetryLock])return;
 if(![_files acquireFrom:source replacing:key])return; // never sends: the file waits in the tray
 if(!_draftPrepared&&!_busy)[self prepareDraft];
}
- (NSDictionary*)trayItem:(NSUInteger)index{NSArray*items=_files.items;return index<items.count?items[index]:nil;}
- (void)composerView:(CGXComposerView*)v didRemoveAttachmentAtIndex:(NSUInteger)index{(void)v;NSDictionary*i=[self trayItem:index];if(i&&!_state.sending)[_files remove:i[@"key"]];} // the running send's draft is not changed under it
- (void)composerView:(CGXComposerView*)v didTapAttachmentAtIndex:(NSUInteger)index{
 (void)v;NSDictionary*i=[self trayItem:index];if(!i||_state.sending)return;NSString*key=[[i[@"key"]copy]autorelease],*phase=i[@"phase"];NSMutableArray*buttons=[NSMutableArray array];
 BOOL retry=([phase isEqual:@"failed"]&&[i[@"retryable"]boolValue])||([phase isEqual:@"ready"]&&![i[@"attached"]boolValue]);
 BOOL locked=_state.optionsLocked;if(locked||_files.halted)retry=NO;
 BOOL replace=!locked&&!_files.halted&&[self supportsFeature:CGXChatFeatureAttachmentEdit]&&![phase isEqual:@"acquiring"]&&[self attachAvailable],check=[self supportsFeature:CGXChatFeatureExpiry]&&[phase isEqual:@"ready"]&&[i[@"attached"]boolValue];
 if([phase isEqual:@"uncertain"]&&!locked&&!_files.halted)[buttons addObject:CGXL(@"Check upload")];
 if(retry)[buttons addObject:CGXL(@"Try again")];if(replace)[buttons addObject:CGXL(@"Replace…")];if(check)[buttons addObject:CGXL(@"Check availability")];
 NSString*title=[NSString stringWithFormat:@"%@\n%@",[i[@"name"]length]?i[@"name"]:CGXL(@"File"),CGXDraftAttachmentStatus(i)];
 if(locked)title=[title stringByAppendingFormat:@"\n%@",CGXL(@"The unsent message keeps its files until you send it again or send a new message.")];
 CGXShowActionSheet(self.view.window?:self.view,title,buttons,(locked&&[i[@"attached"]boolValue])?nil:CGXL(@"Remove from message"),^(NSInteger n,NSString*t){
  if(n==-2){[_files remove:key];return;}if(n<0)return;
  if([t isEqual:CGXL(@"Try again")]){if(!_draftPrepared&&!_busy)[self prepareDraft];[_files retry:key];}
  else if([t isEqual:CGXL(@"Check upload")])[_files checkUpload:key];
  else if([t isEqual:CGXL(@"Check availability")])[_files checkStatus];
  else if([t isEqual:CGXL(@"Replace…")])[self chooseReplacement:key];
 });
}
- (void)chooseReplacement:(NSString*)key{
 NSMutableArray*buttons=[NSMutableArray array],*sources=[NSMutableArray array];
 if([self cameraAvailable]){[buttons addObject:CGXL(@"Camera")];[sources addObject:@"camera"];}if([self photosAvailable]){[buttons addObject:CGXL(@"Photos")];[sources addObject:@"photo_library"];}if([self filesAvailable]){[buttons addObject:CGXL(@"Files")];[sources addObject:@"document"];}
 CGXShowActionSheet(self.view.window?:self.view,CGXL(@"The current file stays in the message until the new one is ready."),buttons,nil,^(NSInteger n,NSString*t){(void)t;if(n>=0&&(NSUInteger)n<sources.count)[self attachFrom:sources[(NSUInteger)n]replacing:key];});
}
// "Open in…" for a downloaded answer file: a copy of its verified bytes, under its own name in a
// private temporary folder, goes to the system preview (Quick Look, with its own Open in… and
// Print); the folder is removed when the preview or menu closes.
- (void)openFileTapped:(UIButton*)b{
 NSDictionary*t=objc_getAssociatedObject(b,@selector(downloadTapped:));if(t)[self openAsset:t[@"assetId"]name:t[@"name"]from:b];
}
- (void)openAsset:(NSString*)assetId name:(NSString*)fileName from:(UIView*)b{
 if(!assetId.length||_fileOpen)return;
 NSData*data=CGXAttachmentFileData(assetId);NSString*name=[[(fileName?:@"")stringByReplacingOccurrencesOfString:@"/" withString:@"_"]stringByReplacingOccurrencesOfString:@":" withString:@"_"];
 if([name hasPrefix:@"."]||!name.length)name=[@"file" stringByAppendingString:name];
 NSString*folder=[NSTemporaryDirectory()stringByAppendingPathComponent:[@"open-" stringByAppendingString:CGXChatUUID()]];NSString*path=[folder stringByAppendingPathComponent:name];
 if(!data.length||![NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700}error:NULL]||![data writeToFile:path options:NSDataWritingAtomic|NSDataWritingFileProtectionComplete error:NULL]){
  [NSFileManager.defaultManager removeItemAtPath:folder error:NULL];[CGXHUD showText:CGXL(@"The file could not be opened.")kind:CGXHUDTextOnly inView:self.view.window seconds:2];return;}
 _fileOpenFolder=[folder copy];_fileOpen=[[UIDocumentInteractionController interactionControllerWithURL:[NSURL fileURLWithPath:path]]retain];_fileOpen.delegate=self;_fileOpen.name=name;
 if(![_fileOpen presentPreviewAnimated:YES]&&![_fileOpen presentOptionsMenuFromRect:[b convertRect:b.bounds toView:self.view]inView:self.view animated:YES])[self closeFileOpen];
}
- (void)closeFileOpen{_fileOpen.delegate=nil;[_fileOpen autorelease];_fileOpen=nil;if(_fileOpenFolder)[NSFileManager.defaultManager removeItemAtPath:_fileOpenFolder error:NULL];[_fileOpenFolder release];_fileOpenFolder=nil;}
- (UIViewController*)documentInteractionControllerViewControllerForPreview:(UIDocumentInteractionController*)c{return self.navigationController?:self;}
- (void)documentInteractionControllerDidEndPreview:(UIDocumentInteractionController*)c{[self closeFileOpen];}
- (void)documentInteractionControllerDidDismissOptionsMenu:(UIDocumentInteractionController*)c{[self performSelector:@selector(closeFileOpenUnlessSending)withObject:nil afterDelay:0];}
- (void)documentInteractionController:(UIDocumentInteractionController*)c willBeginSendingToApplication:(NSString*)app{_fileOpenSending=YES;}
- (void)documentInteractionController:(UIDocumentInteractionController*)c didEndSendingToApplication:(NSString*)app{_fileOpenSending=NO;[self closeFileOpen];}
- (void)closeFileOpenUnlessSending{if(!_fileOpenSending)[self closeFileOpen];}
- (void)downloadTapped:(UIButton*)b{
 NSDictionary*t=objc_getAssociatedObject(b,@selector(downloadTapped:));if(!t||!_sessionReady)return;
 [_downloads download:t[@"fileId"]message:t[@"messageId"]conversation:_state.conversationId];
}
// The temporary switch of the empty chat: history_and_training_disabled, never read back from history.
- (BOOL)explainRetryLock{
 if(!_state.optionsLocked)return NO;
 [CGXHUD showText:CGXL(@"The unsent message keeps its options and files until you send it again or send a new message.")kind:CGXHUDTextOnly inView:self.view.window seconds:2];return YES;
}
- (void)temporaryChanged:(UISwitch*)sw{
 if([self explainRetryLock]){sw.on=_state.temporary;return;}
 if(![self temporaryAvailable]||![_state setTemporary:sw.on]){sw.on=_state.temporary;return;}
 _draftPrepared=NO;[_heights removeAllObjects];[CGXTheme styleNavigationBar:self.navigationController.navigationBar variant:[self barVariant]];[self render:NO];
 UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,_state.temporary?CGXL(@"Temporary chat is on"):CGXL(@"Temporary chat is off"));
}
// The title's model line: models.list once, then the catalog choice (models.select of a
// version/mode and its thinking effort). The picker asks again before every change.
- (UIViewController*)modelPicker{
 return CGXCreateModelPicker(_catalog,^BOOL{
  if(_disposed||_state.sending||!_sessionReady)return NO;if(!_state.optionsLocked)return YES;
  [CGXHUD showText:CGXL(@"The unsent message keeps its options and files until you send it again or send a new message.")kind:CGXHUDTextOnly inView:self.navigationController.view.window seconds:2];return NO;});
}
- (void)presentModelPicker{
 if(CGXIsPad()){
  [self dismissActivePopover];
  UIViewController*picker=[self modelPicker];
  // The popover is as tall as the list (a stock popover sizes to its content), never
  // taller than the window leaves under the bar, so the modes are not cut off.
  CGFloat h=400;
  if([picker isKindOfClass:UITableViewController.class]){UITableView*t=((UITableViewController*)picker).tableView;t.frame=CGRectMake(0,0,320,2000);[t reloadData];[t layoutIfNeeded];if(t.contentSize.height>0)h=ceil(t.contentSize.height);}
  CGFloat room=(self.view.window?self.view.window.bounds.size.height:1024)-150;
  h=MAX(220,MIN(h,room));
  picker.contentSizeForViewInPopover=CGSizeMake(320,h);
  UINavigationController*nav=[[[UINavigationController alloc]initWithRootViewController:picker]autorelease];
  [CGXTheme styleNavigationBar:nav.navigationBar variant:[CGXTheme defaultBarVariant]];
  nav.contentSizeForViewInPopover=CGSizeMake(320,h+44);
  _popover=[[UIPopoverController alloc]initWithContentViewController:nav];
  _popover.delegate=self;
  if(_modelBarItem)[_popover presentPopoverFromBarButtonItem:_modelBarItem permittedArrowDirections:UIPopoverArrowDirectionUp animated:YES];
  else[_popover presentPopoverFromRect:_titleView.bounds inView:_titleView permittedArrowDirections:UIPopoverArrowDirectionUp animated:YES];
  return;
 }
 [self.navigationController pushViewController:[self modelPicker]animated:YES];
}
- (void)titleTapped{
 if(![self modelsAvailable]||_state.sending||!_sessionReady||[self explainRetryLock])return;
 if(_catalog.loaded&&_catalog.items.count){[_composer resignFirstResponder];[self presentModelPicker];return;}
 _wantsPicker=YES;_catalog.delegate=self;if(![_catalog load])return;[self renderTitle];
}
- (void)chatModelDidChange:(id)model{
 if(model==_files){[self renderComposer];[self layout];if(_files.items.count&&!_draftPrepared&&!_busy&&_sessionReady&&!_state.sending)[self prepareDraft];return;}
 if(model==_downloads||model==_shelf){[self render:NO];return;}
 if(model==_catalog){if(!_catalog.busy&&_catalog.loaded&&!_state.conversationId&&!_state.messages.count&&_sessionReady)[_accountFeatureActions newChatOpened]; // the Auto preference waits for the catalog (one bounded read, latched)
  if(_wantsPicker&&!_catalog.busy){_wantsPicker=NO;
   if(_catalog.issue&&!_catalog.items.count&&!_incidentOperation&&!_sendReport)
    [self recordPreparationError:CGXAPIErrorWithStage(CGXAPIError(_catalog.issue,@"none"),@"M1")];
   if(_catalog.loaded&&_catalog.items.count&&self.view.window&&self.navigationController.topViewController==self){UIView*w=self.view.window;[self presentModelPicker];
    if(_catalog.choiceDropped)[CGXHUD showText:CGXL(@"The previously chosen model option is no longer offered, so the default is used.")kind:CGXHUDTextOnly inView:w seconds:2.2];}
   else[CGXHUD showText:_catalog.issue?CGXChatErrorText(CGXAPIErrorWithStage(CGXAPIError(_catalog.issue,@"none"),@"M1")):CGXL(@"No models were received for this account.")kind:CGXHUDTextOnly inView:self.view.window seconds:1.6];}
  else if(self.navigationController.topViewController==self&&!_catalog.busy){ // an open picker reports its own result
   if([_catalog.issue isEqual:@"default_unknown"])[CGXHUD showText:CGXL(@"The service did not name its default model, so the chosen model stays.")kind:CGXHUDTextOnly inView:self.view.window seconds:2];
   else if(_catalog.issue&&_catalog.loaded)[CGXHUD showText:CGXChatErrorText(CGXAPIErrorWithStage(CGXAPIError(_catalog.issue,@"none"),@"M1"))kind:CGXHUDTextOnly inView:self.view.window seconds:1.6];
   else if(_catalog.choiceDropped)[CGXHUD showText:CGXL(@"The previously chosen model option is no longer offered, so the default is used.")kind:CGXHUDTextOnly inView:self.view.window seconds:2.2];}
  [self renderTitle];[NSNotificationCenter.defaultCenter postNotificationName:@"CGXChatUIChanged"object:self];}
}
// Full-screen editor context (tests/chat-keyboard): Done applies only while it is unchanged. Background,
// owner/credential change and teardown bump the epoch; the Core generation, chat, draft and the field's
// text must also be the ones it opened with, else the old editor's text is dropped and the draft stays.
static NSDictionary*CGXChatEditorContext(NSUInteger epoch,NSUInteger generation,NSString*conversationId,NSString*draftId,NSString*text){
 return @{@"epoch":@(epoch),@"generation":@(generation),@"conversationId":conversationId?:(id)NSNull.null,@"draftId":draftId?:(id)NSNull.null,@"text":text?:@""};
}
- (NSDictionary*)editorContext{return CGXChatEditorContext(_editorEpoch,CGXOperationContextGeneration(_core),_state.conversationId,_state.draftId,_composer.text);}
- (void)composerViewDidTapExpand:(CGXComposerView*)v{
 (void)v;if([_conversationInteractions openEditorFromText:_composer.text])return; // composer.editor.* keeps text/selection bound to the draft
 NSDictionary*opened=[self editorContext]; // the fallback (no composer.editor.* binding) applies only into this exact context
 CGXChatTextEditorController*e=[[[CGXChatTextEditorController alloc]initWithTitle:CGXL(@"Message")text:_composer.text completion:^(NSString*text){if(!text||_disposed||![opened isEqual:[self editorContext]])return;_state.text=text;_composer.text=text;[self renderComposer];}]autorelease];
 [CGXTheme presentFormSheet:[[[UINavigationController alloc]initWithRootViewController:e]autorelease]fromViewController:self animated:YES completion:nil];
}

#pragma mark Inline dictation

- (void)showDictation{
 if(![self dictationAvailable])return;_composer.dictating=YES;CGXDictationView*d=_composer.dictationView;d.cancelAvailable=YES;
 NSString*phase=_dictation.phase;d.state=[@[@"transcribing"]containsObject:phase]?CGXDictationRecognising:[@[@"failed",@"uncertain"]containsObject:phase]?CGXDictationFailed:CGXDictationRecording;
 if([phase isEqual:@"recording"])d.elapsed=_dictationStarted?-_dictationStarted.timeIntervalSinceNow:0;
 d.doneButton.enabled=!_dictation.busy&&([phase isEqual:@"recording"]||[phase isEqual:@"stopped"]||[phase isEqual:@"recoverable"]||(_dictation.canRetry));
 d.accessibilityLabel=[phase isEqual:@"recording"]?CGXL(@"The microphone is on. Tap Stop recording."):phase;
 if(_dictation.uncertain)d.doneButton.enabled=NO;
 if([phase isEqual:@"recording"]&&!_clock)_clock=[NSTimer scheduledTimerWithTimeInterval:.5 target:self selector:@selector(clockTick)userInfo:nil repeats:YES];
 [self layout];
}
- (void)hideDictation{_composer.dictating=NO;_dictationDone=NO;if(!_state.sending){[_clock invalidate];_clock=nil;}[self layout];[self renderComposer];}
- (void)dictationStart{
 if(!_composer.micButton.enabled)return;[_extensionActions stopPlayback];[_conversationInteractions stopPlayback];[_composer resignFirstResponder];_dictationInserted=NO;_dictationDone=NO;[_dictationStarted release];_dictationStarted=[NSDate new];[_dictation start];[self showDictationIfActive];
}
- (void)dictationDone{
 if(_conversationInteractions.streaming){[_conversationInteractions stopStreaming];return;}
 NSString*phase=_dictation.phase;_dictationDone=YES;
 if([phase isEqual:@"recording"]||[phase isEqual:@"recoverable"])[_dictation stop];
 else if([phase isEqual:@"stopped"])[_dictation transcribe];
 else if(_dictation.canRetry)[_dictation retry];
 [self showDictationIfActive];
}
// A completion can arrive synchronously inside start/stop/transcribe/retry (local or
// pre-dispatch replies, fake recorder): dictationChanged: may already have inserted the
// text, discarded the recording and hidden the row. Reopen only while the model still has
// a recording or a request in flight (recording, stopped, transcribing, failed, uncertain…).
- (void)showDictationIfActive{if(_dictation.busy||![_dictation.phase isEqual:@"idle"])[self showDictation];}
- (void)dictationCancel{if(_conversationInteractions.streaming){[_conversationInteractions cancelStreaming];return;}_dictationDone=NO;if(_dictation.recordingId)[_dictation discard];else[self hideDictation];}
- (void)dictationChanged:(CGXDictationModel*)d{
 NSString*identifier=d.recordingId;if(identifier)[NSUserDefaults.standardUserDefaults setObject:identifier forKey:CGXActiveRecordingPreferenceKey];else[NSUserDefaults.standardUserDefaults removeObjectForKey:CGXActiveRecordingPreferenceKey];
 NSString*phase=d.phase;
 if([phase isEqual:@"idle"]){if(d.issue.length)[CGXHUD showText:CGXChatErrorText(CGXAPIError(d.issue,@"none"))kind:CGXHUDTextOnly inView:self.view.window seconds:2];[self hideDictation];}
 else if([phase isEqual:@"stopped"]&&_dictationDone&&d.canTranscribe)[d transcribe];
 else if([phase isEqual:@"transcribed"]){
  if(!_dictationInserted&&[self insertDictationText:d]){_dictationInserted=YES;[d discard];[CGXHUD showText:CGXL(@"Text inserted into the message field. Send it from the chat when you are ready.")kind:CGXHUDTextOnly inView:self.view.window seconds:1.6];}
  else if(!_dictationInserted)[self showDictation];
 }
 if(_composer.dictating&&![phase isEqual:@"idle"])[self showDictation];
 if([phase isEqual:@"failed"]||[phase isEqual:@"uncertain"])UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,CGXChatErrorText(CGXAPIError(d.issue.length?d.issue:@"unknown",d.uncertain?@"possible":@"none")));
 [self renderComposer];[NSNotificationCenter.defaultCenter postNotificationName:@"CGXChatUIChanged"object:self];
}
- (BOOL)insertDictationText:(CGXDictationModel*)dictation{
 if(dictation!=_dictation||!_sessionReady||_busy||_state.sending||_state.uncertain)return NO;
 NSRange range=_composer.textView.selectedRange;if(range.location==NSNotFound||range.location>_state.text.length)range=NSMakeRange(_state.text.length,0);
 NSString*text=[dictation insertingInto:_state.text range:range];if(!text)return NO;_state.text=text;_composer.text=text;[self renderComposer];return YES;
}
- (BOOL)setDictationLimitMS:(NSUInteger)ms{if(ms<1||ms>60000)return NO;_dictation.maximumDurationMS=ms;return _dictation.maximumDurationMS==ms;}

#pragma mark Messages: copy, select, links, sources, retry/check

- (void)copyText:(NSString*)text messageId:(NSString*)identifier announce:(NSString*)announce{[self copyText:text html:nil messageId:identifier announce:announce];}
// html: an answer with a table also goes to the pasteboard as HTML (rich editors get the table).
- (void)copyText:(NSString*)text html:(NSString*)html messageId:(NSString*)identifier announce:(NSString*)announce{
 NSDictionary*p=CGXMessageCopyParameters(identifier?:@"message",text?:@"");if(!p)return;UIView*hudHost=self.view.window;html=[[html copy]autorelease];
 [_core perform:@"content.copy"parameters:p event:nil completion:^(NSDictionary*r,NSError*e){if(e)return;NSString*t=r[@"text"];if(html.length&&[t isKindOfClass:NSString.class])[UIPasteboard generalPasteboard].items=@[@{@"public.utf8-plain-text":t,@"public.html":html}];else [UIPasteboard generalPasteboard].string=t;[CGXHUD showText:announce kind:CGXHUDDone inView:hudHost seconds:0];UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,announce);}];
}
- (void)userMessageViewDidRequestEdit:(CGXUserMessageView*)v{
 NSDictionary*r=[self rowForView:v];if(![r[@"editable"]boolValue]||![_state canEditMessage:r[@"id"]])return;NSString*identifier=[[r[@"id"]copy]autorelease],*original=[[r[@"text"]copy]autorelease];[_composer resignFirstResponder];
 CGXChatTextEditorController*e=[[[CGXChatTextEditorController alloc]initWithTitle:CGXL(@"Edit message")text:original completion:^(NSString*text){if(!text||[text isEqual:original])return;[self editMessage:identifier text:text];}]autorelease];
 [CGXTheme presentFormSheet:[[[UINavigationController alloc]initWithRootViewController:e]autorelease]fromViewController:self animated:YES completion:nil];
}
- (void)userMessageViewDidRequestCopy:(CGXUserMessageView*)v{NSDictionary*r=[self rowForView:v];[self copyText:r[@"text"]messageId:r[@"id"]announce:CGXL(@"Copied")];}
- (void)userMessageViewDidTapPager:(CGXUserMessageView*)v{[self showVariantOfRow:[self rowForView:v]];}
- (void)userMessageViewDidTapBadge:(CGXUserMessageView*)v{
 NSDictionary*r=[self rowForView:v];UIActionSheet*s=nil;NSString*cancel=CGXIsPad()?nil:CGXL(@"Cancel");
 if([r[@"failed"]boolValue]&&_actions.canRetry){s=[[[UIActionSheet alloc]initWithTitle:CGXL(@"The message was not sent. Sending again is safe: it will be sent once.")delegate:self cancelButtonTitle:cancel destructiveButtonTitle:nil otherButtonTitles:CGXL(@"Send again"),_sendReport?CGXL(@"Send error report…"):nil,nil]autorelease];s.tag=CGXSheetRetry;}
 else if(_state.uncertain){s=[[[UIActionSheet alloc]initWithTitle:CGXL(@"The connection dropped after sending. Check the conversation history before sending again.")delegate:self cancelButtonTitle:cancel destructiveButtonTitle:nil otherButtonTitles:CGXL(@"Check in history"),_sendReport?CGXL(@"Send error report…"):nil,nil]autorelease];s.tag=CGXSheetCheck;}
 [self trackSheet:s];if(CGXIsPad()&&v.window)[s showFromRect:v.bounds inView:v animated:YES];else[s showInView:self.view.window?:self.view];
}
- (void)answerCardDidRequestCopy:(CGXAnswerCardView*)c{NSDictionary*r=[self rowForView:c];[self copyText:[c readableText]html:[self richText]&&r?[CGXMarkdownView tableHTMLFromMarkdown:[self resolvedAnswerForRow:r][@"text"]]:nil messageId:r[@"id"]announce:CGXL(@"Copied")];}
- (void)answerCardDidTapCutAction:(CGXAnswerCardView*)c{(void)c;if(_state.uncertain&&!_state.sending)[self reconcile];}
- (void)answerCardDidTapContinue:(CGXAnswerCardView*)c{NSDictionary*r=[self rowForView:c];if(r)[_conversationInteractions continueRow:r];}
- (void)answerCardDidRequestSelect:(CGXAnswerCardView*)c{[self selectRow:[self rowForView:c]];}
- (BOOL)codeBlockViewShouldCopy:(CGXCodeBlockView*)v{UIView*x=v;while(x&&![x isKindOfClass:CGXAnswerCardView.class])x=x.superview;NSDictionary*r=x?[self rowForView:x]:nil;return r?[_conversationInteractions shouldKitCopyCode:v row:r]:YES;} // content.copyCode
- (void)codeBlockViewDidCopy:(CGXCodeBlockView*)v{NSString*code=v.code;NSDictionary*p=CGXMessageCopyParameters(@"code",code?:@"");if(p)[_core perform:@"content.copy"parameters:p event:nil completion:^(NSDictionary*r,NSError*e){if(!e)[UIPasteboard generalPasteboard].string=r[@"text"];}];[CGXHUD showText:CGXL(@"Copied")kind:CGXHUDDone inView:self.view.window seconds:0];}
- (void)openLink:(NSURL*)url title:(NSString*)title{
 if([_conversationInteractions handleLink:url])return; // app routes (routes.resolve) and shared-chat links (shares.get) stay in the app
 NSString*safe=CGXContentSafeURL(url.absoluteString,NO);if(!safe){[CGXHUD showText:CGXL(@"This link cannot be opened.")kind:CGXHUDTextOnly inView:self.view.window seconds:1.5];return;}
 [_sheetURL release];_sheetURL=[[NSURL URLWithString:safe]retain];NSString*shown=_sheetURL.host?[_sheetURL.host stringByAppendingString:_sheetURL.path.length>1?_sheetURL.path:@""]:safe;(void)title;
 UIActionSheet*s=[[[UIActionSheet alloc]initWithTitle:shown delegate:self cancelButtonTitle:(CGXIsPad()?nil:CGXL(@"Cancel"))destructiveButtonTitle:nil otherButtonTitles:CGXL(@"Open in Safari"),CGXL(@"Copy link"),nil]autorelease];s.tag=CGXSheetLink;[self trackSheet:s];[s showInView:self.view.window?:self.view];
}
- (void)answerCardDidToggleReasoning:(CGXAnswerCardView*)card {
 NSDictionary*r=[self rowForView:card];if(!r[@"id"])return;
 if(card.reasoningExpanded)[_reasoningOpen addObject:r[@"id"]];else[_reasoningOpen removeObject:r[@"id"]];
 [self render:NO];
}
// A visual answer's Cite pill: the same source panel as a Markdown pill, with the answer's own
// rows (site, date, excerpt) where the URL matches one, else what the pill carries.
- (void)answerCard:(CGXAnswerCardView*)c didExpandChart:(NSDictionary*)chart title:(NSString*)title{
 if(![chart isKindOfClass:NSDictionary.class])return;
 [CGXTheme presentFormSheet:[CGXChartViewController navigationControllerWithChart:chart title:title]fromViewController:self animated:YES completion:nil];
}
- (void)answerCard:(CGXAnswerCardView*)c didSelectSources:(NSArray*)sources{
 NSDictionary*r=[self rowForView:c];NSMutableArray*rows=[NSMutableArray array];
 for(NSDictionary*s in sources){NSString*url=[s[@"url"]isKindOfClass:NSURL.class]?[s[@"url"]absoluteString]:nil;if(!url||rows.count>=20)continue;NSDictionary*row=nil;
  for(NSDictionary*k in r[@"sources"])if([k[@"url"]isEqual:url]){row=k;break;}
  if(!row){NSMutableDictionary*m=[NSMutableDictionary dictionaryWithDictionary:@{@"url":url,@"title":[s[@"title"]isKindOfClass:NSString.class]?s[@"title"]:url,@"host":[[NSURL URLWithString:url]host]?:@""}];for(NSString*k in @[@"site",@"snippet"])if([s[k]isKindOfClass:NSString.class])m[k]=s[k];row=m;}
  if(![rows containsObject:row])[rows addObject:row];}
 if(rows.count&&[self sourcesAvailable]&&r[@"id"]){[_sourcesFocus release];_sourcesFocus=[c retain];[self showSources:rows messageId:r[@"id"]];} // VoiceOver comes back to this answer
 else if(sources.count)[self openLink:sources[0][@"url"]title:sources[0][@"title"]];
}
- (void)answerCard:(CGXAnswerCardView*)c didSelectLinkURL:(NSURL*)url title:(NSString*)title{
 if([[url.scheme lowercaseString]isEqual:@"sandbox"]){ // a Code Interpreter file: its card under the answer downloads it, then opens it
  NSDictionary*r=[self rowForView:c];NSUInteger k=0;NSString*key=[@"sandbox:"stringByAppendingString:url.resourceSpecifier?:@""];
  for(NSDictionary*f in r[@"files"]){if([f[@"fileId"]isEqual:key]){NSDictionary*state=k<[r[@"downloads"]count]?r[@"downloads"][k]:@{};
    if([state[@"state"]isEqual:@"saved"])[self openAsset:state[@"assetId"]name:state[@"name"]?:f[@"name"]from:c];
    else if(_sessionReady&&[self downloadAvailable]&&![_downloads download:key message:r[@"id"]conversation:_state.conversationId]&&[state[@"state"]isEqual:@"unavailable"])[CGXHUD showText:CGXL(@"The file stayed in the code sandbox. Open this chat on the web to download it.")kind:CGXHUDTextOnly inView:self.view.window seconds:2.5];
    return;}k++;}
  return;}
 if([[url.scheme lowercaseString]isEqual:@"cgxfollowup"]){ // a suggested follow-up in the text
  NSDictionary*r=[self rowForView:c];NSArray*all=r[@"followups"];NSInteger n=[url.resourceSpecifier integerValue];
  if(n>=0&&(NSUInteger)n<all.count)[self useFollowUp:all[n]row:r];
  return;}
 if([[url.scheme lowercaseString]isEqual:@"cgxcite"]){ // a source pill: the sources it stands for
  NSDictionary*r=[self rowForView:c];NSArray*groups=r?[self resolvedAnswerForRow:r][@"citations"]:nil;NSInteger n=[url.resourceSpecifier integerValue];
  if(n>=0&&(NSUInteger)n<groups.count&&[groups[n]count]&&[self sourcesAvailable]){[_sourcesFocus release];_sourcesFocus=[([CGXMarkdownView viewShowingLink:url inView:c]?:c)retain];[self showSources:groups[n] messageId:r[@"id"]];}
  return;}
 [self openLink:url title:title];}
// Pictures of an answer (CGXChatPictureActions): the viewer shows what the frame shows at
// once, then the full-size picture (the same loader, the same allowed URLs); Save, Copy and
// Share act on that one. A long press offers them without the viewer.
- (CGXChatPictureActions*)pictureActions{if(!_pictureActions){__block CGXChatConversationController*me=self;_pictureActions=[[CGXChatPictureActions alloc]initWithPresenter:self openPage:^(NSURL*page){[me openLink:page title:nil];}];}return _pictureActions;}
- (void)answerCard:(CGXAnswerCardView*)c didSelectImage:(UIImage*)image fullURL:(NSURL*)full title:(NSString*)title{[[self pictureActions]openImage:image fullURL:full title:title returnFocus:c];}
- (void)answerCard:(CGXAnswerCardView*)c didSelectPictures:(NSArray*)items index:(NSUInteger)index{(void)c;[[self pictureActions]openPictures:items index:index];}
- (void)answerCard:(CGXAnswerCardView*)c didLongPressPicture:(NSDictionary*)picture{(void)c;[[self pictureActions]showActionsForPicture:picture];}
- (void)answerCardDidChangeHeight:(CGXAnswerCardView*)card{NSDictionary*r=[self rowForView:card];if(!r[@"id"])return;_visualRevisions[r[@"id"]]=@([_visualRevisions[r[@"id"]]integerValue]+1);
 // The row's data is unchanged, so render: would keep its carried-over height: forget it and re-measure.
 NSUInteger i=(NSUInteger)card.tag;if(i<_rowHeights.count)_rowHeights[i]=NSNull.null;[self render:NO];
 if(self.isViewLoaded&&_table.window){[UIView setAnimationsEnabled:NO];[_table beginUpdates];[_table endUpdates];[UIView setAnimationsEnabled:YES];}} // a checkbox or button in a visual answer, an SVG switched to its source
- (void)answerCard:(CGXAnswerCardView*)c didSelectAction:(CGXAnswerAction)action{
 NSDictionary*r=[self rowForView:c];
 if(action==CGXAnswerActionCopy)[_extensionActions copyMarkdownRow:r];
 else if(action==CGXAnswerActionMemory)[_accountFeatureActions performMore:CGXL(@"Memory used")row:r];
 else if(action==CGXAnswerActionSpeak){[_conversationInteractions stopPlayback];[_extensionActions performMore:CGXL(@"Read aloud") row:r];}
 else if(action==CGXAnswerActionShare){
  if(![_conversationInteractions canExportImagesForRow:r])[self shareText:[c readableText]fromView:c.actionBar];
  else if(![[r[@"text"]stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]length])[_conversationInteractions exportImagesForRow:r destination:@"share"];
  else {NSDictionary*row=[[r copy]autorelease];NSString*text=[[c readableText]copy];NSUInteger epoch=_epoch;
   if(CGXIsPad()&&c.actionBar.window)CGXShowActionSheetFromRect(c.actionBar.bounds,c.actionBar,CGXL(@"Share"),@[CGXL(@"Share image"),CGXL(@"Share text")],nil,^(NSInteger index,NSString*title){(void)title;if(_disposed||epoch!=_epoch)return;if(index==0)[_conversationInteractions exportImagesForRow:row destination:@"share"];else if(index==1)[self shareText:text fromView:c.actionBar];});
   else CGXShowActionSheet(self.view.window?:self.view,CGXL(@"Share"),@[CGXL(@"Share image"),CGXL(@"Share text")],nil,^(NSInteger index,NSString*title){(void)title;if(_disposed||epoch!=_epoch)return;if(index==0)[_conversationInteractions exportImagesForRow:row destination:@"share"];else if(index==1)[self shareText:text];});[text release];}
 }
 else if(action==CGXAnswerActionPager)[self showVariantOfRow:r];
 else if(action==CGXAnswerActionSources){NSArray*sources=r[@"sources"];if(sources.count){[_sourcesFocus release];_sourcesFocus=[c.actionBar retain];[self showSources:sources messageId:r[@"id"]];}}
 else if(action==CGXAnswerActionMore){[_sheetRow release];_sheetRow=[r retain];UIActionSheet*s=[[[UIActionSheet alloc]initWithTitle:nil delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil]autorelease];if([[r[@"text"]stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]length]&&[self translateAvailable])[s addButtonWithTitle:CGXL(@"Translate")];if([self shareAvailable]&&!(c.actionBar.actions&CGXAnswerActionShare))[s addButtonWithTitle:CGXL(@"Share")];BOOL last=[r[@"index"]isKindOfClass:NSNumber.class]&&[r[@"index"]unsignedIntegerValue]+1==_state.messages.count;for(NSString*t in [_conversationInteractions moreTitlesForRow:r isLast:last])[s addButtonWithTitle:t];for(NSString*t in [_accountFeatureActions moreTitlesForRow:r isLast:last]){NSInteger button=[s addButtonWithTitle:t];if([t isEqual:CGXL(@"Report…")])s.destructiveButtonIndex=button;}if(!CGXIsPad())s.cancelButtonIndex=[s addButtonWithTitle:CGXL(@"Cancel")];s.tag=CGXSheetMore;[self trackSheet:s];if(CGXIsPad()&&c.actionBar.window)[s showFromRect:c.actionBar.bounds inView:c.actionBar animated:YES];else[s showInView:self.view.window?:self.view];}
}
- (NSString*)readableTextForRow:(NSDictionary*)r{return[CGXMarkdownView readableTextFromMarkdown:[self resolvedAnswerForRow:r][@"text"]];}
- (void)selectRow:(NSDictionary*)r{
 NSUInteger i=[r[@"index"]unsignedIntegerValue];NSArray*messages=_state.messages;if(!r||i>=messages.count)return;[_composer resignFirstResponder];
 UIViewController*select=CGXChatCreateSelectController(_core,messages[i],[self readableTextForRow:r]);if(select)[self.navigationController pushViewController:select animated:YES];
}
- (CGXTaskPartView*)runCard:(NSDictionary*)run number:(NSUInteger)n of:(NSUInteger)count live:(BOOL)live{
 BOOL failed=[run[@"status"]isEqual:@"error"],running=[run[@"status"]isEqual:@"running"];
 CGXTaskPartView*t=[[[CGXTaskPartView alloc]initWithGlyph:@"terminal" tile:(failed?CGXTileRed:CGXTileGreen)]autorelease];t.progress=-1;
 t.title=count>1?[NSString stringWithFormat:CGXL(@"Code run %lu"),(unsigned long)n]:CGXL(@"Code run");
 NSString*state=failed?CGXL(@"Ended with an error"):running?CGXL(@"The code is running"):CGXL(@"Done");
 NSString*first=nil;for(NSString*line in [run[@"code"]componentsSeparatedByString:@"\n"]){NSString*l=[line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];if(l.length&&![l hasPrefix:@"#"]){first=l;break;}}
 t.subtitle=first.length?[NSString stringWithFormat:@"%@ · %@",state,first.length>60?[[first substringToIndex:60]stringByAppendingString:@"…"]:first]:state;
 // The last lines it printed (an error first), as short rows; the page has the rest.
 NSMutableArray*lines=[NSMutableArray array];NSDictionary*shown=nil;for(NSDictionary*o in run[@"output"])if([o[@"kind"]isEqual:@"error"])shown=o;if(!shown)shown=[run[@"output"]lastObject];
 if(shown){NSArray*all=[[shown[@"text"]stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]componentsSeparatedByString:@"\n"];NSUInteger from=all.count>3?all.count-3:0;
  for(NSUInteger k=from;k<all.count;k++){NSString*l=all[k];if(l.length>90)l=[[l substringToIndex:90]stringByAppendingString:@"…"];[lines addObject:[CGXTaskRow stepWithText:l lamp:CGXLampOff]];}}
 NSUInteger charts=MAX([run[@"visualizations"]count],[run[@"pictures"]unsignedIntegerValue]); // a chart is described and drawn: one picture
 if(charts>[run[@"images"]count])[lines addObject:[CGXTaskRow stepWithText:[NSString stringWithFormat:CGXL(@"Pictures made: %lu"),(unsigned long)charts] lamp:CGXLampOff]];
 t.rows=lines;
 CGXButton*open=[CGXButton buttonWithStyle:CGXButtonStylePill title:CGXL(@"Code and output")];
 if(live){objc_setAssociatedObject(open,@selector(runTapped:),run,OBJC_ASSOCIATION_RETAIN_NONATOMIC);[open addTarget:self action:@selector(runTapped:)forControlEvents:UIControlEventTouchUpInside];open.accessibilityIdentifier=@"chat.run.open";}
 t.footerButtons=@[open];t.tag=CGXChatRunCardTag;objc_setAssociatedObject(t,@selector(runCard:number:of:live:),run,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
 return t;
}
- (void)runTapped:(UIButton*)b{
 NSDictionary*run=objc_getAssociatedObject(b,@selector(runTapped:));if(!run)return;
 [_conversationInteractions showAnalysis:@{@"observed":@YES,@"state":run[@"status"]?:@"completed",@"executions":@[run]}];
}
- (void)pendingTapped:(UIView*)b{
 UIView*v=b;while(v&&![v isKindOfClass:CGXAnswerCardView.class])v=v.superview;
 NSDictionary*r=v?[self rowForView:(CGXAnswerCardView*)v]:nil;if(!r)return;
 // Only questions: they open in the answer itself. An action to approve keeps its page.
 if([r[@"pendingQuestions"]isEqual:@YES]&&![r[@"pendingAction"]isEqual:@YES])[_conversationInteractions openPendingInline:r];else[_conversationInteractions performMore:CGXL(@"Questions and actions")row:r];
}
- (void)showSources:(NSArray*)sources{
 [_sheetSources release];_sheetSources=[sources copy];
 UIView*focus=[[_sourcesFocus retain]autorelease];[_sourcesFocus release];_sourcesFocus=nil;
 CGXChatPresentSourcesReturning(self,sources,focus,^(NSDictionary*source){[self openLink:[NSURL URLWithString:source[@"url"]]title:source[@"title"]];});
}
// content.sources validates the Source DTOs (safe URLs) before the sheet shows them.
- (void)showSources:(NSArray*)sources messageId:(NSString*)identifier{
 if(![self supportsFeature:CGXChatFeatureSources]||!identifier.length||identifier.length>128){[self showSources:sources];return;}
 [_core perform:@"content.sources"parameters:@{@"messageId":identifier,@"sources":CGXConversationSourceDTOs(sources)}event:nil completion:^(NSDictionary*r,NSError*e){
  NSArray*rows=e?nil:CGXConversationSourceRows(r[@"sources"]);
  // The answer's own rows keep the publisher, excerpt and date; the checked list does not carry them.
  NSMutableArray*rich=[NSMutableArray array];for(NSDictionary*row in rows){NSMutableDictionary*m=[[row mutableCopy]autorelease];for(NSDictionary*o in sources)if([o isKindOfClass:NSDictionary.class]&&[o[@"url"]isEqual:row[@"url"]]){for(NSString*k in @[@"site",@"snippet",@"published"])if(o[k])m[k]=o[k];break;}[rich addObject:m];}
  rows=rich;if(rows.count&&self.view.window)[self showSources:rows];
  else if(e)[CGXHUD showText:CGXChatErrorText(e)kind:CGXHUDTextOnly inView:self.view.window seconds:1.6];}];
}
- (void)openTranslation:(NSString*)text{
 if(![self translateAvailable])return;[_composer resignFirstResponder];
 CGXTranslateController*t=[[[CGXTranslateController alloc]initWithCore:_core text:text]autorelease];[self.navigationController pushViewController:t animated:YES];
}
- (void)shareText:(NSString*)text{[self shareText:text fromView:nil];}
- (void)shareText:(NSString*)text fromView:(UIView*)anchor{
 if(!text.length)return;
 UIActivityViewController*a=[[[UIActivityViewController alloc]initWithActivityItems:@[text]applicationActivities:nil]autorelease];
 if(CGXIsPad()){
  [self dismissActivePopover];
  _popover=[[UIPopoverController alloc]initWithContentViewController:a];
  _popover.delegate=self;
  if(anchor&&anchor.window)[_popover presentPopoverFromRect:anchor.bounds inView:anchor permittedArrowDirections:UIPopoverArrowDirectionAny animated:YES];
  else if(_actionsBarItem)[_popover presentPopoverFromBarButtonItem:_actionsBarItem permittedArrowDirections:UIPopoverArrowDirectionAny animated:YES];
  else[_popover presentPopoverFromRect:CGRectMake(floor(self.view.bounds.size.width/2),floor(self.view.bounds.size.height/2),1,1)inView:self.view permittedArrowDirections:UIPopoverArrowDirectionAny animated:YES];
  return;
 }
 [self presentViewController:a animated:YES completion:nil];
}
// A sheet outlives its presenter on the window; keep it so dealloc can detach the delegate.
- (void)trackSheet:(UIActionSheet*)s{if(s==_openSheet)return;_openSheet.delegate=nil;[_openSheet release];_openSheet=[s retain];}
- (void)actionSheet:(UIActionSheet*)s clickedButtonAtIndex:(NSInteger)i{
 if(i==s.cancelButtonIndex||i<0)return;
 if((s.tag==CGXSheetRetry||s.tag==CGXSheetCheck)&&i!=s.firstOtherButtonIndex){
  if(_sendReport&&[[s buttonTitleAtIndex:i]isEqual:CGXL(@"Send error report…")])
   [NSNotificationCenter.defaultCenter postNotificationName:@"CGXOfferIncident" object:_sendReport];
  return;
 }
 switch(s.tag){
  case CGXSheetRetry:[self retryMessage];break;
  case CGXSheetCheck:[self reconcile];break;
  case CGXSheetLink:if(i==s.firstOtherButtonIndex)[UIApplication.sharedApplication openURL:_sheetURL];else[self copyText:_sheetURL.absoluteString messageId:@"link" announce:CGXL(@"Link copied")];break;
  case CGXSheetMore:{NSDictionary*r=[[_sheetRow retain]autorelease];NSString*title=[s buttonTitleAtIndex:i];if(!r)break;if([title isEqual:CGXL(@"Share")])[self shareText:[self readableTextForRow:r]];else if([title isEqual:CGXL(@"Translate")])[self openTranslation:[self readableTextForRow:r]];else {if([title isEqual:CGXL(@"Read aloud")])[_conversationInteractions stopPlayback];if(![_extensionActions performMore:title row:r]&&![_accountFeatureActions performMore:title row:r])[_conversationInteractions performMore:title row:r];}break;}
 }
}

#pragma mark Conversation host (CGXConversationInteractionHost) and chat actions

- (NSString*)interactionConversationId{return _state.conversationId;}
- (NSDictionary*)interactionDraftRequest{return[_state draftRequest];}
- (NSString*)interactionDraftId{return _draftPrepared?_state.draftId:nil;}
- (NSString*)interactionModelId{[self syncModelChoice];return _state.modelId;}
- (NSString*)interactionLastMessageId{return[_state draftRequest][@"parentMessageId"];} // the parent the next turn would use
- (CGXComposerView*)interactionComposer{return _composer;}
- (BOOL)interactionIdle{return _sessionReady&&_state.loaded&&!_busy&&!_state.sending&&!_state.uncertain&&!_composer.dictating&&!_disposed;}
- (void)interactionSetDraftText:(NSString*)text{_state.text=text?:@"";_composer.text=_state.text;[self renderComposer];[self layout];}
- (void)interactionReload{if(_state.conversationId&&!_state.temporary)[self loadConversation];}
- (void)interactionRender{[self render:NO];}
- (void)chatOpenConversation:(NSString*)identifier{[[self interactionNavigator]chatOpenConversation:identifier title:nil];}
- (void)interactionNewChat{[self newChat];}
- (UIViewController*)interactionPresenter{return self;}
- (id<CGXChatNavigator>)interactionNavigator{return[(id)_host respondsToSelector:@selector(conversationNavigator)]?[(id)_host conversationNavigator]:nil;}
- (void)reconcileConversationInteraction{[_conversationInteractions reconcileRun];}
- (void)invalidateConversationInteractions{_editorEpoch++;[_conversationInteractions prepareForBackground];[_accountFeatureActions prepareForBackground];[_extensionActions prepareForBackground];[self render:NO];} // owner/credential context changed: discard callbacks from the old context
// A new chat inside a project: Send goes through projects.newDraft / projects.send.
- (void)setGPT:(NSDictionary*)gpt{[_accountFeatureActions setGPT:gpt];if(_accountFeatureActions.gpt)self.conversationTitle=_accountFeatureActions.gpt[@"name"];}
- (void)setProject:(NSDictionary*)project{_conversationInteractions.projectId=project[@"projectId"];_conversationInteractions.project=project;if([project[@"name"]isKindOfClass:NSString.class])self.conversationTitle=project[@"name"];}
- (BOOL)attachLibraryDraft:(NSDictionary*)draft item:(NSDictionary*)item{
 if(!_draftPrepared||_state.sending||_state.uncertain||![draft[@"draftId"]isEqual:_state.draftId]||![_files.draftId isEqual:_state.draftId])return NO;
 if(![_files adoptLibraryDraft:draft item:item])return NO;[self renderComposer];[self layout];return YES;
}
// Route compose?text=…: into an empty field; an existing draft is kept and the text is offered to add at its end. Never sent.
- (void)composeRouteText:(NSString*)text{
 if(!text.length)return;if(!_state.text.length){[self interactionSetDraftText:text];return;}
 NSString*draft=[[_state.text copy]autorelease];
 CGXShowActionSheet(self.view.window?:self.view,CGXL(@"The message field already has a draft. Add the link's text at its end?"),@[CGXL(@"Add to the draft")],nil,^(NSInteger n,NSString*t){(void)t;if(n==0&&[_state.text isEqual:draft])[self interactionSetDraftText:[draft stringByAppendingFormat:@"\n%@",text]];});
}
- (NSDictionary*)conversationInfo{
 NSMutableDictionary*d=[NSMutableDictionary dictionaryWithDictionary:([(id)_host respondsToSelector:@selector(conversationInfo:)]?[(id)_host conversationInfo:_state.conversationId]:nil)?:@{}];
 if(_state.conversationId)d[@"id"]=_state.conversationId;d[@"title"]=_conversationTitle?:@"";return d;
}
- (void)renderActionsButton{
 if(!self.isViewLoaded)return;
 BOOL more=_sendReport||(_state.conversationId&&!_state.temporary&&(CGXConversationActions(_core,[self conversationInfo]).count>0||CGXAccountFeatureConversationActions(_core,[self conversationInfo]).count>0));
 if(CGXIsPad()){
  BOOL pinned=self.rc_revealController.masterPinned;
  NSMutableArray*left=[NSMutableArray array];
  if(!pinned)[left addObject:[self barGlyph:@"menu" action:@selector(toggleDrawer)label:CGXL(@"Chats")identifier:@"chat.drawer"]];
  [_modelBarItem release];_modelBarItem=nil;
  if(_padModelTitle.length){
   _modelBarItem=[[UIBarButtonItem alloc]initWithTitle:[_padModelTitle stringByAppendingString:@" ▾"]style:UIBarButtonItemStyleBordered target:self action:@selector(titleTapped)];
   _modelBarItem.accessibilityLabel=_padModelTitle;
   _modelBarItem.accessibilityHint=CGXL(@"Chooses the model for the next messages");
   [left addObject:_modelBarItem];
  }
  self.navigationItem.leftBarButtonItems=left;
  NSMutableArray*right=[NSMutableArray array];
  if(!pinned)[right addObject:[self barGlyph:@"compose" action:@selector(newChat)label:CGXL(@"New chat")identifier:@"chat.new"]];
  [_actionsBarItem release];_actionsBarItem=nil;
  if(more){
   _actionsBarItem=[[self barGlyph:@"more" action:@selector(chatActions)label:CGXL(@"Chat actions")identifier:@"chat.actions"]retain];
   [right addObject:_actionsBarItem];
  }
  self.navigationItem.rightBarButtonItems=right;
  return;
 }
 UIBarButtonItem*compose=[self barGlyph:@"compose" action:@selector(newChat)label:CGXL(@"New chat")identifier:@"chat.new"];
 if(more==(self.navigationItem.rightBarButtonItems.count==2))return;
 self.navigationItem.rightBarButtonItems=more?@[compose,[self barGlyph:@"more" action:@selector(chatActions)label:CGXL(@"Chat actions")identifier:@"chat.actions"]]:@[compose];
}
- (void)chatActions{
 NSDictionary *info=_state.conversationId&&!_state.temporary?[self conversationInfo]:nil;
 NSArray *actions=info?CGXConversationActions(_core,info):nil;
 NSArray *accountActions=info?CGXAccountFeatureConversationActions(_core,info):nil;
 NSDictionary *report=_sendReport;
 if(!report&&!actions.count&&!accountActions.count)return;
 [_composer resignFirstResponder];
 NSDictionary*titles=@{@"rename":CGXL(@"Rename"),@"pin":CGXL(@"Pin"),@"unpin":CGXL(@"Unpin"),@"share":CGXL(@"Share link…"),@"move":CGXL(@"Move to project…"),@"files":CGXL(@"Files in this chat"),@"archive":CGXL(@"Archive (action)"),@"unarchive":CGXL(@"Return from archive")};
 NSMutableArray*buttons=[NSMutableArray array],*keys=[NSMutableArray array];for(NSString*a in actions)if(titles[a]){[buttons addObject:titles[a]];[keys addObject:a];}
 for(NSDictionary*x in accountActions){[buttons addObject:x[@"title"]];[keys addObject:[@"account-feature:"stringByAppendingString:x[@"key"]]];}
 if(report){[buttons addObject:CGXL(@"Send error report…")];[keys addObject:@"report"];}
 BOOL del=[actions containsObject:@"delete"];
 void(^handler)(NSInteger,NSString*)=^(NSInteger n,NSString*t){(void)t;NSString*a=n==-2?@"delete":(n>=0&&(NSUInteger)n<keys.count)?keys[(NSUInteger)n]:nil;if(!a)return;
  if([a isEqual:@"report"]){[NSNotificationCenter.defaultCenter postNotificationName:@"CGXOfferIncident" object:report];return;}
  if([a hasPrefix:@"account-feature:"]){CGXRunAccountFeatureConversationAction(self,_core,[a substringFromIndex:[@"account-feature:" length]],info,[self interactionNavigator]);return;}
  CGXRunConversationAction(self,_core,a,info,[self interactionNavigator]);};
 if(CGXIsPad()&&_actionsBarItem)CGXShowActionSheetFromBarButtonItem(_actionsBarItem,self.view.window?:self.view,_conversationTitle,buttons,del?CGXL(@"Delete chat"):nil,handler);
 else CGXShowActionSheet(self.view.window?:self.view,_conversationTitle,buttons,del?CGXL(@"Delete chat"):nil,handler);
}

#pragma mark Navigation and session

- (void)toggleDrawer{[_composer resignFirstResponder];CGXChatToggleDrawer(self);}
- (void)newChat{[_composer resignFirstResponder];if([_accountFeatureActions confirmLeaving:^{[_host conversationRequestsNewChat:self];}])return;[_host conversationRequestsNewChat:self];} // staged scan pages: Keep / Discard first
- (void)signIn{[_host conversationRequestsSignIn:self];}
- (void)applySessionReady:(BOOL)ready{_sessionReady=ready;[self render:NO];if(!ready)return;if(_pendingRecovery)[self resumeRecoverySnapshot:[[_pendingRecovery retain]autorelease]];else[self hydrateRecoveredHistory];}
- (void)applySessionSummary:(NSDictionary*)summary{
 [_summary release];_summary=[summary copy];
 if(summary&&![summary[@"authenticated"]boolValue]){[_pendingRecovery release];_pendingRecovery=nil;if([summary[@"state"]isEqual:@"signed_out"])_recoveryOff=YES;} // logout ends automatic recovery
 [self render:NO];
}
- (void)discardIncidentOperation {
 CGXIncidentEndSend(_incidentOperation,nil,NO);
 [_incidentOperation release];_incidentOperation=nil;
}
- (void)prepareForBackground{
 [self discardIncidentOperation];
 if(_disposed)return;[self dismissActivePopover];[_refresh endRefreshing];[_bottomRefresh endRefreshing];[_historyPoll invalidate];_historyPoll=nil;_editorEpoch++;[_conversationInteractions prepareForBackground];[_accountFeatureActions prepareForBackground];[_extensionActions prepareForBackground];[_dictation prepareForBackground];[_files prepareForBackground];[_downloads cancelAll];[self stopStatusPoll];_wantsPicker=NO;
 if(_state.sending&&[_state.kind isEqual:@"search"]){[_state finishWebSearch:nil error:CGXAPIError(@"cancelled",@"possible")];[self setNotice:CGXL(@"The web search may still have run. It was not repeated; check your chats before searching again.")];}_stopEpoch++;[_stopRequest cancel];[_stopRequest release];_stopRequest=nil;[_composer resignFirstResponder];_sendRequested=NO;[_streamTimer invalidate];_streamTimer=nil;
 if(_state.sending){[_state finishReceipt:nil error:[NSError errorWithDomain:@"CGXAPI"code:1 userInfo:@{@"code":@"cancelled",@"dispatch":@"possible"}]];[self setNotice:CGXL(@"Updates were interrupted. Check the send result before continuing.")];}
 if(_hydrating){_hydrating=NO;_recoveryHydrate=YES;} // interrupted history read: again on the next activation
 _recoveryLatched=NO;_hydrateLatched=NO;[_pendingRecovery release];_pendingRecovery=nil; // next activation may check once more
 _epoch++;[_request cancel];[_request release];_request=nil;_busy=NO;[self render:NO];
}
- (NSDictionary*)diagnostics{NSMutableDictionary*d=[[[_state diagnostics]mutableCopy]autorelease];d[@"followUpShelf"]=_shelf.diagnostics?:@{};d[@"voiceConversation"]=_voiceConversation.diagnostics?:@{};d[@"generationActions"]=_actions.diagnostics;d[@"stopIssue"]=_stopIssue?:@"";d[@"wireFailureLine"]=@(CGXAPIWireLastFailureLine());d[@"visualsDropped"]=@(CGXAPIWireVisualsDropped());d[@"remoteImages"]=CGXChatRemoteImagesDiagnostics();d[@"visualImages"]=[CGXVisualAnswerView imageDiagnostics];NSUInteger visualRows=0;for(NSDictionary*row in _rows)if(row[@"visual"])visualRows++;d[@"visualRows"]=@(visualRows);d[@"schemaFailure"]=CGXAPISchemaLastFailure()?:@"";d[@"dictation"]=_dictation.diagnostics;d[@"draftAttachments"]=_files.diagnostics;d[@"webSearchMode"]=@(_webSearch);d[@"selectedModel"]=_catalog.chosenModelId?:@"web-current";d[@"selectedThinkingEffort"]=_catalog.sendThinkingEffort?:@"";d[@"historyReads"]=@(_historyReads);d[@"manualRefreshes"]=@(_historyRefreshes);d[@"historyReadSuccesses"]=@(_historyReadSuccesses);d[@"refreshing"]=@(_refresh.refreshing);d[@"rows"]=@(_rows.count);d[@"cachedHeights"]=@(_heights.count);d[@"conversationInteractions"]=_conversationInteractions.diagnostics?:@{};d[@"accountFeatureActions"]=_accountFeatureActions.diagnostics?:@{};d[@"conversationId"]=_state.conversationId?:@"";return d;} // the open chat's ID (private receipt) for exact restore by a direct install; never the draft text
#ifdef CGX_PERF_PROBE
// Performance probe hooks (CGXChatPerfProbe.h), only in CGX_PERF_PROBE builds.
- (UIScrollView*)perfTable{return _table;}
- (BOOL)perfInject:(NSDictionary*)conversation{return[_state acceptConversation:conversation];}
- (void)perfShowAllEarlier{while(_windowStart)[self showEarlier];}
// A local answer that grows the way a stream does (the same coalesced render); nothing is sent or saved.
- (void)perfStreamText:(NSString*)text phase:(int)phase{
 NSDictionary*m=@{@"id":@"perf-stream-answer",@"role":@"assistant",@"text":text?:@"",@"pending":@(phase!=2)};
 if(phase==0||phase==4){[_state perfSetLastMessage:@{@"id":@"perf-stream-question",@"role":@"user",@"text":@"Stream a long answer, please."}append:YES];[_state perfSetLastMessage:m append:YES];_stickToBottom=YES;[self render:YES];_stickToBottom=phase==0;return;} // 4: the reader has scrolled away
 [_state perfSetLastMessage:m append:NO];if(phase==2){[_streamTimer invalidate];_streamTimer=nil;[self render:NO];return;}[self scheduleStreamRender];
}
- (NSDictionary*)perfInfo{return @{@"rows":@(_rows.count),@"messages":@(_state.messages.count),@"windowStart":@(_windowStart),@"cachedCards":@(_cards.count),@"cachedHeights":@(_heights.count),@"visibleCells":@(_table.visibleCells.count),@"contentHeight":@((int)_table.contentSize.height),@"synthetic":@([_state.conversationId isEqual:@"00000000-0000-4000-8000-00000000c0de"])};}
#endif
#ifdef CGX_CHAT_ACCEPTANCE
#import <CommonCrypto/CommonDigest.h>
#include <mach/mach.h>
static double CGXNow(void){return CFAbsoluteTimeGetCurrent();}
static NSUInteger CGXResident(void){struct task_basic_info info;mach_msg_type_number_t n=TASK_BASIC_INFO_COUNT;return task_info(mach_task_self(),TASK_BASIC_INFO,(task_info_t)&info,&n)==KERN_SUCCESS?(NSUInteger)info.resident_size:0;}
// Opens the same screens as the long-press menu, the action bar and the badges,
// without synthesising touches (no private event API): navigation for screenshots.
- (BOOL)acceptanceInject:(NSDictionary*)conversation{return[_state acceptConversation:conversation];}
- (CGXConversationInteractions *)conversationInteractionsForFixture { return _conversationInteractions; }
- (UIView *)messageMeasurementCardForFixture { return _measureCard; }
- (NSDictionary*)acceptanceAction:(NSDictionary*)a{
 NSString*kind=a[@"kind"];NSInteger index=-1;for(NSInteger i=(NSInteger)_rows.count-1;i>=0;i--)if([_rows[(NSUInteger)i][@"kind"]isEqual:@"answer"]){index=i;break;}
 NSDictionary*r=index>=0?_rows[(NSUInteger)index]:nil;
 if([kind isEqual:@"scroll"]){if([a[@"top"]boolValue])[_table setContentOffset:CGPointMake(0,-_table.contentInset.top)animated:NO];else[self scrollToBottom:NO];if(a[@"y"])[_table setContentOffset:CGPointMake(0,[a[@"y"]floatValue])animated:NO];return @{@"ok":@YES};}
 if([kind isEqual:@"compose"]&&[a[@"text"]isKindOfClass:NSString.class]){_state.text=a[@"text"];_composer.text=a[@"text"];[self renderComposer];[self layout];return @{@"ok":@YES,@"height":@(_composer.bounds.size.height)};}
 if([kind isEqual:@"perf"]){
  // Long synthetic conversation (no account): first render, full scroll, memory.
  if(!self.isViewLoaded||!_rows.count)return @{@"ok":@NO,@"error":@"inject_first"};
  NSUInteger before=CGXResident();double t0=CGXNow();[_heights removeAllObjects];[_rows release];_rows=nil;[self render:YES];[_table layoutIfNeeded];double first=CGXNow()-t0;
  NSMutableArray*steps=[NSMutableArray array];CGFloat y=_table.contentOffset.y;double worst=0,total=0;NSUInteger n=0;
  while(y>0){y=MAX(0,y-360);double s0=CGXNow();[_table setContentOffset:CGPointMake(0,y)animated:NO];[_table layoutIfNeeded];double dt=CGXNow()-s0;worst=MAX(worst,dt);total+=dt;n++;if(steps.count<12&&dt>.05)[steps addObject:@((int)(dt*1000))];}
  double s1=CGXNow();[self scrollToBottom:NO];[_table layoutIfNeeded];double jump=CGXNow()-s1;
  return @{@"ok":@YES,@"rows":@(_rows.count),@"firstRenderMs":@((int)(first*1000)),@"scrollSteps":@(n),@"scrollMeanMs":@(n?(int)(total/n*1000):0),@"scrollWorstMs":@((int)(worst*1000)),@"slowSteps":steps,@"jumpToBottomMs":@((int)(jump*1000)),@"cachedHeights":@(_heights.count),@"residentBeforeMB":@(before/1048576),@"residentAfterMB":@(CGXResident()/1048576),@"contentHeight":@((int)_table.contentSize.height)};
 }
 if(!r)return @{@"ok":@NO,@"error":@"no_answer"};
 if([kind isEqual:@"select"]){[self selectRow:r];return @{@"ok":@YES};}
 if([kind isEqual:@"sources"]){NSArray*s=r[@"sources"];if(!s.count)return @{@"ok":@NO,@"error":@"no_sources"};[self showSources:s];return @{@"ok":@YES};}
 if([kind isEqual:@"copy"]){
  // Same path as long-press Copy. Reports only lengths, marker flags and a hash, never the text.
  NSString*t=[self readableTextForRow:r],*raw=r[@"text"]?:@"";[self copyText:t html:[self richText]?[CGXMarkdownView tableHTMLFromMarkdown:[self resolvedAnswerForRow:r][@"text"]]:nil messageId:r[@"id"]announce:CGXL(@"Copied")];
  NSData*d=[t dataUsingEncoding:NSUTF8StringEncoding];unsigned char h[CC_SHA256_DIGEST_LENGTH];CC_SHA256(d.bytes,(CC_LONG)d.length,h);NSMutableString*hex=[NSMutableString string];for(int i=0;i<CC_SHA256_DIGEST_LENGTH;i++)[hex appendFormat:@"%02x",h[i]];
  BOOL(^markers)(NSString*)=^BOOL(NSString*x){for(NSString*m in @[@"**",@"## ",@"```",@"]("])if([x rangeOfString:m].location!=NSNotFound)return YES;return NO;};
  return @{@"ok":@YES,@"characters":@(t.length),@"rawCharacters":@(raw.length),@"rawHasMarkdown":@(markers(raw)),@"copiedHasMarkdown":@(markers(t)),@"copiedSHA256":hex};}
 if([kind isEqual:@"link"]){CGXMarkdownView*m=[[[CGXMarkdownView alloc]initWithFrame:CGRectZero]autorelease];m.markdown=r[@"text"];NSArray*links=m.links;if(!links.count)return @{@"ok":@NO,@"error":@"no_links"};[self openLink:links[0][@"url"]title:links[0][@"title"]];return @{@"ok":@YES,@"links":@(links.count)};}
 return @{@"ok":@NO,@"error":@"unknown"};
}
#endif
- (void)dealloc{
 [self discardIncidentOperation];[_sendReport release];_sendReport=nil;
 [NSNotificationCenter.defaultCenter removeObserver:self];[self prepareForBackground];_voiceConversation.host=nil;[_voiceConversation invalidate];[_voiceConversation release];_voiceConversation=nil;_disposed=YES;[_extensionActions detach];[_extensionActions release];_extensionActions=nil;[_shelf detach];[_shelf release];_shelf=nil;[_shelfArmed release];_shelfArmed=nil;[_accountFeatureActions detach];[_accountFeatureActions release];_accountFeatureActions=nil;[_conversationInteractions detach];[_conversationInteractions release];_conversationInteractions=nil;[_pictureActions detach];[_pictureActions release];_pictureActions=nil; // detached first: its pending blocks never reach this controller
[NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(closeFileOpenUnlessSending)object:nil];[self closeFileOpen];_openSheet.delegate=nil;[_openSheet dismissWithClickedButtonIndex:_openSheet.cancelButtonIndex animated:NO];[_openSheet release];_openSheet=nil;_dictation.delegate=nil;[_historyPoll invalidate];[_clock invalidate];[_streamTimer invalidate];_files.delegate=nil;_downloads.delegate=nil;if(_catalog.delegate==(id)self)_catalog.delegate=nil;
 _table.delegate=nil;_table.dataSource=nil;_composer.delegate=nil;_measureCard.delegate=nil;_measureUser.delegate=nil; [_actions release];[_dictation release];[_core release];[_state release];[_rows release];[_table release];[_bottomRefresh release];[_toBottom release];[_lastRowSignature release];[_composer release];[_titleView release];[_banner release];[_empty release];[_historySpinner release];[_measureCard release];[_measureUser release];for(CGXAnswerCardView*c in _cards.allValues){c.delegate=nil;c.codeDelegate=nil;}[_heights release];[_reasoningOpen release];[_cards release];[_partCache release];[_imageMaking release];[_visualRevisions release];[_cardOrder release];[_rowHeights release];
 [self dismissActivePopover];[_modelBarItem release];[_actionsBarItem release];[_padModelTitle release];[_notice release];[_branchNode release];[_sourcesFocus release];[_stopIssue release];[_sendStarted release];[_dictationStarted release];[_sheetRow release];[_sheetURL release];[_sheetSources release];[_conversationTitle release];[_summary release];[_pendingRecovery release];[_recoveryOperation release];[_files release];[_downloads release];[_catalog release];[_plusActions release];[_traySignature release];[super dealloc];
}
@end
