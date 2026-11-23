#import "../../localization/CGXLocalization.h"
#import <UIKit/UIKit.h>
#import "../../chat/CGXChatCoordinator.h"
#import "../../chat/CGXChatScreens.h"
#import "../../api/attachments/CGXAttachmentPolicy.h"
#import "CGXTheme.h"
#import "CGXFormViewController.h"
#import "../../webport/CGXWebPortBootstrap.h"
#import "../../ui/conversation-interactions/CGXConversationInteractions.h"
#import "../../api/media/CGXLocalMediaDevice.h"
#ifdef CGX_PERF_PROBE
#import "../../chat/CGXChatPerfProbe.h"
#endif
#ifdef CGX_ENGINE_COMPARISON
#import "../../yozora/CGXEngineComparison.h"
#endif
#ifdef CGX_CHAT_ACCEPTANCE
void CGXChatAcceptanceStart(UIWindow*,CGXChatCoordinator*);
#endif
// UIResponder: the end of the responder chain, so lock-screen/headset play-pause reaches -remoteControlReceivedWithEvent:.
@interface ChatGPTXApp:UIResponder<UIApplicationDelegate>{UIWindow*_window;UIView*_privacy;CGXChatCoordinator*_coordinator;}
@property(nonatomic,retain)UIWindow*window;
@end
@implementation ChatGPTXApp
@synthesize window=_window;
- (BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)options{(void)app;(void)options;[CGXTheme applyAppearance];CGXChatApplySavedLook();_window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];if(![CGXWebPortDiagnostics()[@"ready"]boolValue]){CGXFormViewController*failure=[[[CGXFormViewController alloc]init]autorelease];failure.title=@"ChatGPT X";failure.sections=@[[CGXFormSection sectionWithTitle:nil rows:@[[CGXFormRow rowWithKind:CGXFormRowNote title:CGXL(@"Could not open ChatGPT X. Restart the app.")]]]];_window.rootViewController=[[[UINavigationController alloc]initWithRootViewController:failure]autorelease];[_window makeKeyAndVisible];return YES;}NSError*error=nil;_coordinator=[[CGXChatCoordinator alloc]initWithWindow:_window error:&error];if(!_coordinator){UIViewController*vc=[[[UIViewController alloc]init]autorelease];vc.view.backgroundColor=UIColor.whiteColor;UILabel*label=[[[UILabel alloc]initWithFrame:CGRectMake(20,80,280,180)]autorelease];label.numberOfLines=0;label.text=CGXL(@"Could not open ChatGPT X. Restart the app.");[vc.view addSubview:label];_window.rootViewController=vc;}else _window.rootViewController=_coordinator.root;[_window makeKeyAndVisible];
 // Finish UIKit launch before the provider/auth chain restores the existing session.
 // The full legacy API registry can otherwise consume the iOS6 launch watchdog budget.
 [self performSelector:@selector(startCoordinator) withObject:nil afterDelay:0];
#ifdef CGX_PERF_PROBE
 CGXPerfProbeMark(@"didFinishLaunching");
#endif
 return YES;}
- (void)startCoordinator{[_coordinator start];
#ifdef CGX_ENGINE_COMPARISON
 CGXEngineComparisonAppReady(_window);
#endif
#ifdef CGX_PERF_PROBE
 CGXPerfProbeStart(_coordinator);
#endif
#ifdef CGX_CHAT_ACCEPTANCE
 CGXChatAcceptanceStart(_window,_coordinator);
#endif
}
- (BOOL)application:(UIApplication*)app openURL:(NSURL*)url sourceApplication:(NSString*)source annotation:(id)annotation{(void)app;(void)source;(void)annotation;
#ifdef CGX_PERF_PROBE
 if(CGXPerfProbeHandleURL(url))return YES;
#endif
#ifdef CGX_ENGINE_COMPARISON
 if(CGXEngineComparisonURL(url))return YES;
#endif
#ifdef CGX_ENGINE_APP
 NSString *scheme = [NSBundle.mainBundle.bundleIdentifier hasSuffix:@".yozora"] ? @"cgx-app-yozora" : @"cgx-app-webport";
 return [url.absoluteString isEqual:[scheme stringByAppendingString:@"://open"]];
#else
 if(url.isFileURL)return CGXInboxContainsDeliveredFile(url,NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES)[0]);
 /* chatgpt:/openai:/com.openai.chat:/codex: links: routes.resolve after the session is ready; the draft stays, nothing is sent. */
 if(CGXIsChatRoute(url))return url.absoluteString.length<=4096&&!url.user&&!url.password&&!url.port&&[_coordinator openRouteURL:url];if(![url.scheme isEqual:@"chatgptx-auth"]||url.query||url.fragment||url.user||url.password||url.port)return NO;if([url.host isEqual:@"open"])return !url.path.length;if([url.host isEqual:@"conversation"]&&[url.path hasPrefix:@"/"])return[_coordinator openConversationIdentifier:[url.path substringFromIndex:1]];return NO;
#endif
}
- (void)applicationWillResignActive:(UIApplication*)app{(void)app;[_coordinator deactivate];if(!_privacy){_privacy=[[UIView alloc]initWithFrame:_window.bounds];_privacy.backgroundColor=[CGXTheme contentBackgroundColor];[_window addSubview:_privacy];}}
- (void)applicationDidBecomeActive:(UIApplication*)app{(void)app;[_privacy removeFromSuperview];[_privacy release];_privacy=nil;[_coordinator activate];}
- (void)remoteControlReceivedWithEvent:(UIEvent*)event{if(event.type==UIEventTypeRemoteControl)[NSNotificationCenter.defaultCenter postNotificationName:CGXMediaRemoteControlNotification object:nil userInfo:@{@"subtype":@(event.subtype)}];} // read aloud: the playback device acts
- (void)dealloc{[_coordinator deactivate];[_coordinator release];[_privacy release];[_window release];[super dealloc];}
@end
int main(int argc,char**argv){NSAutoreleasePool*p=[NSAutoreleasePool new];CGXWebPortBootstrap([[NSBundle.mainBundle objectForInfoDictionaryKey:@"CGXWebPortProbeRequireBundled"]boolValue]);int result=UIApplicationMain(argc,argv,nil,NSStringFromClass(ChatGPTXApp.class));[p drain];return result;}
