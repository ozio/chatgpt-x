#import "../screens/conversation-catalog/CGXConversationActions.h"
#import "../screens/conversation-catalog/CGXConversationArchive.h"
#import "../screens/conversation-sharing/CGXSharedConversation.h"
#import "../screens/library/CGXRemoteLibrary.h"
#import "../screens/projects/CGXConversationProjects.h"
#import "../screens/common/CGXOperationAccess.h"
#import "../screens/common/CGXScopedOperation.h"
#import "../screens/account/CGXSignInNotice.h"
#import "../screens/common/CGXActionSheet.h"
#import "../screens/common/CGXChatCapabilities.h"
#import "../screens/common/CGXChatModelDelegate.h"
#import "../screens/common/CGXRequestOutcome.h"
#import "../screens/conversation-catalog/CGXConversationSearch.h"
#import "../screens/models/CGXModelCatalog.h"
#import "../screens/common/CGXChatDrawerExtensions.h"
#import "../localization/CGXLocalization.h"
#import "CGXChatRootController.h"
#ifdef CGX_PERF_PROBE
#import "CGXChatPerfProbe.h"
#endif
#import "CGXChatConversationController.h"
#import "CGXChatSessionController.h"
#import "CGXAppUpdates.h"
#import "CGXChatWelcomeController.h"
#import "CGXChatUIState.h"
#import "CGXChatScreens.h"
#import "../screens/messages/CGXMessageTextController.h"
#import "../screens/conversation-interactions/CGXConversationInteractions.h"
#import "../screens/account/CGXAccountFeatureNavigation.h"
#import "../screens/common/CGXAccountFeatureSupport.h"
#import "../screens/conversation-interactions/CGXConversationFeatureActions.h"
#import "../screens/library/CGXLibraryManagement.h"
#import "CGXHUD.h"
#import "CGXTheme.h"
#import "CGXActivitySheet.h"
#import "CGXGlyph.h"
#import "CGXRevealController.h"
#import "CGXDrawerController.h"
#import "CGXTransition.h"
#import "CGXLaunchView.h"
#import <QuartzCore/QuartzCore.h> // headers only (layer animation keys), no QuartzCore link

@interface CGXChatRootController()<CGXDrawerControllerDelegate,CGXChatConversationHost,CGXChatWelcomeDelegate,CGXChatModelDelegate,CGXChatNavigator,CGXAppUpdateHost>{
 CGXAppUpdates *_updates;
 CGXAPICore*_core;id<CGXChatUIHost> _host;CGXChatHistoryState*_history;NSDictionary*_summary,*_profile;
 CGXRevealController*_reveal;UINavigationController*_nav,*_masterNav;CGXDrawerController*_drawer;CGXChatConversationController*_conversation;
 UINavigationController*_welcomeNav;CGXChatWelcomeController*_welcome;CGXChatSessionController*_account;CGXLaunchView*_launch;
 id<CGXAPITask>_request;NSUInteger _epoch;BOOL _busy,_refreshing,_drawerAnimates,_everAuthenticated,_historyStale,_initialConversation,_flipToWelcome;NSString*_notice,*_search;NSDate*_historyLoaded;
 CGXModelCatalog*_catalog;CGXConversationSearch*_searcher;NSTimer*_searchTimer;NSString*_signInNotice;
 CGXOperationPager*_global;NSString*_globalQuery; // search.global, only on an explicit tap; opaque pages, partial sources
 CGXScopedOperation*_pins;BOOL _pinsWanted;NSURL*_pendingRoute; // Pinned chats (pins.list, once per drawer session), a route that waits for the session
 BOOL _drawerDirty,_drawerPending,_drawerAnnounces;NSUInteger _drawerWaits; // list changed while hidden; an animated update waits for the list to settle
 NSArray*_foldItems,*_foldTitles; // history rows and their titles folded for the local search
#ifdef CGX_PERF_PROBE
 NSArray*_perfHistory; // synthetic drawer rows (performance probe builds only)
#endif
}
@end

@implementation CGXChatRootController
- (id)initWithCore:(CGXAPICore*)core host:(id<CGXChatUIHost>)host{
 if((self=[super init])){_updates=[CGXAppUpdates new];_updates.host=self;_core=[core retain];_host=host;_history=[CGXChatHistoryState new];_catalog=[[CGXModelCatalog alloc]initWithCore:core];CGXSetChatCatalog(_catalog); /* Account Models uses the same catalog as Send. */
  _searcher=[[CGXConversationSearch alloc]initWithCore:core];_searcher.delegate=self;_global=[[CGXOperationPager alloc]initWithCore:core operation:@"search.global" parameters:@{} tokenKey:@"pageToken" nextKey:@"nextPageToken" idKey:@"id"];_global.maxPages=5;_global.delegate=self;_pins=[[CGXScopedOperation alloc]initWithCore:core];_pins.delegate=self;_pinsWanted=YES;
}
 return self;
}

// Every conversation screen shares the account's model catalog (models.list/select).
- (CGXChatConversationController*)makeConversation:(NSString*)identifier{CGXChatConversationController*c=[[[CGXChatConversationController alloc]initWithCore:_core conversationId:identifier]autorelease];c.catalog=_catalog;return c;}
- (BOOL)supportsFeature:(NSString*)feature{return CGXChatSupportsFeature(_core,feature);}
- (void)setAdmittedChatFeatures:(NSSet*)features{CGXSetAdmittedChatFeatures(features);[self renderDrawer];}

#pragma mark Containment

- (void)loadView{UIView*v=[[[UIView alloc]initWithFrame:UIScreen.mainScreen.applicationFrame]autorelease];v.backgroundColor=[CGXTheme drawerBackgroundColor];v.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;self.view=v;
 // Kit launch screen over the first frame (matches the bundled Default*.png) until the restored session says chat or welcome.
 _launch=[[CGXLaunchView alloc]initWithFrame:v.bounds];_launch.autoresizingMask=v.autoresizingMask;_launch.accessibilityIdentifier=@"chat.launch";_launch.statusText=CGXL(@"Restoring session…");[v addSubview:_launch];[_launch showStatusAfterDelay:1.5];
 [self performSelector:@selector(finishLaunch) withObject:nil afterDelay:8];[self updateChild];}
- (BOOL)shouldAutorotate{return YES;}
- (NSUInteger)supportedInterfaceOrientations{return CGXIsPad()?UIInterfaceOrientationMaskAll:UIInterfaceOrientationMaskPortrait;}
- (void)finishLaunchIfReady{if(_launch&&_summary&&([_summary[@"authenticated"]boolValue]||![_summary[@"state"]isEqual:@"validating"]))[self finishLaunch];}
- (void)finishLaunch{
 if(!_launch)return;
 [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(finishLaunch) object:nil];
 CGXLaunchView*l=_launch;_launch=nil;
 NSString *warning=self.startupWarning;
 self.startupWarning=nil;
 [l finish:[self wantsWelcome]?CGXLaunchFinishWelcome:CGXLaunchFinishContent completion:^{
  if(warning.length && self.view.window)
   [CGXHUD showText:warning kind:CGXHUDTextOnly inView:self.view.window seconds:5];
 }];
 [l release];
}
- (void)show:(UIViewController*)child{
 UIViewController*current=nil;for(UIViewController*c in self.childViewControllers)if(c!=child)current=c;
 if(child.parentViewController==self&&!current)return;
 // Logging out turns the chat over to the sign-in screen like a card (kit flip).
 if(_flipToWelcome&&current&&child==_welcomeNav&&child.parentViewController!=self&&self.view.window){
  _flipToWelcome=NO;CGXFlipChildViewControllers(self,current,child,CGXFlipFromLeft,nil);return;
 }
 _flipToWelcome=NO;
 for(UIViewController*c in [[self.childViewControllers copy]autorelease]){if(c==child)continue;[c willMoveToParentViewController:nil];[c.view removeFromSuperview];[c removeFromParentViewController];}
 if(child.parentViewController==self)return;[self addChildViewController:child];child.view.frame=self.view.bounds;child.view.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;if(_launch.superview==self.view)[self.view insertSubview:child.view belowSubview:_launch];else[self.view addSubview:child.view];[child didMoveToParentViewController:self];
}
- (BOOL)wantsWelcome{
 if(_everAuthenticated&&![_summary[@"state"]isEqual:@"signed_out"])return NO; // expired: banner in the chat keeps the draft
 return _summary&&![_summary[@"authenticated"]boolValue];
}
- (void)updateChild{
 if(!self.isViewLoaded)return;
 if([self wantsWelcome]){
  if(!_welcome){_welcome=[[CGXChatWelcomeController alloc]init];_welcome.chatDelegate=self;_welcomeNav=[[UINavigationController alloc]initWithRootViewController:_welcome];[CGXTheme styleNavigationBar:_welcomeNav.navigationBar variant:[CGXTheme defaultBarVariant]];_welcomeNav.navigationBarHidden=YES;}
  [_welcome applySessionSummary:_summary notice:_notice];[self show:_welcomeNav];[self finishLaunchIfReady];return;
 }
 if(!_reveal){
  _drawer=[[CGXDrawerController alloc]init];_drawer.delegate=self;_drawer.searchPlaceholder=CGXL(@"Search chats");
  if(!_conversation){_conversation=[[self makeConversation:nil]retain];_conversation.host=self;_initialConversation=YES;} // may already hold a restored send
  _nav=[[UINavigationController alloc]initWithRootViewController:_conversation];[CGXTheme styleNavigationBar:_nav.navigationBar variant:[CGXTheme defaultBarVariant]];
  UIViewController*drawerHost=_drawer;
  if(CGXIsPad()){
   _drawer.title=CGXL(@"Chats");
   UIBarButtonItem*compose=[[[UIBarButtonItem alloc]initWithImage:[CGXGlyph imageNamed:@"compose" size:20 color:UIColor.whiteColor]style:UIBarButtonItemStyleBordered target:self action:@selector(newConversation)]autorelease];
   compose.accessibilityLabel=CGXL(@"New chat");
   _drawer.navigationItem.rightBarButtonItem=compose;
   _masterNav=[[UINavigationController alloc]initWithRootViewController:_drawer];
   [CGXTheme styleNavigationBar:_masterNav.navigationBar variant:CGXBarVariantSide];
   drawerHost=_masterNav;
  }
  _reveal=[[CGXRevealController alloc]initWithFrontViewController:_nav drawerViewController:drawerHost];
  [_conversation applySessionSummary:_summary];
 }
 [self show:_reveal];[self renderDrawer];[self finishLaunchIfReady];
 if(_reveal.masterPinned)[self drawerWillOpen];
}
- (UINavigationController*)frontNavigationController{return[self wantsWelcome]?_welcomeNav:_nav;}
- (void)setFront:(CGXChatConversationController*)c{
 if(_conversation!=c){[CGXActivitySheet dismissPresentedSheet];[CGXTheme dismissActivityPopoverAnimated:NO]; // iPad popovers would outlive the conversation (their delegate)
 _initialConversation=NO;[_conversation prepareForBackground];_conversation.host=nil;[_conversation release];_conversation=[c retain];_conversation.host=self;}
 [_conversation applySessionSummary:_summary];[_conversation applySessionReady:[self sessionReady]];
 [_nav setViewControllers:@[_conversation]animated:NO];[_reveal setDrawerOpen:NO animated:YES];[self renderDrawer];
}
- (BOOL)sessionReady{return[_summary[@"authenticated"]boolValue]&&![_summary[@"state"]isEqual:@"validating"];}

