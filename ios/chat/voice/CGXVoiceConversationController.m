#import "CGXVoiceConversationController.h"
#import "../../localization/CGXLocalization.h"
#import "../CGXChatUIState.h"
#import "../CGXChatScreens.h"
#import "../../voice/CGXVoiceLevels.h"
NSString *const CGXVoiceAccountDidChangeNotification = @"CGXVoiceAccountDidChange";

@interface CGXAPICore(CGXVoiceAvailability)
- (BOOL)cgx_voiceConversationAvailable;
@end
@implementation CGXAPICore(CGXVoiceAvailability)
- (BOOL)cgx_voiceConversationAvailable{return[@[@"local_composition",@"native_realtime"]containsObject:_operations[@"voice.start"][@"transport"]];}
@end
BOOL CGXVoiceConversationAvailable(CGXAPICore*core){return[core cgx_voiceConversationAvailable];}
@interface CGXVoiceConversationController(){CGXAPICore*_core;NSString*_session;NSDictionary*_snapshot;NSTimer*_poll,*_meter;NSUInteger _lines;BOOL _closing,_polling;CFAbsoluteTime _pollStarted;id<CGXVoiceConversationHost>_host;}
@end
@implementation CGXVoiceConversationController
@synthesize host=_host;
- (id)initWithCore:(CGXAPICore*)core{if((self=[super init])){_core=[core retain];self.delegate=self;self.showsMuteControls=YES;self.showsTranscriptToggle=YES;self.showsSettings=NO;[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(ownerChanged:)name:CGXVoiceAccountDidChangeNotification object:nil];}return self;}
// Each poll returns the whole snapshot with the transcript so far. Comparing the
// scalars and the transcript's length and last line is enough to see that nothing
// changed (lines only ever append), without a deep compare of every line.
static BOOL CGXVoiceSameSnapshot(NSDictionary*a,NSDictionary*b){
 if(a==b)return YES;if(!a||!b||a.count!=b.count)return NO;
 for(id k in b){id x=a[k],y=b[k];if(x==y)continue;
  if([k isEqual:@"transcript"]&&[x isKindOfClass:NSArray.class]&&[y isKindOfClass:NSArray.class]){NSArray*t=x,*u=y;if(t.count!=u.count||(t.count&&![t.lastObject isEqual:u.lastObject]))return NO;}
  else if(![x isEqual:y])return NO;}
 return YES;
}
- (void)apply:(NSDictionary*)s{
 if(!s||CGXVoiceSameSnapshot(_snapshot,s))return;[_snapshot release];_snapshot=[s copy];[self performUpdates:^{[self show:s];}];
}
- (void)show:(NSDictionary*)s{
 NSString*p=s[@"state"];
 self.muted=[s[@"microphoneMuted"]boolValue];self.soundOff=[s[@"outputMuted"]boolValue];
 self.stateText=nil;self.hintText=nil;self.noticeText=nil;
 self.state=[p isEqual:@"listening"]?CGXVoiceListening:[p isEqual:@"sending"]?CGXVoiceSending:[p isEqual:@"thinking"]?CGXVoiceThinking:[p isEqual:@"speaking"]?CGXVoiceSpeaking:[p isEqual:@"failed"]?CGXVoiceError:CGXVoiceReconnecting;
 if([s[@"mode"]isEqual:@"realtime"]&&[p isEqual:@"listening"]&&![s[@"microphoneMuted"]boolValue])self.hintText=CGXL(@"Speak naturally. You can interrupt by speaking.");
 self.interruptAvailable=[p isEqual:@"speaking"];
 if([p isEqual:@"reconnecting"]&&![s[@"issue"]length]){self.stateText=CGXL(@"Connecting…");self.hintText=CGXL(@"Preparing voice conversation…");}
 if([p isEqual:@"ended"]){self.stateText=CGXL(@"Voice ended");self.hintText=[s[@"canResume"]boolValue]?CGXL(@"Tap the orb to resume"):CGXL(@"Voice unavailable");}
 if([p isEqual:@"paused"]){self.stateText=CGXL(@"Voice paused");self.hintText=CGXL(@"Tap the orb to resume");}
 else if([p isEqual:@"reconnecting"]&&[s[@"canResume"]boolValue]){self.hintText=CGXL(@"Tap to reconnect. Your last message will not be sent again.");}
 if([s[@"issue"]length])self.noticeText=CGXChatErrorText(CGXAPIError(s[@"issue"],@"none"));
 if([s[@"uncertain"]boolValue])self.noticeText=CGXL(@"The last result is unconfirmed. Reconnect checks the existing send without sending it again.");
 NSArray*transcript=s[@"transcript"];for(;_lines<transcript.count;_lines++){NSDictionary*l=transcript[_lines];[self appendTranscriptLine:l[@"text"]speaker:[l[@"role"]isEqual:@"user"]?CGXL(@"You"):@"ChatGPT"];}
}
- (void)call:(NSString*)op parameters:(NSDictionary*)p{
 if(_closing)return;BOOL poll=[op isEqual:@"voice.state"];[_core perform:op parameters:p event:nil completion:^(NSDictionary*r,NSError*e){if(poll)_polling=NO;if(_closing)return;if(e){[self performUpdates:^{if([e.userInfo[@"code"]isEqual:@"stale_context"]){[_session release];_session=nil;[_snapshot release];_snapshot=nil;_lines=0;[self clearTranscript];}self.state=CGXVoiceError;self.stateText=CGXL(@"Voice unavailable");self.noticeText=CGXChatErrorText(e);}];}else{if(!_session)_session=[r[@"sessionId"]copy];[self apply:r];}}];
}
// One poll at a time (a slow reply must not stack requests up to the core's limit);
// one that never answers stops blocking after 5 s.
- (void)tick:(NSTimer*)timer{(void)timer;if(!_session||(_polling&&CFAbsoluteTimeGetCurrent()-_pollStarted<5))return;_polling=YES;_pollStarted=CFAbsoluteTimeGetCurrent();[self call:@"voice.state"parameters:@{@"sessionId":_session}];}
// The orb follows the loudness of the microphone while listening and of the answer
// while speaking; with no audio running (another transport) it keeps its fixed pulse.
// -setLevel: drops changes too small to see. Off screen there is nothing to move.
- (void)meter:(NSTimer*)timer{(void)timer;if(!self.isViewLoaded||!self.view.window)return;float mic=0,out=0;if(!CGXVoiceAudioLevels(&mic,&out)){self.level=-1;return;}self.level=self.state==CGXVoiceListening?mic:self.state==CGXVoiceSpeaking?out:0;}
- (void)stopMeter{[_meter invalidate];[_meter release];_meter=nil;self.level=-1;}
- (void)beginInConversation:(NSString*)conversation model:(NSString*)model effort:(NSString*)effort{
 _closing=NO;_polling=NO;self.view.accessibilityIdentifier=@"chat.voice";self.state=CGXVoiceReconnecting;
 if(_session&&[_snapshot[@"canResume"]boolValue])[self call:@"voice.resume"parameters:@{@"sessionId":_session,@"operationId":CGXChatUUID()}];
 else{[_session release];_session=nil;[_snapshot release];_snapshot=nil;_lines=0;[self clearTranscript];[self call:@"voice.start"parameters:@{@"operationId":CGXChatUUID(),@"conversationId":conversation?:(id)NSNull.null,@"voiceId":NSNull.null,@"modelId":model?:@"web-current",@"thinkingEffort":effort?:(id)NSNull.null}];}
 // The poll waits while a finger scrolls the transcript (default mode): it only
 // refreshes labels and text, the call itself runs in the runtime. The meter keeps
 // common modes so the orb still follows the voice during the scroll.
 [_poll invalidate];[_poll release];_poll=[[NSTimer timerWithTimeInterval:.35 target:self selector:@selector(tick:)userInfo:nil repeats:YES]retain];[NSRunLoop.mainRunLoop addTimer:_poll forMode:NSDefaultRunLoopMode];
 [self stopMeter];_meter=[[NSTimer timerWithTimeInterval:1.0/30 target:self selector:@selector(meter:)userInfo:nil repeats:YES]retain];[NSRunLoop.mainRunLoop addTimer:_meter forMode:NSRunLoopCommonModes];
}
- (void)voiceDidTapOrb:(CGXVoiceViewController*)voice{
 (void)voice;if(!_session)return;NSString*op=[_snapshot[@"state"]isEqual:@"listening"]?@"voice.submit":[_snapshot[@"state"]isEqual:@"speaking"]?@"voice.interrupt":[_snapshot[@"canResume"]boolValue]?@"voice.resume":nil;
 if(op){NSMutableDictionary*p=[NSMutableDictionary dictionaryWithObject:_session forKey:@"sessionId"];if([op isEqual:@"voice.resume"])p[@"operationId"]=CGXChatUUID();[self call:op parameters:p];}
}
- (void)voice:(CGXVoiceViewController*)voice didChangeMuted:(BOOL)muted{(void)voice;if(_session)[self call:@"voice.mute"parameters:@{@"sessionId":_session,@"microphoneMuted":muted?@YES:@NO,@"outputMuted":self.soundOff?@YES:@NO}];}
- (void)voice:(CGXVoiceViewController*)voice didChangeSoundOff:(BOOL)off{(void)voice;if(_session)[self call:@"voice.mute"parameters:@{@"sessionId":_session,@"microphoneMuted":self.muted?@YES:@NO,@"outputMuted":off?@YES:@NO}];}
- (void)voiceDidEnd:(CGXVoiceViewController*)voice{
 (void)voice;if(_session)[self call:@"voice.end"parameters:@{@"sessionId":_session}];[_poll invalidate];[_poll release];_poll=nil;[self stopMeter];_closing=YES;
 NSString*cid=[_snapshot[@"conversationId"]isKindOfClass:NSString.class]?_snapshot[@"conversationId"]:nil;[_host voiceConversation:self endedInConversation:cid];
}
- (void)ownerChanged:(NSNotification*)note{(void)note;[self invalidate];}
- (void)invalidate{if(_session)[_core perform:@"voice.end"parameters:@{@"sessionId":_session}event:nil completion:^(NSDictionary*r,NSError*e){(void)r;(void)e;}];_closing=YES;[_poll invalidate];[_poll release];_poll=nil;[self stopMeter];[_session release];_session=nil;[_snapshot release];_snapshot=nil;_lines=0;[self performUpdates:^{[self clearTranscript];self.state=CGXVoiceError;self.noticeText=CGXL(@"Voice ended because the account changed.");}];}
- (NSDictionary*)diagnostics{return@{@"open":_closing?@NO:@YES,@"state":_snapshot[@"state"]?:@"idle",@"lines":@(_lines),@"muted":self.muted?@YES:@NO,@"soundOff":self.soundOff?@YES:@NO};}
- (void)dealloc{[NSNotificationCenter.defaultCenter removeObserver:self];_host=nil;[self invalidate];self.delegate=nil;[_core release];[super dealloc];}
@end
