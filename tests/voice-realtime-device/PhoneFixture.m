#import "../../ios/api/voice-realtime/CGXRealtimeVoiceProvider.h"
#import "../../ios/chat/voice/CGXVoiceConversationController.h"

@interface CGXVoiceDeviceFixture : NSObject <CGXAPIProvider, CGXVoiceConversationHost> {
@public
    CGXVoiceConversationController *controller;
    NSString *directory;
    NSString *phase;
    NSUInteger starts, resumes, mutes, interruptions, endings, sequence;
    BOOL microphoneMuted, outputMuted, ended;
}
- (void)setPhase:(NSString *)state;
@end

@implementation CGXVoiceDeviceFixture

- (void)setPhase:(NSString *)state {
    if (phase == state) return;
    [phase release];
    phase = [state copy];
    sequence++;
}

- (id<CGXAPITask>)execute:(NSString *)op parameters:(NSDictionary *)params
                 context:(NSDictionary *)context event:(CGXAPIEvent)event completion:(CGXAPIReply)reply {
    (void)event;
    if (![context[@"key"] isEqual:@"voice-device-fixture"]) {
        reply(nil, CGXAPIError(@"stale_context", @"none"));
        return nil;
    }
    if ([op isEqual:@"voice.start"]) {
        starts++;
        [self setPhase:@"listening"];
    } else if ([op isEqual:@"voice.resume"]) {
        resumes++;
        [self setPhase:@"listening"];
    } else if ([op isEqual:@"voice.mute"]) {
        mutes++;
        microphoneMuted = [params[@"microphoneMuted"] boolValue];
        outputMuted = [params[@"outputMuted"] boolValue];
        sequence++;
    } else if ([op isEqual:@"voice.interrupt"]) {
        interruptions++;
        [self setPhase:@"listening"];
    } else if ([op isEqual:@"voice.end"]) {
        endings++;
        [self setPhase:@"ended"];
    } else if (![op isEqual:@"voice.state"]) {
        reply(nil, CGXAPIError(@"unavailable", @"none"));
        return nil;
    }
    reply(@{@"sessionId":@"synthetic-voice", @"state":phase ?: @"ended",
            @"microphoneMuted":@(microphoneMuted), @"outputMuted":@(outputMuted),
            @"canResume":@([phase isEqual:@"paused"]), @"sequence":@(sequence),
            @"conversationId":NSNull.null, @"issue":@"", @"uncertain":@NO,
            @"transcript":@[], @"mode":@"realtime"}, nil);
    return nil;
}

- (void)voiceConversation:(CGXVoiceConversationController *)voice endedInConversation:(NSString *)conversation {
    (void)voice;
    (void)conversation;
    ended = YES;
}

- (void)dealloc {
    [controller release];
    [directory release];
    [phase release];
    [super dealloc];
}
@end

static CGXVoiceDeviceFixture *fixture;

static UIControl *FindControl(UIView *view, NSString *identifier) {
    if ([view isKindOfClass:UIControl.class] && [view.accessibilityIdentifier isEqual:identifier]) return (UIControl *)view;
    for (UIView *child in view.subviews) {
        UIControl *control = FindControl(child, identifier);
        if (control) return control;
    }
    return nil;
}

UIViewController *CGXVoiceDeviceFixtureOpen(void) {
    if (fixture) return nil;
    CGXVoiceDeviceFixture *created = [[CGXVoiceDeviceFixture alloc] init];
    created->directory = [[NSTemporaryDirectory() stringByAppendingPathComponent:
        [@"voice-fixture-" stringByAppendingString:NSProcessInfo.processInfo.globallyUniqueString]] copy];
    NSDictionary *base = @{@"schemaVersion":@1, @"operations":@[], @"featureMap":@[], @"types":@{}};
    CGXAPICore *core = [[[CGXAPICore alloc] initWithRegistry:CGXRealtimeVoiceRegistry(base)
        provider:created journalDirectory:created->directory error:NULL] autorelease];
    if (!CGXVoiceConversationAvailable(core)) {
        [created release];
        return nil;
    }
    [core setContextKey:@"voice-device-fixture"];
    created->controller = [[CGXVoiceConversationController alloc] initWithCore:core];
    created->controller.host = created;
    fixture = created;
    [created->controller beginInConversation:nil model:@"fixture-model" effort:nil];
    return created->controller;
}

NSDictionary *CGXVoiceDeviceFixtureAction(NSString *action, NSString *value) {
    if (!fixture) return @{@"ok":@NO, @"error":@"fixture_closed"};
    if ([action isEqual:@"voice_fixture_phase"]) {
        if (![@[@"speaking", @"paused"] containsObject:value ?: @""]) return @{@"ok":@NO};
        [fixture setPhase:value];
    } else if ([action isEqual:@"voice_fixture_tap"]) {
        if (![@[@"chat.voice.orb", @"chat.voice.microphone", @"chat.voice.sound", @"chat.voice.end"] containsObject:value ?: @""]) return @{@"ok":@NO};
        UIControl *control = FindControl(fixture->controller.view, value);
        if (!control || control.hidden || !control.enabled) return @{@"ok":@NO};
        [control sendActionsForControlEvents:UIControlEventTouchUpInside];
    } else if (![action isEqual:@"voice_fixture_state"]) return @{@"ok":@NO};
    NSMutableDictionary *labels = [NSMutableDictionary dictionary];
    for (NSString *suffix in @[@"orb", @"microphone", @"sound", @"end"]) {
        UIControl *control = FindControl(fixture->controller.view, [@"chat.voice." stringByAppendingString:suffix]);
        labels[suffix] = @(control.isAccessibilityElement && control.accessibilityLabel.length > 0);
    }
    return @{@"ok":@YES, @"voice":fixture->controller.diagnostics, @"starts":@(fixture->starts),
             @"resumes":@(fixture->resumes), @"mutes":@(fixture->mutes), @"interruptions":@(fixture->interruptions),
             @"endings":@(fixture->endings), @"endDelegateCalled":@(fixture->ended), @"accessibilityLabels":labels,
             @"accountRequests":@0, @"microphoneCaptures":@0};
}

BOOL CGXVoiceDeviceFixtureClose(void) {
    if (!fixture) return NO;
    fixture->controller.host = nil;
    [fixture->controller invalidate];
    [fixture->controller release];
    fixture->controller = nil;
    [NSFileManager.defaultManager removeItemAtPath:fixture->directory error:NULL];
    [fixture release];
    fixture = nil;
    return YES;
}