#pragma mark Session

- (void)applyAccountProfile:(NSDictionary*)profile{if(profile==_profile||[profile isEqual:_profile])return;[_profile release];_profile=[profile copy];[_account applyAccountProfile:_profile];[self renderDrawer];}
- (void)applySessionSummary:(NSDictionary*)summary{
 BOOL wasAuth=[_summary[@"authenticated"]boolValue],auth=[summary[@"authenticated"]boolValue];[_summary release];_summary=[summary copy];[_notice release];_notice=nil;
 if(auth)_everAuthenticated=YES;
 if(wasAuth&&!auth){[self cancelRequest];[_history reset];[_historyLoaded release];_historyLoaded=nil;if([summary[@"state"]isEqual:@"signed_out"]){_flipToWelcome=YES;[_nav popToRootViewControllerAnimated:NO];[self setFront:[self makeConversation:nil]];_everAuthenticated=NO;}[_catalog reset];[_searcher reset];[_searchTimer invalidate];_searchTimer=nil;CGXResetUnresolvedRequests();[_pins reset];_pinsWanted=YES;[_pendingRoute release];_pendingRoute=nil;CGXResetCollectionSession();CGXForgetSession();[_global reset];[_globalQuery release];_globalQuery=nil;} // the owner changed: no catalog or search results of the old session
 for(UIViewController*c in _nav.viewControllers)if([c isKindOfClass:CGXChatConversationController.class]){[(id)c applySessionSummary:summary];[(id)c applySessionReady:[self sessionReady]];}
 [_account applySessionSummary:summary];[self updateChild];
 if(auth&&[self sessionReady]&&(_historyStale||!_history.loaded)&&(_reveal.drawerOpen||_reveal.masterPinned))[self loadFirst];
 if(auth&&[self sessionReady]&&_reveal.masterPinned)[self drawerWillOpen];
 if(_pendingRoute&&[self sessionReady]&&_nav){NSURL*u=[[_pendingRoute retain]autorelease];[_pendingRoute release];_pendingRoute=nil;[self openRouteURL:u];}
}
- (void)showSessionError:(NSError*)error{[_signInNotice release];_signInNotice=nil;[_notice release];_notice=[CGXChatErrorText(error)copy];[_account showSessionError:error];[_welcome applySessionSummary:_summary notice:_notice];[self renderDrawer];}
- (void)welcomeDidRequestSignIn:(CGXChatWelcomeController*)w{(void)w;CGXChatSignIn(_host,_core,self.view.window?:self.view);}
- (void)conversationRequestsSignIn:(CGXChatConversationController*)c{(void)c;CGXChatSignIn(_host,_core,self.view.window?:self.view);}
- (void)applySignInInteraction:(NSDictionary*)interaction{
 NSDictionary*n=CGXSignInNotice(interaction);NSString*text=[n[@"text"]length]?n[@"text"]:nil;
 [_signInNotice release];_signInNotice=[text copy];[_notice release];_notice=nil;
 if([n[@"phase"]isEqual:@"failed"]){_notice=[text copy];[_account showSessionError:CGXAPIError(@"auth_failed",@"none")];} // a cancel is silent
 [_welcome applySessionSummary:_summary notice:_notice];[self renderDrawer];
}

#pragma mark History in the drawer

