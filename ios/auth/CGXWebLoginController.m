#import "../chat/CGXIncident.h"
#import "../localization/CGXLocalization.h"
#import "CGXWebLoginController.h"
#import "CGXAuthEngine.h"
#import "CGXBannerView.h"
#import "CGXTheme.h"
#import <Security/Security.h>

static NSString *Nonce(void){
    unsigned char b[16];if(SecRandomCopyBytes(kSecRandomDefault,sizeof(b),b)!=errSecSuccess)return nil;
    NSMutableString *s=[NSMutableString string];for(unsigned i=0;i<sizeof(b);i++)[s appendFormat:@"%02x",b[i]];memset(b,0,sizeof(b));return s;
}
// iOS 6.1.4: a multi-line UILabel given plain text can drop the word at a line
// break; the attributed string with the same font lays out correctly.
static void CGXLoginSetMessage(UILabel *label,NSString *text){
    NSMutableParagraphStyle *ps=[[[NSMutableParagraphStyle alloc]init]autorelease];ps.alignment=label.textAlignment;ps.lineBreakMode=NSLineBreakByWordWrapping;
    label.attributedText=[[[NSAttributedString alloc]initWithString:text?:@"" attributes:@{NSFontAttributeName:label.font,NSForegroundColorAttributeName:label.textColor?:[UIColor blackColor],NSParagraphStyleAttributeName:ps}]autorelease];
}
@interface CGXWebLoginController () {
    CGXBannerView *_waitBanner;
    BOOL _started;
}
@end
@implementation CGXWebLoginController
@synthesize delegate=_delegate;
- (id)initWithSession:(CGXWebSession *)session generation:(NSUInteger)generation {
    if((self=[super init])){_session=[session retain];_generation=generation;_nonce=[Nonce()copy];self.title=CGXL(@"ChatGPT login");}return self;
}
- (void)loadView {
    self.view=[[[UIView alloc]initWithFrame:[UIScreen mainScreen].applicationFrame]autorelease];self.view.backgroundColor=[UIColor whiteColor];
    _web=[[UIWebView alloc]initWithFrame:self.view.bounds];_web.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;_web.delegate=self;[self.view addSubview:_web];
    _cover=[[UIView alloc]initWithFrame:self.view.bounds];_cover.autoresizingMask=_web.autoresizingMask;_cover.backgroundColor=[UIColor whiteColor];[self.view addSubview:_cover];
    _spinner=[[UIActivityIndicatorView alloc]initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];[_cover addSubview:_spinner];[_spinner startAnimating];
    _message=[[UILabel alloc]initWithFrame:CGRectZero];_message.textAlignment=NSTextAlignmentCenter;_message.numberOfLines=0;_message.font=[UIFont systemFontOfSize:16];CGXLoginSetMessage(_message,CGXL(@"Opening the secure login page…"));[_cover addSubview:_message];
    _retry=[[UIButton buttonWithType:UIButtonTypeRoundedRect]retain];[_retry setTitle:CGXL(@"Retry")forState:UIControlStateNormal];[_retry addTarget:self action:@selector(retry)forControlEvents:UIControlEventTouchUpInside];_retry.hidden=YES;[_cover addSubview:_retry];
    _waitBanner=[[CGXBannerView alloc]initWithKind:CGXBannerBusy text:CGXL(@"The sign-in page may take a minute or more to load. Please wait.") actionTitle:nil];
    _waitBanner.userInteractionEnabled=NO;
    [self.view addSubview:_waitBanner];
    self.navigationItem.leftBarButtonItem=[[[UIBarButtonItem alloc]initWithTitle:CGXL(@"Cancel")style:UIBarButtonItemStylePlain target:self action:@selector(cancel)]autorelease];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds=self.view.bounds;
    _web.frame=bounds;
    _cover.frame=bounds;
    CGFloat width=CGRectGetWidth(bounds),height=CGRectGetHeight(bounds);
    CGFloat bw=MIN(width,540),bh=[_waitBanner heightForWidth:bw];
    _waitBanner.frame=CGRectMake(floor((width-bw)/2),0,bw,bh);
    CGFloat mw=MAX(1,MIN(width-40,460));
    CGFloat mh=ceil(CGXMeasureText(_message.text,_message.font,mw).height)+4;
    CGFloat top=_waitBanner.hidden?0:bh;
    CGFloat controls=_retry.hidden?36:58;
    CGFloat y=MAX(top+8,floor((height+top-mh-controls)/2));
    _spinner.center=CGPointMake(floor(width/2),y+10);
    if(_retry.hidden)y+=36;
    _message.frame=CGRectMake(floor((width-mw)/2),y,mw,mh);
    _retry.frame=CGRectMake(floor((width-190)/2),y+mh+14,190,44);
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    CGXIncidentSetPhase(CGXPhaseApp);
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    CGXIncidentSetPhase(CGXPhaseLogin);
    if(_started||_stopped)return;
    _started=YES;
    [self startLogin];
}
- (void)startLogin {
    if(![CGXAuthEngine()[@"modernWebKit"]boolValue]){[self showError:CGXL(@"Login requires Web Port to be enabled. Restart ChatGPT X after enabling it.")];return;}
    if(!_nonce){[self showError:CGXL(@"Could not start login. Try again.")];return;}
    if(!_timer)_timer=[[NSTimer scheduledTimerWithTimeInterval:.5 target:self selector:@selector(tick:)userInfo:nil repeats:YES]retain];
    [self loadLogin];
}
- (void)hideWaitBanner {
    _waitBanner.hidden=YES;
    [self.view setNeedsLayout];
}
- (void)loadLogin {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideWaitBanner) object:nil];
    _waitBanner.hidden=NO;
    [self.view setNeedsLayout];
    [self performSelector:@selector(hideWaitBanner) withObject:nil afterDelay:10];
    _waitingForContent=YES;
    _contentChecks=0;
    _submitted=NO;_completionRequested=NO;_onChatGPT=NO;_cover.hidden=NO;_retry.hidden=YES;[_spinner startAnimating];CGXLoginSetMessage(_message,CGXL(@"Opening the login page…"));
    [_lastAttempt release];_lastAttempt=nil;[_probeStarted release];_probeStarted=nil;
    [_web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"https://chatgpt.com/auth/login"]cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:60]];
}
- (void)showError:(NSString *)message {[self hideWaitBanner];_cover.hidden=NO;CGXLoginSetMessage(_message,message);_retry.hidden=NO;[_spinner stopAnimating];}
- (void)retry {
    if(_stopped)return;
    _generation=[_session beginSignIn];[_nonce release];_nonce=[Nonce()copy];
    if(!_nonce){[self showError:CGXL(@"Could not start login.")];return;}[self loadLogin];
}
- (void)cancel {[_delegate loginControllerCancelled:self];}
- (NSString *)literalNonce {
    NSData *data=[NSJSONSerialization dataWithJSONObject:@[_nonce]options:0 error:NULL];return [[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding]autorelease];
}
- (void)tick:(NSTimer *)timer {
    (void)timer;
    if (_stopped || _submitted || !_retry.hidden || ![_session.phase isEqual:@"signing_in"]) return;
    if (_waitingForContent && !_completionRequested) {
        // A completed document can still be an empty shell. Only return a
        // boolean from the page. Never read form values or retry a request.
        if (++_contentChecks > 90) {
            // Never block interaction indefinitely on an unfamiliar page.
            _waitingForContent=NO;
            _cover.hidden=YES;
            return;
        }
        NSString *visible = [_web stringByEvaluatingJavaScriptFromString:
            @"(function(){if(!document.body||location.protocol!=='https:')return 'no';"
             "var a=document.querySelectorAll('input,button,a,iframe,svg,img,canvas,p,h1,h2,[role=button],[role=progressbar]');"
             "for(var i=0;i<a.length&&i<80;i++){var r=a[i].getBoundingClientRect();"
             "if(r.width>3&&r.height>3&&r.bottom>0&&r.top<innerHeight&&getComputedStyle(a[i]).visibility!=='hidden')return 'yes';}"
             "return 'no';})()"];
        if ([visible isEqual:@"yes"]) {
            _waitingForContent=NO;
            _cover.hidden=YES;
            [self hideWaitBanner];
        }
        return;
    }
    if (!_onChatGPT || !_completionRequested) return;
    NSString *origin=[_web stringByEvaluatingJavaScriptFromString:@"(function(){return window===window.top&&location.protocol==='https:'&&location.hostname==='chatgpt.com'&&(!location.port||location.port==='443')?'own':'other';})()"];
    if(![origin isEqual:@"own"])return;
    NSString *literal=[self literalNonce];
    NSString *read=[NSString stringWithFormat:@"(function(n){if(window!==window.top||location.protocol!=='https:'||location.hostname!=='chatgpt.com'||(location.port&&location.port!=='443'))return '';var r=window.__CGXNativeAuth;return r&&r.nonce===n?JSON.stringify(r):'';})((%@)[0])",literal];
    NSString *raw=[_web stringByEvaluatingJavaScriptFromString:read];
    id result=raw.length&&raw.length<=32768?[NSJSONSerialization JSONObjectWithData:[raw dataUsingEncoding:NSUTF8StringEncoding]options:0 error:NULL]:nil;
    if([result isKindOfClass:NSDictionary.class]&&[result[@"nonce"]isEqual:_nonce]){
        _webStatus=[result[@"status"]isKindOfClass:NSNumber.class]?[result[@"status"]integerValue]:0;
        if([result[@"state"]isEqual:@"available"]){
            NSDictionary *credential=result[@"credential"];[_web stringByEvaluatingJavaScriptFromString:@"window.__CGXNativeAuth=null;"];
            _cover.hidden=NO;_retry.hidden=YES;[_spinner startAnimating];[self hideWaitBanner];CGXLoginSetMessage(_message,CGXL(@"Saving login…"));_submitted=YES;
            if(![_session acceptWebCredential:credential generation:_generation])[self showError:CGXL(@"Could not verify the session. Log in again.")];return;
        }
        if(![result[@"state"]isEqual:@"pending"]){[self showError:CGXL(@"Could not retrieve the session. Check your connection and log in again.")];return;}
    }
    if(_lastAttempt){if(_probeStarted&&-_probeStarted.timeIntervalSinceNow>20)[self showError:CGXL(@"The service did not respond. Check your connection and log in again.")];return;}
    NSString *source=[NSString stringWithContentsOfFile:[[NSBundle mainBundle]pathForResource:@"web-session-probe"ofType:@"js"]encoding:NSUTF8StringEncoding error:NULL];
    if(!source){[self showError:CGXL(@"Could not open login.")];return;}
    NSString *started=[_web stringByEvaluatingJavaScriptFromString:[NSString stringWithFormat:@"%@( (%@)[0] )",source,literal]];
    if([started isEqual:@"started"]){_lastAttempt=[NSDate new];_probeStarted=[NSDate new];}
}
- (void)sessionChanged {
    if([_session.phase isEqual:@"recovery"]||[_session.phase isEqual:@"reauthentication_required"]){
        NSString *issue=_session.issue;
        [self showError:[issue hasPrefix:@"storage_"]?CGXL(@"Could not save your login on this iPhone. Try again."):[issue isEqual:@"invalid_session"]?CGXL(@"The session failed validation. Log in again."):CGXL(@"Could not verify login. Check your connection and try again.")];
    }
}
- (BOOL)webView:(UIWebView *)web shouldStartLoadWithRequest:(NSURLRequest *)r navigationType:(UIWebViewNavigationType)type {
    (void)web;(void)type;NSURL *u=r.URL;NSString *scheme=u.scheme.lowercaseString;
    if(![@[@"https",@"about",@"data",@"blob"]containsObject:scheme])return NO;
    BOOL main=!r.mainDocumentURL||[u isEqual:r.mainDocumentURL];
    NSString *h=u.host.lowercaseString;BOOL chat=[h isEqual:@"chatgpt.com"];
    if([h isEqual:@"accounts.google.com"])_googleSeen=YES;
    if(main){_documentCount++;_onChatGPT=chat;if([_delegate respondsToSelector:@selector(loginController:didNavigateToURL:loading:)])[_delegate loginController:self didNavigateToURL:u loading:YES];}
    BOOL completing=main&&chat&&([u.path isEqual:@"/"]||[u.path hasPrefix:@"/c/"]||[u.path hasPrefix:@"/api/auth/callback"]||[u.path hasPrefix:@"/auth/callback"]);
    // A frame cannot finish top-level login. Returning to the sign-in
    // document must not inherit a stale completion from a redirect.
    if(main)_completionRequested=completing;
    if(completing){[self hideWaitBanner];_cover.hidden=NO;_retry.hidden=YES;[_spinner startAnimating];CGXLoginSetMessage(_message,CGXL(@"Finishing login…"));}
    else if(main && !chat && !_waitingForContent)_cover.hidden=YES;
    return YES;
}
- (void)webViewDidFinishLoad:(UIWebView *)web {
    if(_stopped||web.loading)return;
    [self hideWaitBanner];
    if([_delegate respondsToSelector:@selector(loginController:didNavigateToURL:loading:)])[_delegate loginController:self didNavigateToURL:web.request.URL loading:NO];
    NSString *state=[web stringByEvaluatingJavaScriptFromString:@"(function(){if(location.protocol!=='https:')return 'other';if(location.hostname!=='chatgpt.com')return 'provider';return location.pathname==='/auth/login'?'login':'chat';})()"];
    _onChatGPT=[state isEqual:@"login"]||[state isEqual:@"chat"];
    _completionRequested=[state isEqual:@"chat"];
    if([state isEqual:@"provider"]||[state isEqual:@"login"])_cover.hidden=!_waitingForContent;
    else if(_completionRequested){_cover.hidden=NO;CGXLoginSetMessage(_message,CGXL(@"Finishing login…"));}
}
- (void)webView:(UIWebView *)web didFailLoadWithError:(NSError *)error {(void)web;if(!_stopped&&[_delegate respondsToSelector:@selector(loginController:didNavigateToURL:loading:)])[_delegate loginController:self didNavigateToURL:web.request.URL loading:NO];if(error.code!=NSURLErrorCancelled&&!_stopped)[self showError:CGXL(@"The login page could not load. Check your connection and try again.")];}
- (NSDictionary *)diagnostics {return @{@"googleNavigationSeen":@(_googleSeen),@"webSessionStatus":@(_webStatus),@"webCredentialSubmitted":@(_submitted),@"documents":@(_documentCount)};}
- (void)stop {[NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideWaitBanner) object:nil];if(_onChatGPT)[_web stringByEvaluatingJavaScriptFromString:@"(function(){if(window===window.top&&location.protocol==='https:'&&location.hostname==='chatgpt.com'&&window.__CGXSessionAbort)window.__CGXSessionAbort.abort();})()"];_stopped=YES;[_timer invalidate];_web.delegate=nil;[_web stopLoading];if(_onChatGPT)[_web stringByEvaluatingJavaScriptFromString:@"if(location.protocol==='https:'&&location.hostname==='chatgpt.com')window.__CGXNativeAuth=null;"];}
- (void)dealloc {[self stop];[_timer release];[_waitBanner release];[_web release];[_cover release];[_message release];[_retry release];[_spinner release];[_nonce release];[_probeStarted release];[_lastAttempt release];[_session release];[super dealloc];}
@end