- (void)cancelRequest{_epoch++;[_request cancel];[_request release];_request=nil;_busy=NO;_refreshing=NO;}
- (void)loadPage:(NSString*)token{
 if(_busy||![self sessionReady])return;_busy=YES;[_notice release];_notice=nil;[self renderDrawer];NSUInteger epoch=++_epoch;__block BOOL finished=NO;
 id<CGXAPITask>task=[_core perform:@"history.list"parameters:@{@"pageToken":token?:(id)NSNull.null,@"limit":@20}event:nil completion:^(NSDictionary*page,NSError*error){finished=YES;if(epoch!=_epoch)return;[_request release];_request=nil;_busy=NO;
  if(error){[_notice release];_notice=[CGXChatErrorText(error)copy];}else if(![_history acceptPage:page token:token]){[_notice release];_notice=[CGXL(@"History arrived in an unknown format. Try loading it again later.")copy];}else{_historyStale=NO;[_historyLoaded release];_historyLoaded=[NSDate new];}
  [self renderDrawer];[NSNotificationCenter.defaultCenter postNotificationName:@"CGXChatUIChanged"object:self];}];
 if(!finished&&epoch==_epoch)_request=[task retain];
}
- (void)loadFirst{if(_busy)return;if(_history.loaded){[self refreshFirst];return;}[_history reset];[self loadPage:nil];}
// A loaded list is read again without leaving the screen: no "Loading…", no empty drawer. When the
// page arrives, the drawer moves the rows that changed into place; a failed read keeps the old list.
- (void)refreshFirst{
 if(_busy||![self sessionReady])return;_busy=YES;_refreshing=YES;NSUInteger epoch=++_epoch;__block BOOL finished=NO;
 id<CGXAPITask>task=[_core perform:@"history.list"parameters:@{@"pageToken":NSNull.null,@"limit":@20}event:nil completion:^(NSDictionary*page,NSError*error){finished=YES;if(epoch!=_epoch)return;[_request release];_request=nil;_busy=NO;_refreshing=NO;
  if(!error&&[_history refreshFirstPage:page]){_historyStale=NO;[_notice release];_notice=nil;[_historyLoaded release];_historyLoaded=[NSDate new];}
  [self updateDrawerAnimated:YES];}];
 if(!finished&&epoch==_epoch)_request=[task retain];
}
- (void)loadMore{if(_history.nextToken)[self loadPage:_history.nextToken];}
- (void)drawerWillOpen{
 if(_drawer&&(_drawerDirty||!_drawer.sections))[self buildDrawer]; // changed while hidden: rebuilt before it shows
#ifdef CGX_PERF_PROBE
 if(_perfHistory)return; // synthetic rows: no history or pins request
#endif
 // History is read when the drawer opens (once, then again when stale or after 2 minutes).
 if([self sessionReady]&&(!_history.loaded||_historyStale||(_historyLoaded&&-_historyLoaded.timeIntervalSinceNow>120))&&!_busy)[self loadFirst];
 if([self sessionReady]&&_pinsWanted&&!_pins.busy&&CGXCanPerformOperation(_core,@"pins.list")){_pinsWanted=NO;[_pins perform:@"pins.list"parameters:@{}];} // pinned chats: once, again after a pin change
}
// `today` is the start of the current day and `now` the current time, both computed once per list:
// a calendar lookup for every row made long histories slow to show.
static NSString*CGXDayLabel(NSNumber*updated,NSTimeInterval today,NSTimeInterval now){
 if(![updated isKindOfClass:NSNumber.class])return CGXL(@"Earlier");NSTimeInterval age=now-updated.doubleValue;
 if(updated.doubleValue>=today&&updated.doubleValue<today+86400)return CGXL(@"Today");if(age<2*86400)return CGXL(@"Yesterday");if(age<7*86400)return CGXL(@"Previous 7 days");if(age<30*86400)return CGXL(@"Previous 30 days");return CGXL(@"Earlier");
}
// The list is rebuilt only while it can be seen. A change while the drawer is hidden only marks it,
// and the list is rebuilt as the drawer opens; the iPad split view shows it all the time.
- (BOOL)drawerVisible{
 UIViewController*side=_reveal.drawerViewController;if(!_reveal.isViewLoaded||!side.isViewLoaded||side.view.hidden)return NO;
 if(_reveal.drawerOpen)return YES;
 // Opening by a drag: the frame follows the finger. A closing animation already has its final frame.
 return CGXIsPad()?CGRectGetMaxX(side.view.frame)>0:_nav.view.superview.frame.origin.x>0;
}
- (void)renderDrawer{
 if(!_drawer)return;
 if(_drawerPending)return; // an animated update waits for the list to settle and shows this too
 if(![self drawerVisible]){_drawerDirty=YES;return;}
 [self buildDrawer];
}
// A background refresh (history, pins) is applied with animation once the list is still: not while a
// finger scrolls it, it decelerates or the drawer slides. The batch update and the rebuild (8 ms for
// 20 chats, 32 ms for 300 on an iPhone 5) would drop frames there or cut the slide off.
- (void)updateDrawerAnimated:(BOOL)announce{
 if(announce)_drawerAnnounces=YES;_drawerPending=YES;[self flushDrawer];
}
- (BOOL)drawerSettled{
 UITableView*t=_drawer.tableView;if(t.dragging||t.decelerating)return NO;
 UIView*side=_reveal.drawerViewController.view,*front=_nav.view.superview;
 if(side.layer.animationKeys.count||front.layer.animationKeys.count)return NO;
 return CGXIsPad()?(_reveal.masterPinned||side.frame.origin.x==0):front.frame.origin.x==_reveal.drawerWidth;
}
// Checked again every 0.1 s in the default run-loop mode, so not before a scroll has ended; after 3 s
// of waiting the update is applied anyway.
- (void)flushDrawer{
 [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(flushDrawer)object:nil];
 if(!_drawerPending)return;
 if(!_drawer||![self drawerVisible]){_drawerPending=NO;_drawerWaits=0;_drawerDirty=YES;[self announceDrawer];return;}
 if(_drawerWaits<30&&![self drawerSettled]){_drawerWaits++;[self performSelector:@selector(flushDrawer)withObject:nil afterDelay:.1];return;}
 _drawerPending=NO;_drawerWaits=0;_drawerAnimates=YES;[self buildDrawer];_drawerAnimates=NO;[self announceDrawer];
}
- (void)announceDrawer{if(!_drawerAnnounces)return;_drawerAnnounces=NO;[NSNotificationCenter.defaultCenter postNotificationName:@"CGXChatUIChanged"object:self];}
// History titles folded (case and diacritics) once per change of the list, so a search keystroke
// compares plain strings. The rows are compared by identity: -items returns a new array each time.
- (NSArray*)foldedTitles:(NSArray*)items{
 BOOL same=_foldItems.count==items.count;for(NSUInteger n=0;same&&n<items.count;n++)same=_foldItems[n]==items[n];
 if(!same){NSMutableArray*f=[NSMutableArray arrayWithCapacity:items.count];NSString*untitled=CGXL(@"Untitled");
  for(NSDictionary*d in items)[f addObject:[([d[@"title"]length]?d[@"title"]:untitled)stringByFoldingWithOptions:NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch locale:nil]];
  [_foldItems release];_foldItems=[items retain];[_foldTitles release];_foldTitles=[f copy];}
 return _foldTitles;
}
- (void)buildDrawer{
 _drawerDirty=NO;BOOL search=YES;_drawer.showsSearch=search;if(!search){[_search release];_search=nil;}
 NSMutableArray*sections=[NSMutableArray array];NSString*current=_conversation.conversationId;
 CGXDrawerItem*newChat=[CGXDrawerItem itemWithTitle:CGXL(@"New chat")glyph:@"compose" style:CGXDrawerRowNav];newChat.current=current==nil&&_nav.topViewController==_conversation;newChat.userInfo=@"new";
 NSArray*items=_history.items;
#ifdef CGX_PERF_PROBE
 if(_perfHistory)items=_perfHistory;
#endif
 if(_search.length&&[self supportsFeature:CGXChatFeatureHistorySearch]){
  // history.search: paged results from the account, not a filter of the loaded titles.
  NSMutableArray*found=[NSMutableArray array];for(NSDictionary*d in _searcher.items){CGXDrawerItem*i=[CGXDrawerItem itemWithTitle:([d[@"title"]length]?d[@"title"]:CGXL(@"Untitled"))glyph:nil style:CGXDrawerRowChat];i.userInfo=d;i.current=[d[@"id"]isEqual:current];[found addObject:i];}
  CGXDrawerSection*s=[CGXDrawerSection sectionWithTitle:(_searcher.loaded?[NSString stringWithFormat:CGXL(@"Found · %lu"),(unsigned long)found.count]:CGXL(@"Search in chats"))items:found];
  if(!found.count)s.emptyText=_searcher.issue?CGXChatErrorText(CGXAPIErrorWithStage(CGXAPIError(_searcher.issue,@"none"),@"H3")):_searcher.loaded?[NSString stringWithFormat:CGXL(@"Nothing found for “%@”."),_search]:(_searcher.busy?nil:CGXL(@"Searching starts when you stop typing."));
  [sections addObject:s];NSMutableArray*tail=[NSMutableArray array];
  if(_searcher.busy||_searcher.nextToken){CGXDrawerItem*more=[CGXDrawerItem itemWithTitle:(_searcher.busy?CGXL(@"Searching…"):CGXL(@"Show more"))glyph:nil style:CGXDrawerRowMore];more.busy=_searcher.busy;more.userInfo=@"search-more";[tail addObject:more];}
  if(_searcher.issue&&!_searcher.busy){CGXDrawerItem*retry=[CGXDrawerItem itemWithTitle:CGXL(@"Try again")glyph:nil style:CGXDrawerRowMore];retry.userInfo=@"search-retry";[tail addObject:retry];}
  if(tail.count)[sections addObject:[CGXDrawerSection sectionWithTitle:nil items:tail]];
  [self addGlobalSearchTo:sections];
 }else if(_search.length){
  NSString*q=[_search stringByFoldingWithOptions:NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch locale:nil];NSArray*folded=q.length?[self foldedTitles:items]:nil;NSUInteger n=0;
  NSMutableArray*found=[NSMutableArray array];for(NSDictionary*d in items){NSString*f=folded?folded[n++]:nil;NSString*t=[d[@"title"]length]?d[@"title"]:CGXL(@"Untitled");if(f?[f rangeOfString:q].location!=NSNotFound:[t rangeOfString:_search options:NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch].location!=NSNotFound){CGXDrawerItem*i=[CGXDrawerItem itemWithTitle:t glyph:nil style:CGXDrawerRowChat];i.userInfo=d;i.current=[d[@"id"]isEqual:current];[found addObject:i];}}
  CGXDrawerSection*s=[CGXDrawerSection sectionWithTitle:[NSString stringWithFormat:CGXL(@"Chats · %lu"),(unsigned long)found.count]items:found];s.emptyText=[NSString stringWithFormat:CGXL(@"Nothing found for “%@”."),_search];[sections addObject:s];
  [self addGlobalSearchTo:sections];
 }else{
  NSMutableArray*top=[NSMutableArray arrayWithObject:newChat];
  if(CGXRemoteLibraryAvailable(_core)){CGXDrawerItem*i=[CGXDrawerItem itemWithTitle:CGXL(@"Library")glyph:@"library" style:CGXDrawerRowNav];i.userInfo=@"library";[top addObject:i];}
  if(CGXProjectsAvailable(_core)){CGXDrawerItem*i=[CGXDrawerItem itemWithTitle:CGXL(@"Projects")glyph:@"folder" style:CGXDrawerRowNav];i.userInfo=@"projects";[top addObject:i];}
  if(CGXConversationArchiveAvailable(_core)){CGXDrawerItem*i=[CGXDrawerItem itemWithTitle:CGXL(@"Archive (collection)")glyph:@"archive" style:CGXDrawerRowNav];i.userInfo=@"archive";[top addObject:i];}
  // Account destinations (prototype order: GPT, Tasks, Locked chats), each only when its read is granted.
  for(NSDictionary*e in [CGXDrawerEntries(_core) arrayByAddingObjectsFromArray:CGXChatDrawerExtensionEntries(_core)]){if([e[@"key"]isEqual:@"codex"]&&[_host respondsToSelector:@selector(chatCodexController)])continue;CGXDrawerItem*i=[CGXDrawerItem itemWithTitle:e[@"title"]glyph:e[@"glyph"]style:CGXDrawerRowNav];i.userInfo=e[@"key"];i.accessibilityIdentifier=e[@"identifier"];[top addObject:i];}
  if([_host respondsToSelector:@selector(chatCodexAvailable)]&&[_host chatCodexAvailable]){CGXDrawerItem*i=[CGXDrawerItem itemWithTitle:CGXL(@"Codex")glyph:@"terminal"style:CGXDrawerRowNav];i.userInfo=@"codex";i.accessibilityIdentifier=@"chat.drawer.codex";[top addObject:i];}
  // Account › Side menu: the user's choice of shown destinations («New chat» always stays).
  for(CGXDrawerItem*i in [[top copy]autorelease])if(i!=newChat&&[i.userInfo isKindOfClass:NSString.class]&&!CGXChatDrawerShows(i.userInfo))[top removeObject:i];
  [sections addObject:[CGXDrawerSection sectionWithTitle:nil items:top]];
  // Row actions: the account's operation tiers are read once per list, not eight times per row. Only
  // "archived" can tell rows apart, from the first history row with that ID as in -conversationInfo:.
  CGXConversationActionAccess access=CGXConversationActionAccessFor(_core);NSMutableDictionary*firstRow=nil;
  if(!access.always&&access.archive!=access.unarchive){firstRow=[NSMutableDictionary dictionary];for(NSDictionary*d in items){id k=d[@"id"];if([k isKindOfClass:NSString.class]&&!firstRow[k])firstRow[k]=d;}}
  NSArray*pinned=!_pins.error?_pins.result[@"items"]:nil;NSMutableArray*pins=[NSMutableArray array];
  for(NSDictionary*d in pinned){if(![d isKindOfClass:NSDictionary.class]||![d[@"id"]isKindOfClass:NSString.class])continue;CGXDrawerItem*i=[CGXDrawerItem itemWithTitle:([d[@"title"]length]?d[@"title"]:CGXL(@"Untitled"))glyph:@"pin" style:CGXDrawerRowChat];i.userInfo=d;i.current=[d[@"id"]isEqual:current];i.actionsAvailable=CGXConversationHasActions(access,firstRow?(firstRow[d[@"id"]]?:@{@"id":d[@"id"]}):d);[pins addObject:i];}
  if(pins.count)[sections addObject:[CGXDrawerSection sectionWithTitle:CGXL(@"Pinned")items:pins]];
  NSString*label=nil;NSMutableArray*group=nil;NSDate*nowDate=[NSDate date];NSDate*dayStart=nil;
  if(![NSCalendar.currentCalendar rangeOfUnit:NSDayCalendarUnit startDate:&dayStart interval:NULL forDate:nowDate])dayStart=nowDate;
  NSTimeInterval now=nowDate.timeIntervalSince1970,today=dayStart.timeIntervalSince1970;
  for(NSDictionary*d in items){NSString*l=CGXDayLabel(d[@"updatedAt"],today,now);if(![l isEqual:label]){if(group.count)[sections addObject:[CGXDrawerSection sectionWithTitle:label items:group]];label=l;group=[NSMutableArray array];}
   CGXDrawerItem*i=[CGXDrawerItem itemWithTitle:([d[@"title"]length]?d[@"title"]:CGXL(@"Untitled"))glyph:nil style:CGXDrawerRowChat];i.userInfo=d;i.current=[d[@"id"]isEqual:current];
   i.actionsAvailable=CGXConversationHasActions(access,firstRow?(firstRow[d[@"id"]]?:d):d);[group addObject:i];}
  if(group.count)[sections addObject:[CGXDrawerSection sectionWithTitle:label items:group]];
  if(_notice&&!_busy){CGXDrawerSection*note=[CGXDrawerSection sectionWithTitle:nil items:@[]];note.emptyText=_notice;[sections addObject:note];}
  NSMutableArray*tail=[NSMutableArray array];
  BOOL loading=_busy&&!_refreshing;if(loading||_history.nextToken){CGXDrawerItem*more=[CGXDrawerItem itemWithTitle:(loading?CGXL(@"Loading…"):CGXL(@"Show more"))glyph:nil style:CGXDrawerRowMore];more.busy=loading;more.userInfo=@"more";[tail addObject:more];}
  if(_notice&&!_busy){CGXDrawerItem*retry=[CGXDrawerItem itemWithTitle:CGXL(@"Try again")glyph:nil style:CGXDrawerRowMore];retry.userInfo=@"retry";[tail addObject:retry];}
  CGXDrawerSection*t=[CGXDrawerSection sectionWithTitle:nil items:tail];
  if(!tail.count&&!items.count&&!_notice)t.emptyText=_history.loaded?CGXL(@"Your conversations will appear here."):([self sessionReady]?nil:CGXL(@"History appears after the session is restored."));
  if(tail.count||t.emptyText)[sections addObject:t];
 }
 [_drawer setSections:sections animated:_drawerAnimates];
 // Name / e-mail from the session's /me check when known; the second line stays the session state
 // unless the session is active and both a name and an e-mail are known.
 BOOL auth=[_summary[@"authenticated"]boolValue],validating=[_summary[@"state"]isEqual:@"validating"];NSString*shown=CGXChatAccountDisplayName(_profile);
 _drawer.accountName=shown?:CGXL(@"Account");_drawer.accountEmail=validating?CGXL(@"Checking session…"):!auth?CGXL(@"Login required"):(_profile[@"name"]&&_profile[@"email"])?_profile[@"email"]:CGXL(@"Session active");_drawer.accountInitials=CGXChatAccountInitials(_profile);
 if(_updates.availableVersion&&auth&&!validating)_drawer.accountEmail=[NSString stringWithFormat:CGXL(@"Update to %@"),_updates.availableVersion];
 _drawer.tableView.accessibilityIdentifier=@"chat.history.table";
}
- (void)drawer:(CGXDrawerController*)d didSelectItem:(CGXDrawerItem*)item{
 (void)d;id info=item.userInfo;
 if([info isEqual:@"new"]){[self newConversation];return;}
 if([info isEqual:@"more"]){if(!_busy)[self loadMore];return;}
 if([info isEqual:@"retry"]){[self loadFirst];return;}
 if([info isEqual:@"search-more"]){[_searcher loadMore];return;}
 if([info isEqual:@"search-global"]){[self searchGlobal];return;}
 if([info isEqual:@"search-global-more"]){[_global loadMore];[self renderDrawer];return;}
 if([info isEqual:@"search-global-retry"]){[_global retry];[self renderDrawer];return;}
 if([info isKindOfClass:NSDictionary.class]&&info[@"global"]){[self openGlobal:info[@"global"]];return;}
 if([info isEqual:@"library"]||[info isEqual:@"projects"]||[info isEqual:@"archive"]||CGXIsDrawerKey(info)||[info isEqual:@"images"]||[info isEqual:@"codex"]){[self pushCollection:info];return;}
 if([info isEqual:@"search-retry"]){NSString*q=[[_searcher.query copy]autorelease];[_searcher setQuery:@""];[_searcher setQuery:q];[_searcher search];return;}
 if(![info isKindOfClass:NSDictionary.class]||![self sessionReady])return;
 NSString*identifier=info[@"id"];if([identifier isEqual:_conversation.conversationId]&&_nav.topViewController==_conversation){[_reveal setDrawerOpen:NO animated:YES];return;}
 if([_conversation.diagnostics[@"sending"]boolValue]&&![identifier isEqual:_conversation.conversationId]){/* the running send keeps its own screen state; switching cancels only observation */}
 NSDictionary*snapshot=nil;CGXChatConversationController*c=[self conversationForIdentifier:identifier snapshot:&snapshot];c.conversationTitle=[info[@"title"]length]?info[@"title"]:nil;[self setFront:c];if(snapshot)[c resumeRecoverySnapshot:snapshot];[_host chatPrepareConversation:identifier];
}
// Global search covers projects, GPTs and files. search.global runs only on
// an explicit tap for the typed query. Every result kind is listed — chats, projects, Library files and
// pages — those ChatGPT X cannot open say where they open; further pages continue with the service's
// opaque token, and a partial answer names the sources that did not answer.
- (NSString*)globalTrimmed{return[_search stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];}
- (BOOL)globalOpenable:(NSDictionary*)e{
 NSString*k=e[@"kind"];if([k isEqual:@"conversation"])return YES;if([k isEqual:@"project"])return CGXProjectsAvailable(_core);
 if([k isEqual:@"file"])return CGXAccountFeatureAvailable(_core,@"library.node.get");return NO;
}
- (void)addGlobalSearchTo:(NSMutableArray*)sections{
 if(!CGXAccountFeatureAvailable(_core,@"search.global")||![self sessionReady])return;NSString*q=[self globalTrimmed];if(!q.length||q.length>240)return;
 if(![_globalQuery isEqual:q]){CGXDrawerItem*go=[CGXDrawerItem itemWithTitle:CGXL(@"Also search projects and files")glyph:nil style:CGXDrawerRowMore];go.userInfo=@"search-global";go.accessibilityIdentifier=@"chat.drawer.search_global";[sections addObject:[CGXDrawerSection sectionWithTitle:nil items:@[go]]];return;}
 NSMutableArray*found=[NSMutableArray array];NSDictionary*glyphs=@{@"conversation":@"compose",@"project":@"folder",@"file":@"file",@"page":@"text"};
 for(NSDictionary*r in _global.items){NSDictionary*e=CGXSearchEntry(r);if(!e)continue;
  CGXDrawerItem*i=[CGXDrawerItem itemWithTitle:e[@"title"]glyph:glyphs[e[@"kind"]]style:CGXDrawerRowChat];i.userInfo=@{@"global":e};i.accessibilityIdentifier=@"chat.drawer.global_row";
  if(![self globalOpenable:e])i.count=CGXL(@"Web"); // opens in the web version: tapping explains it
  [found addObject:i];}
 NSString*notice=CGXSearchNotice(_global.pageResults);
 CGXDrawerSection*s=[CGXDrawerSection sectionWithTitle:(_global.loaded?[NSString stringWithFormat:CGXL(@"Elsewhere · %lu"),(unsigned long)found.count]:CGXL(@"Elsewhere"))items:found];
 if(!found.count)s.emptyText=_global.busy?CGXL(@"Searching…"):_global.error?CGXOperationErrorText(_global.error):notice?:[NSString stringWithFormat:CGXL(@"Nothing found for “%@”."),q];
 [sections addObject:s];
 NSMutableArray*tail=[NSMutableArray array];
 if(found.count&&notice){CGXDrawerSection*n=[CGXDrawerSection sectionWithTitle:nil items:@[]];n.emptyText=notice;[sections addObject:n];}
 if(found.count&&_global.error){CGXDrawerSection*e=[CGXDrawerSection sectionWithTitle:nil items:@[]];e.emptyText=CGXOperationErrorText(_global.error);[sections addObject:e];}
 if(_global.busy&&found.count){CGXDrawerItem*b=[CGXDrawerItem itemWithTitle:CGXL(@"Searching…")glyph:nil style:CGXDrawerRowMore];b.busy=YES;[tail addObject:b];}
 else if(_global.retryAvailable){CGXDrawerItem*retry=[CGXDrawerItem itemWithTitle:CGXL(@"Try again")glyph:nil style:CGXDrawerRowMore];retry.userInfo=@"search-global-retry";retry.accessibilityIdentifier=@"chat.drawer.global_retry";[tail addObject:retry];}
 else if(_global.hasMore){CGXDrawerItem*more=[CGXDrawerItem itemWithTitle:CGXL(@"Show more")glyph:nil style:CGXDrawerRowMore];more.userInfo=@"search-global-more";more.accessibilityIdentifier=@"chat.drawer.global_more";[tail addObject:more];}
 if(tail.count)[sections addObject:[CGXDrawerSection sectionWithTitle:nil items:tail]];
}
- (void)openGlobal:(NSDictionary*)e{
 NSString*k=e[@"kind"];
 if([k isEqual:@"conversation"]){[self chatOpenConversation:e[@"conversationId"]title:e[@"title"]];return;}
 if([k isEqual:@"project"]&&CGXProjectsAvailable(_core)){[self chatOpenProject:e[@"projectId"]];return;}
 if([k isEqual:@"file"]&&CGXAccountFeatureAvailable(_core,@"library.node.get")){[self chatOpenLibraryItem:e[@"libraryItemId"]];return;}
 NSString*where=[k isEqual:@"page"]?CGXL(@"Pages open in the ChatGPT web version."):[k isEqual:@"file"]?CGXL(@"This file opens in the ChatGPT web version."):CGXL(@"This result opens in the ChatGPT web version.");
 [CGXHUD showText:(e[@"snippet"]?[NSString stringWithFormat:@"%@\n%@",e[@"snippet"],where]:where)kind:CGXHUDTextOnly inView:self.view.window seconds:2.4];
}
- (void)searchGlobal{
 NSString*q=[self globalTrimmed];if(!q.length||q.length>240||![self sessionReady])return;
 [_globalQuery release];_globalQuery=[q copy];_global.parameters=@{@"query":q,@"filter":@"all",@"includeFolders":@NO,@"includeSpaces":@NO,@"providers":@[@"native"]};[_global reload];[self renderDrawer];
}
- (void)drawer:(CGXDrawerController*)d searchTextDidChange:(NSString*)text{
 (void)d;BOOL refining=_search.length&&text.length;[_search release];_search=[text copy];[_searchTimer invalidate];_searchTimer=nil;
 if(_globalQuery&&![_globalQuery isEqual:[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]]){[_global reset];[_globalQuery release];_globalQuery=nil;}
 BOOL remote=[self supportsFeature:CGXChatFeatureHistorySearch];
 if(remote){[_searcher setQuery:text];if(_searcher.query.length&&[self sessionReady])_searchTimer=[NSTimer scheduledTimerWithTimeInterval:.45 target:self selector:@selector(searchTimer:)userInfo:nil repeats:NO];} // one request after typing pauses
 // The loaded titles are filtered again once typing pauses for 0.15 s; starting or clearing a search shows at once.
 [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(renderDrawer)object:nil];
 if(refining&&!remote)[self performSelector:@selector(renderDrawer)withObject:nil afterDelay:.15];else[self renderDrawer];
}
- (void)searchTimer:(NSTimer*)t{(void)t;_searchTimer=nil;if([self sessionReady])[_searcher search];}
- (void)chatModelDidChange:(id)model{if(model==_pins)[self updateDrawerAnimated:NO];else if(model==_searcher||model==_global)[self renderDrawer];} // pins arrive after the history refresh: one animated update, not a reload that cuts it off
- (void)checkForAppUpdates {
 // Do not add network or layout work to the launch path.
 [NSObject cancelPreviousPerformRequestsWithTarget:_updates selector:@selector(checkAutomatically) object:nil];
 [_updates performSelector:@selector(checkAutomatically) withObject:nil afterDelay:5];
}
- (BOOL)canPresentAppUpdate:(BOOL)manual {
 if(UIApplication.sharedApplication.applicationState!=UIApplicationStateActive||_launch||!self.view.window)return NO;
 if(manual)return _account.isViewLoaded&&_account.view.window&&_account.navigationController.topViewController==_account;
 return !self.presentedViewController&&!_reveal.drawerOpen&&
     (([self wantsWelcome]&&_welcomeNav.topViewController==_welcome)||
      ([self sessionReady]&&_conversation&&_nav.topViewController==_conversation));
}
- (BOOL)canInstallAppUpdate {
 NSDictionary*d=_conversation.diagnostics;
 return ![_core.diagnostics[@"activeCount"]integerValue]&&![d[@"sending"]boolValue]&&
     ![d[@"uncertain"]boolValue]&&![d[@"draftLength"]integerValue]&&
     ![d[@"draftAttachments"][@"items"]integerValue]&&
     (!_conversation.presentedViewController||_conversation.presentedViewController==_account.navigationController);
}
- (void)appUpdateChanged {
 if(_account.isViewLoaded)[_account.tableView reloadData];
 [self renderDrawer];
}
- (void)dismissAccountSheet{[self dismissViewControllerAnimated:YES completion:nil];}
- (void)drawerDidTapAccount:(CGXDrawerController*)d{
 (void)d;if(!_account){_account=[[CGXChatSessionController alloc]initWithHost:_host summary:_summary];_account.core=_core;_account.updates=_updates;}[_account applyAccountProfile:_profile];[_account applySessionSummary:_summary];
 if(CGXIsPad()){
  [_reveal setDrawerOpen:NO animated:YES];
  if(_account.parentViewController)[_account removeFromParentViewController];
  _account.navigationItem.rightBarButtonItem=[[[UIBarButtonItem alloc]initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(dismissAccountSheet)]autorelease];
  UINavigationController*anav=[[[UINavigationController alloc]initWithRootViewController:_account]autorelease];
  [CGXTheme styleNavigationBar:anav.navigationBar variant:[CGXTheme defaultBarVariant]];
  [CGXTheme presentFormSheet:anav fromViewController:self animated:YES completion:nil];
  return;
 }
 [_nav popToRootViewControllerAnimated:NO];[_reveal setDrawerOpen:NO animated:YES];[_nav pushViewController:_account animated:YES];
}
- (void)viewDidLoad{[super viewDidLoad];NSNotificationCenter*nc=NSNotificationCenter.defaultCenter;[nc addObserver:self selector:@selector(revealChanged:)name:CGXRevealControllerWillOpenDrawerNotification object:nil];[nc addObserver:self selector:@selector(revealLayoutChanged:)name:CGXRevealControllerLayoutDidChangeNotification object:nil];[nc addObserver:self selector:@selector(drawerVisibilityChanged:)name:CGXChatDrawerVisibilityChanged object:nil];[nc addObserver:self selector:@selector(appearanceChanged:)name:CGXThemeAppearanceDidChangeNotification object:nil];}
- (void)appearanceChanged:(NSNotification*)n{(void)n;if(self.isViewLoaded)self.view.backgroundColor=[CGXTheme drawerBackgroundColor];if(_nav)[CGXTheme styleNavigationBar:_nav.navigationBar variant:_conversation.temporary?CGXBarVariantTemporary:[CGXTheme defaultBarVariant]];if(_masterNav)[CGXTheme styleNavigationBar:_masterNav.navigationBar variant:CGXBarVariantSide];if(_welcomeNav)[CGXTheme styleNavigationBar:_welcomeNav.navigationBar variant:[CGXTheme defaultBarVariant]];if([self.presentedViewController isKindOfClass:UINavigationController.class])[CGXTheme styleNavigationBar:((UINavigationController*)self.presentedViewController).navigationBar variant:[CGXTheme defaultBarVariant]];}
- (void)drawerVisibilityChanged:(NSNotification*)n{(void)n;[self renderDrawer];}
- (void)revealChanged:(NSNotification*)n{if(n.object==_reveal)[self drawerWillOpen];}
- (void)revealLayoutChanged:(NSNotification*)n{if(n.object==_reveal&&_reveal.masterPinned)[self drawerWillOpen];}

#pragma mark Conversation navigation (CGXChatNavigator)

- (void)pushCollection:(NSString*)kind{
 if(![self sessionReady])return;UIViewController*c=([kind isEqual:@"codex"]&&[_host respondsToSelector:@selector(chatCodexController)])?[_host chatCodexController]:CGXChatDrawerExtensionScreen(_core,kind,self);if(!c&&[kind isEqual:@"codex"]&&[_host respondsToSelector:@selector(chatCodexController)])return;if(!c)c=[kind isEqual:@"library"]?CGXCreateRemoteLibrary(_core,self):[kind isEqual:@"projects"]?CGXCreateProjectList(_core,self):CGXIsDrawerKey(kind)?CGXCreateDrawerScreen(_core,kind,self):CGXCreateConversationArchive(_core,self);
 [_nav popToRootViewControllerAnimated:NO];[_reveal setDrawerOpen:NO animated:YES];if(c)[_nav pushViewController:c animated:YES];
}
- (id)conversationNavigator{return self;}
- (NSDictionary*)conversationInfo:(NSString*)identifier{
 if(![identifier isKindOfClass:NSString.class])return @{};NSMutableDictionary*d=[NSMutableDictionary dictionaryWithObject:identifier forKey:@"id"];
 NSArray*historyItems=_history.items;
#ifdef CGX_PERF_PROBE
 if(_perfHistory)historyItems=_perfHistory;
#endif
 for(NSDictionary*h in historyItems)if([h[@"id"]isEqual:identifier]){if([h[@"currentNode"]isKindOfClass:NSString.class])d[@"currentNode"]=h[@"currentNode"];d[@"archived"]=h[@"archived"]?:@NO;if(h[@"title"])d[@"title"]=h[@"title"];break;}
 if(_pins.result&&!_pins.error){d[@"pinned"]=@NO;for(NSDictionary*x in _pins.result[@"items"])if([x[@"id"]isEqual:identifier])d[@"pinned"]=@YES;}
 return d;
}
- (void)drawer:(CGXDrawerController*)d didLongPressItem:(CGXDrawerItem*)item{
 (void)d;NSDictionary*info=item.userInfo;if(![info isKindOfClass:NSDictionary.class]||![self sessionReady])return;NSDictionary*v=[self conversationInfo:info[@"id"]];NSArray*actions=CGXConversationActions(_core,v);NSArray*accountActions=CGXAccountFeatureConversationActions(_core,v);if(!actions.count&&!accountActions.count)return;
 NSDictionary*titles=@{@"rename":CGXL(@"Rename"),@"pin":CGXL(@"Pin"),@"unpin":CGXL(@"Unpin"),@"share":CGXL(@"Share link…"),@"move":CGXL(@"Move to project…"),@"files":CGXL(@"Files in this chat"),@"archive":CGXL(@"Archive (action)"),@"unarchive":CGXL(@"Return from archive")};
 NSMutableArray*buttons=[NSMutableArray array],*keys=[NSMutableArray array];for(NSString*a in actions)if(titles[a]){[buttons addObject:titles[a]];[keys addObject:a];}
 for(NSDictionary*x in accountActions){[buttons addObject:x[@"title"]];[keys addObject:[@"account-feature:"stringByAppendingString:x[@"key"]]];}
 void(^handler)(NSInteger,NSString*)=^(NSInteger n,NSString*t){(void)t;NSString*a=n==-2?@"delete":(n>=0&&(NSUInteger)n<keys.count)?keys[(NSUInteger)n]:nil;if(!a)return;
  // Delivered after the action sheet is gone. Share is a modal: the drawer closes without animation and
  // the window's root (this controller) presents it, so no drawer or sheet transition overlaps it.
  if([a hasPrefix:@"account-feature:"]){[_reveal setDrawerOpen:NO animated:YES];CGXRunAccountFeatureConversationAction(_nav,_core,[a substringFromIndex:[@"account-feature:" length]],v,self);return;}
  if([a isEqual:@"share"]){[_reveal setDrawerOpen:NO animated:NO];CGXRunConversationAction(self,_core,a,v,self);}
  else if([a isEqual:@"files"]){[_reveal setDrawerOpen:NO animated:YES];CGXRunConversationAction(_nav.topViewController,_core,a,v,self);}else CGXRunConversationAction(self,_core,a,v,self);};
 if(CGXIsPad()&&_drawer.isViewLoaded){
  CGRect anchor=CGRectMake(floor(_drawer.tableView.bounds.size.width/2),120,1,1);
  for(NSUInteger s=0;s<_drawer.sections.count;s++){NSArray*its=[_drawer.sections[s]items];NSUInteger idx=[its indexOfObjectIdenticalTo:item];if(idx!=NSNotFound){anchor=[_drawer.tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)idx inSection:(NSInteger)s]];break;}}
  CGXShowActionSheetFromRect(anchor,_drawer.tableView,item.title,buttons,[actions containsObject:@"delete"]?CGXL(@"Delete chat"):nil,handler);
 }else{
  CGXShowActionSheet(self.view.window?:self.view,item.title,buttons,[actions containsObject:@"delete"]?CGXL(@"Delete chat"):nil,handler);
 }
}
- (void)chatOpenConversation:(NSString*)identifier title:(NSString*)title{
 if(![self sessionReady]||!_nav)return;[_conversation dismissViewControllerAnimated:NO completion:nil];
 if(![self openConversationIdentifier:identifier])[CGXHUD showText:CGXL(@"Finish the current message first.")kind:CGXHUDTextOnly inView:self.view.window seconds:1.6];
 else if(title.length&&!_conversation.conversationTitle.length)_conversation.conversationTitle=title;
}
- (void)chatConversation:(NSString*)identifier changed:(NSString*)change{
 _historyStale=YES;if([change isEqual:@"pinned"]){_pinsWanted=YES;[_pins reset];}
 if(([change isEqual:@"deleted"]||[change isEqual:@"archived"]||[change isEqual:@"locked"])&&[identifier isEqual:_conversation.conversationId]){[_nav popToRootViewControllerAnimated:NO];[self setFront:[self makeConversation:nil]];}
 if(_reveal.drawerOpen||_reveal.masterPinned)[self loadFirst];[self renderDrawer]; // a new title arrives with the history refresh
}
// App routes never replace an unsent draft: home only reveals the open chat; a conversation
// route waits until the draft is sent or cleared (explicit New chat / history stay as before).
- (void)chatShowHome{if(!_nav)return;[_conversation dismissViewControllerAnimated:NO completion:nil];[_nav popToRootViewControllerAnimated:NO];[_reveal setDrawerOpen:NO animated:YES];}
- (BOOL)routeKeepsDraft:(NSString*)identifier{
 NSDictionary*d=_conversation.diagnostics;BOOL unsent=[d[@"draftLength"]unsignedIntegerValue]>0||[d[@"draftAttachments"][@"items"]unsignedIntegerValue]>0;
 return unsent&&![identifier isEqual:_conversation.conversationId];
}
- (void)chatRouteToConversation:(NSString*)identifier{
 if([identifier isEqual:_conversation.conversationId]){[self chatShowHome];return;}
 if([self routeKeepsDraft:identifier]){[self chatShowHome];[CGXHUD showText:CGXL(@"This chat has an unsent message. Send or clear it, then open the link again.")kind:CGXHUDTextOnly inView:self.view.window seconds:2.2];return;}
 [self chatOpenConversation:identifier title:nil];
}
- (BOOL)chatAttachLibraryDraft:(NSDictionary*)draft item:(NSDictionary*)item{return[_conversation attachLibraryDraft:draft item:item];}
- (NSString*)chatCurrentDraftId{return[_conversation interactionDraftId];}
- (void)chatComposeText:(NSString*)text{if(![self sessionReady]||!_nav)return;[_nav popToRootViewControllerAnimated:NO];[_reveal setDrawerOpen:NO animated:YES];[_conversation composeRouteText:text];}
- (void)chatOpenProject:(NSString*)projectId{
 if(![self sessionReady]||!_nav||!CGXCanPerformOperation(_core,@"projects.get"))return;[_reveal setDrawerOpen:NO animated:YES];
 if(![_nav.topViewController.title isEqual:CGXL(@"Projects")])[_nav popToRootViewControllerAnimated:NO];[_nav pushViewController:CGXCreateProject(_core,projectId,self)animated:YES];
}
- (void)chatNewChatWithGPT:(NSDictionary*)gpt{
 if(![self sessionReady]||!_nav||![gpt isKindOfClass:NSDictionary.class])return;CGXChatConversationController*c=[self makeConversation:nil];[c setGPT:gpt];
 [_nav popToRootViewControllerAnimated:NO];[self setFront:c];[_host chatPrepareConversation:nil];
 if([gpt[@"starter"]isKindOfClass:NSString.class])[c composeRouteText:gpt[@"starter"]]; // into the field, never sent
}
- (void)chatOpenLibraryItem:(NSString*)libraryItemId{
 if(![self sessionReady]||!_nav)return;UIViewController*c=CGXCreateLibraryItem(_core,libraryItemId,self);if(!c)return;
 [_reveal setDrawerOpen:NO animated:YES];[_nav popToRootViewControllerAnimated:NO];[_nav pushViewController:c animated:YES];
}
- (void)chatNewChatInProject:(NSDictionary*)project{
 if(![self sessionReady]||!_nav)return;CGXChatConversationController*c=[self makeConversation:nil];[c setProject:project];[_nav popToRootViewControllerAnimated:NO];[self setFront:c];[_host chatPrepareConversation:nil];
}
// openURL (main.m) and answer links: routes.resolve, then in-app navigation; waits for the session.
- (BOOL)openRouteURL:(NSURL*)url{
 if(!CGXIsChatRoute(url))return NO;if(![self sessionReady]||!_nav){[_pendingRoute release];_pendingRoute=[url copy];return YES;}
 return CGXHandleChatRoute(_core,url,self,^{[self chatShowHome];});
}

#pragma mark Conversations

- (void)newConversation{if(![self sessionReady]&&_summary)return;CGXChatConversationController*c=[self makeConversation:nil];[self setFront:c];[_host chatPrepareConversation:nil];}
- (void)conversationRequestsNewChat:(CGXChatConversationController*)c{(void)c;if(_conversation.conversationId||_nav.topViewController!=_conversation||[_conversation.diagnostics[@"messageCount"]unsignedIntegerValue])[self newConversation];}
- (void)conversationDidChange:(CGXChatConversationController*)c{
 if(c.temporary){[self renderDrawer];return;} // not saved in history: no refresh, no row
 NSString*identifier=c.conversationId;BOOL known=NO;for(NSDictionary*d in _history.items)if([d[@"id"]isEqual:identifier]){known=YES;break;}
 if(identifier&&!known)_historyStale=YES;
 if(identifier&&c.conversationTitle.length)[_history updateTitle:c.conversationTitle conversation:identifier];
 [self renderDrawer];
}
- (BOOL)openConversationIdentifier:(NSString*)identifier{
 if(![self sessionReady]||!_nav)return NO;NSDictionary*current=_conversation.diagnostics;if([current[@"sending"]boolValue]||[current[@"uncertain"]boolValue])return NO;
 [_nav popToRootViewControllerAnimated:NO];NSDictionary*snapshot=nil;CGXChatConversationController*c=[self conversationForIdentifier:identifier snapshot:&snapshot];
 for(NSDictionary*d in _history.items)if([d[@"id"]isEqual:identifier]&&[d[@"title"]length])c.conversationTitle=d[@"title"];
 [self setFront:c];if(snapshot)[c resumeRecoverySnapshot:snapshot];[_host chatPrepareConversation:identifier];return YES;
}

#pragma mark Recovery of an interrupted send

- (NSDictionary*)hostRecoveryFor:(NSString*)identifier{
 if(![_host respondsToSelector:@selector(chatRecoveryForConversation:)])return nil;NSDictionary*s=[_host chatRecoveryForConversation:identifier];
 if(![s isKindOfClass:NSDictionary.class]||![s[@"operationId"]isKindOfClass:NSString.class])return nil;
 return identifier&&![identifier isEqual:s[@"conversationId"]]?nil:s;
}
// A conversation opened by navigation shows its saved question + partial answer
// before the normal history read (the screen hydrates after the check).
- (CGXChatConversationController*)conversationForIdentifier:(NSString*)identifier snapshot:(NSDictionary**)snapshot{
 CGXChatConversationController*c=[self makeConversation:identifier];
 NSDictionary*s=identifier?[self hostRecoveryFor:identifier]:nil;[c applySessionSummary:_summary];[c applySessionReady:[self sessionReady]];
 if(s&&[c restoreRecoverySnapshot:s]){if(snapshot)*snapshot=s;}return c;
}
- (BOOL)restoreRecoverySnapshot:(NSDictionary*)s{
 if(![s isKindOfClass:NSDictionary.class]||![s[@"operationId"]isKindOfClass:NSString.class]||[self wantsWelcome]||![self sessionReady])return NO;
 if(!_conversation){_conversation=[[self makeConversation:nil]retain];_conversation.host=self;_initialConversation=YES;}
 [_conversation applySessionSummary:_summary];[_conversation applySessionReady:YES];
 if([_conversation matchesRecoverySnapshot:s]){[_conversation resumeRecoverySnapshot:s];[self renderDrawer];return YES;} // keeps its rows and older history
 NSDictionary*d=_conversation.diagnostics;BOOL front=!_nav||_nav.topViewController==_conversation;
 BOOL idle=![d[@"sending"]boolValue]&&![d[@"uncertain"]boolValue]&&![d[@"draftLength"]unsignedIntegerValue]&&!_conversation.presentedViewController;
 // Only the launch screen is filled; a New chat the user opened stays a new chat.
 if(idle&&front&&_initialConversation&&!_conversation.conversationId&&![d[@"messageCount"]unsignedIntegerValue]){
  if(![_conversation restoreRecoverySnapshot:s])return NO;[_conversation resumeRecoverySnapshot:s];[self renderDrawer];return YES;}
 // The same conversation is open from history without this send: reopen it from the snapshot (full history is read after the check).
 NSString*cid=s[@"conversationId"];
 if(idle&&front&&_nav&&![s[@"completed"]boolValue]&&[s[@"autoResume"]boolValue]&&[cid isKindOfClass:NSString.class]&&[cid isEqual:_conversation.conversationId]){
  CGXChatConversationController*c=[self makeConversation:cid];c.conversationTitle=_conversation.conversationTitle;[c applySessionSummary:_summary];
  if(![c restoreRecoverySnapshot:s])return NO;[self setFront:c];[c resumeRecoverySnapshot:s];return YES;}
 return NO;
}
- (void)prepareForBackground{[self cancelRequest];[_searchTimer invalidate];_searchTimer=nil;[_searcher cancel];[_global reset];[_globalQuery release];_globalQuery=nil;[_pins cancel];_pinsWanted=YES;for(UIViewController*c in _nav.viewControllers)if([c isKindOfClass:CGXChatConversationController.class])[(id)c prepareForBackground];[self renderDrawer];}
- (void)invalidateConversationFeatureContext{[_pins cancel];[_pins reset];_pinsWanted=YES;for(UIViewController*c in _nav.viewControllers)if([c isKindOfClass:CGXChatConversationController.class])[(id)c invalidateConversationInteractions];}
- (BOOL)setDictationLimitMS:(NSUInteger)ms{return[_conversation setDictationLimitMS:ms];}
- (NSDictionary*)diagnostics{
 UIViewController*top=_nav.topViewController;NSString*screen=[self wantsWelcome]?@"welcome":_reveal.drawerOpen?@"history":[top isKindOfClass:CGXMessageTextController.class]?@"message_text":[top isKindOfClass:CGXChatConversationController.class]?@"conversation":[top isKindOfClass:CGXChatSessionController.class]?@"session":NSStringFromClass(top.class)?:@"none";
 return @{@"screen":screen,@"historyCount":@(_history.items.count),@"historyLoaded":@(_history.loaded),@"historyBusy":@(_busy),@"authenticated":@([_summary[@"authenticated"]boolValue]),@"search8":@{@"loaded":@(_searcher.loaded),@"items":@(_searcher.items.count),@"busy":@(_searcher.busy),@"more":@(_searcher.nextToken!=nil)},@"conversation":_conversation?[_conversation diagnostics]:@{},@"sharePresentation":CGXSharePresentationDiagnostics(),@"presented":NSStringFromClass(self.presentedViewController.class)?:@""};
}
#ifdef CGX_PERF_PROBE
// Performance probe hooks (CGXChatPerfProbe.h), only in CGX_PERF_PROBE builds.
- (UIScrollView*)perfDrawerTable{return _drawer.tableView;}
- (UIScrollView*)perfConversationTable{return[_conversation perfTable];}
- (void)perfSetDrawerOpen:(BOOL)open{[_reveal setDrawerOpen:open animated:NO];}
- (double)perfRenderDrawerMs{CFAbsoluteTime t=CFAbsoluteTimeGetCurrent();[self renderDrawer];[_drawer.tableView layoutIfNeeded];return(CFAbsoluteTimeGetCurrent()-t)*1000;}
- (void)perfSetSyntheticHistory:(NSUInteger)count{
 [_perfHistory release];_perfHistory=nil;
 if(count){NSMutableArray*a=[NSMutableArray array];NSArray*words=@[@"Trip plan",@"Python script for CSV",@"Why is the sky blue",@"Recipe: borscht",@"Objective-C memory management question",@"Translate a letter",@"iOS 6 table view tuning",@"Gift ideas",@"Explain quantum tunnelling simply",@"Weekly workout"];
  double now=[[NSDate date]timeIntervalSince1970];for(NSUInteger i=0;i<count;i++)[a addObject:@{@"id":[NSString stringWithFormat:@"00000000-0000-4000-8000-%012lu",(unsigned long)i],@"title":[NSString stringWithFormat:@"%@ %lu",words[i%words.count],(unsigned long)i],@"updatedAt":@(now-i*3600*7),@"currentNode":@"node"}];
  _perfHistory=[a copy];}
 [self renderDrawer];
}
- (NSDictionary*)perfOpenSynthetic:(NSUInteger)count{
 // Local only, never sent or read: a long conversation with the kinds of content answers have.
 count=MIN((NSUInteger)1000,MAX((NSUInteger)2,count));NSString*cid=@"00000000-0000-4000-8000-00000000c0de";NSMutableArray*m=[NSMutableArray array];
 NSArray*answers=@[@"## Heading\n\nA paragraph with **bold**, *italic*, `code` and a [link](https://example.com/a). It goes on for a while so that it wraps over several lines on the narrow iPhone 5 screen, like most real answers do.\n\n- first item\n- second item with enough words to wrap the line on a phone\n- third item\n\nA closing paragraph that sums up the answer in two sentences. Nothing more to add here.",
  @"A short one-line answer.",
  @"Here is an example:\n\n```swift\nfunc hello(name: String) -> String {\n    // greet the caller\n    return \"Hello, \\(name)\"\n}\nlet x = hello(name: \"iPhone\")\nprint(x)\n```\n\nThe code above is an example.\n\n1. One\n2. Two\n3. Three\n10. Ten",
  @"| City | Time | Cost |\n|---|---|---|\n| Kazan | 2 h | 30 |\n| Moscow | 1 h | 45 |\n| Sochi | 3 h | 60 |\n\n> A quote to check, long enough to wrap onto a second line.\n\nOne more paragraph, long enough to take several lines on an iPhone 5 screen at the normal text size.\n\n---\n\n### Notes\n\n- **Bold point**: explanation that wraps to two lines on the phone\n- *Italic point*: another explanation",
  @"Long answer.\n\nLorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat. Duis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur.\n\nExcepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum. Sed ut perspiciatis unde omnis iste natus error sit voluptatem accusantium doloremque laudantium, totam rem aperiam, eaque ipsa quae ab illo inventore veritatis et quasi architecto beatae vitae dicta sunt explicabo.\n\n## Part two\n\nNemo enim ipsam voluptatem quia voluptas sit aspernatur aut odit aut fugit, sed quia consequuntur magni dolores eos qui ratione voluptatem sequi nesciunt. Neque porro quisquam est, qui dolorem ipsum quia dolor sit amet, consectetur, adipisci velit.\n\n- one\n- two\n- three\n\nAt vero eos et accusamus et iusto odio dignissimos ducimus qui blanditiis praesentium voluptatum deleniti atque corrupti quos dolores et quas molestias excepturi sint occaecati cupiditate non provident."];
 NSArray*questions=@[@"Question %lu: how does this work?",@"Can you explain number %lu in more detail, with an example and a short summary at the end?",@"%lu"];
 for(NSUInteger i=0;i<count;i++){BOOL user=i%2==0;[m addObject:@{@"id":[NSString stringWithFormat:@"perf-%lu",(unsigned long)i],@"role":user?@"user":@"assistant",@"text":user?[NSString stringWithFormat:questions[(i/2)%questions.count],(unsigned long)i/2]:answers[(i/2)%answers.count]}];}
 CGXChatConversationController*c=[self makeConversation:cid];c.conversationTitle=@"Long chat (synthetic)";
 if(![c perfInject:@{@"id":cid,@"currentNode":@"perf-node",@"messages":m}])return @{@"ok":@NO,@"error":@"inject"};
 [self setFront:c];[c.view layoutIfNeeded];[[c perfTable]layoutIfNeeded];return @{@"ok":@YES,@"messages":@(count)};
}
- (NSDictionary*)perfInfo{NSMutableDictionary*d=[NSMutableDictionary dictionaryWithDictionary:[_conversation perfInfo]?:@{}];d[@"drawerOpen"]=@(_reveal.drawerOpen);d[@"historyItems"]=@((_perfHistory?:_history.items).count);d[@"syntheticHistory"]=@(_perfHistory!=nil);return d;}
- (void)perfShowAllEarlier{[_conversation perfShowAllEarlier];}
- (BOOL)perfStreamText:(NSString*)text phase:(int)phase{if(!_conversation)return NO;[_conversation perfStreamText:text phase:phase];return YES;}
#endif
#ifdef CGX_CHAT_ACCEPTANCE
static NSDictionary*objc_fakeSaved;
- (NSDictionary*)acceptanceAction:(NSString*)action value:(id)value{
 // UI-only logout rehearsal: no auth.logout, the real session stays; ui_restore_session puts the real summary back.
 if([action isEqual:@"ui_fake_signout"]){static NSDictionary*saved;[saved release];saved=[_summary copy];objc_fakeSaved=saved;[self applySessionSummary:@{@"state":@"signed_out",@"authenticated":@NO}];return @{@"ok":@YES,@"screen":[self diagnostics][@"screen"]};}
 if([action isEqual:@"ui_restore_session"]){if(!objc_fakeSaved)return @{@"ok":@NO};[self applySessionSummary:objc_fakeSaved];return @{@"ok":@YES,@"screen":[self diagnostics][@"screen"]};}
 if([action isEqual:@"ui_reveal"]){[_reveal setDrawerOpen:[value boolValue]animated:NO];return @{@"ok":@YES};}
 if([action isEqual:@"ui_account"]){[self drawerDidTapAccount:_drawer];return @{@"ok":@YES};}
 if([action isEqual:@"ui_pop"]){[_nav popToRootViewControllerAnimated:NO];[_conversation dismissViewControllerAnimated:NO completion:nil];[self dismissViewControllerAnimated:NO completion:nil];return @{@"ok":@YES};}

 if([action isEqual:@"ui_dark"]){CGXChatSetAppearance([value boolValue]);return @{@"ok":@YES};}
 if([action isEqual:@"ui_text_size"]&&[value isKindOfClass:NSNumber.class]){CGXChatSetTextSize([value intValue]);return @{@"ok":@YES};}
 if([action isEqual:@"ui_push"]&&[value isKindOfClass:NSString.class]){
  UIViewController*c=nil;if([value isEqual:@"text_size"])c=CGXChatCreateTextSizeController();
  if(!c)return @{@"ok":@NO};[_nav pushViewController:c animated:NO];return @{@"ok":@YES};}
 if([action isEqual:@"ui_conversation"])return[_conversation acceptanceAction:value];
 // Puts back the conversation that was open before a run (a UUID, as the history row opens it), or a new empty one for null.
 if([action isEqual:@"ui_open_conversation"]){
  if(value==nil||value==(id)[NSNull null]){[_nav popToRootViewControllerAnimated:NO];[self newConversation];return @{@"ok":@YES};}
  if(![value isKindOfClass:NSString.class]||![[NSPredicate predicateWithFormat:@"SELF MATCHES %@",@"[A-Fa-f0-9]{8}(-[A-Fa-f0-9]{4}){3}-[A-Fa-f0-9]{12}"]evaluateWithObject:value])return @{@"ok":@NO,@"error":@"bad_identifier"};
  return @{@"ok":@([self openConversationIdentifier:value])};}
 if([action isEqual:@"ui_perf_open"]&&[value isKindOfClass:NSNumber.class]){
  // Synthetic long conversation for the performance check: local only, never sent or read.
  NSUInteger count=MIN((NSUInteger)1000,[value unsignedIntegerValue]);NSString*cid=@"00000000-0000-4000-8000-00000000c0de";NSMutableArray*m=[NSMutableArray array];
  NSArray*answers=@[@"## Heading\n\nA paragraph with **bold**, *italic*, `code` and a [link](https://example.com/a).\n\n- first item\n- second item with enough words to wrap the line\n- third",
   @"A short one-line answer.",
   @"```swift\nfunc hello(name: String) -> String {\n    return \"Hello, \\(name)\"\n}\n```\n\nThe code above is an example.\n\n1. One\n2. Two\n3. Three\n10. Ten",
   @"| City | Time |\n|---|---|\n| Kazan | 2 h |\n| Moscow | 1 h |\n\n> A quote to check.\n\nOne more paragraph, long enough to take several lines on an iPhone 5 screen at the normal size."];
  for(NSUInteger i=0;i<count;i++){BOOL user=i%2==0;[m addObject:@{@"id":[NSString stringWithFormat:@"perf-%lu",(unsigned long)i],@"role":user?@"user":@"assistant",@"text":user?[NSString stringWithFormat:@"Question %lu: how does this work?",(unsigned long)i/2]:answers[(i/2)%answers.count]}];}
  CGXChatConversationController*c=[self makeConversation:cid];c.conversationTitle=@"Long chat (synthetic)";
  if(![c acceptanceInject:@{@"id":cid,@"currentNode":@"perf-node",@"messages":m}])return @{@"ok":@NO,@"error":@"inject"};
  [self setFront:c];return @{@"ok":@YES,@"messages":@(count)};}
 return @{@"ok":@NO,@"error":@"unknown_ui_action"};
}
#endif
- (void)dealloc{
 [_startupWarning release];
#ifdef CGX_PERF_PROBE
 [_perfHistory release];
#endif
 if(CGXChatCatalog()==_catalog)CGXSetChatCatalog(nil);[NSNotificationCenter.defaultCenter removeObserver:self];[NSObject cancelPreviousPerformRequestsWithTarget:self];[self cancelRequest];[_searchTimer invalidate];_searchTimer=nil;_searcher.delegate=nil;_global.delegate=nil;[_global cancel];_drawer.delegate=nil;_welcome.chatDelegate=nil;_conversation.host=nil;
 _updates.host=nil;[_updates release];
 [_core release];[_history release];[_summary release];[_profile release];[_global release];[_globalQuery release];[_reveal release];[_nav release];[_masterNav release];[_drawer release];[_conversation release];[_welcomeNav release];[_welcome release];[_account release];[_launch release];[_notice release];[_search release];[_historyLoaded release];[_catalog release];[_searcher release];[_signInNotice release];_pins.delegate=nil;[_pins cancel];[_pins release];[_pendingRoute release];[_foldItems release];[_foldTitles release];[super dealloc];
}
@end
