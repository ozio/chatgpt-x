#import "../conversation-content-actions/CGXConversationContent.h"
#import <TargetConditionals.h>
#if TARGET_OS_IPHONE
#import <UIKit/UIKit.h>
#import <MessageUI/MessageUI.h>
@interface CGXMailComposer()<MFMailComposeViewControllerDelegate,CGXAPITask>{UIViewController*_presenter;MFMailComposeViewController*_sheet;CGXAPIReply _reply;}
@end
@implementation CGXMailComposer
- (id)initWithPresenter:(id)presenter{if((self=[super init]))_presenter=presenter;return self;}
- (id<CGXAPITask>)compose:(NSDictionary*)p completion:(CGXAPIReply)reply{
 if(!NSThread.isMainThread||_sheet||!_presenter.view.window||_presenter.presentedViewController||![MFMailComposeViewController canSendMail]){if(reply)reply(nil,CGXAPIError(@"capability_unavailable",@"none"));return nil;}
 NSArray*to=p[@"to"];BOOL valid=[to isKindOfClass:NSArray.class]&&to.count>0&&to.count<=10;for(id address in valid?to:@[]){if(![address isKindOfClass:NSString.class]||[address length]>320||[address rangeOfString:@"@"].location==NSNotFound||[address rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound)valid=NO;}NSString*subject=p[@"subject"],*body=p[@"body"];if(!valid||![subject isKindOfClass:NSString.class]||subject.length>998||[subject rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location!=NSNotFound||![body isKindOfClass:NSString.class]||body.length>200000){if(reply)reply(nil,CGXAPIError(@"invalid_request",@"none"));return nil;}
 _reply=[reply copy];_sheet=[MFMailComposeViewController new];_sheet.mailComposeDelegate=self;[_sheet setToRecipients:to];[_sheet setSubject:subject];[_sheet setMessageBody:body isHTML:NO];[_presenter presentViewController:_sheet animated:YES completion:nil];return self;
}
- (void)complete:(NSDictionary*)result error:(NSError*)error{CGXAPIReply cb=[[_reply copy]autorelease];[_reply release];_reply=nil;_sheet.mailComposeDelegate=nil;[_sheet dismissViewControllerAnimated:YES completion:nil];[_sheet release];_sheet=nil;if(cb)cb(result,error);}
- (void)mailComposeController:(MFMailComposeViewController*)controller didFinishWithResult:(MFMailComposeResult)result error:(NSError*)error{if(controller!=_sheet)return;if(error||result==MFMailComposeResultFailed){[self complete:nil error:CGXAPIError(@"unavailable",@"possible")];return;}NSString*state=result==MFMailComposeResultSent?@"sent":result==MFMailComposeResultSaved?@"saved":@"cancelled";[self complete:@{@"state":state,@"handedToMail":@((BOOL)(result==MFMailComposeResultSent)),@"delivered":@NO}error:nil];}
- (void)cancel{if(_sheet)[self complete:nil error:CGXAPIError(@"cancelled",@"possible")];}
- (void)dealloc{_sheet.mailComposeDelegate=nil;[_sheet release];[_reply release];[super dealloc];}
@end
#else
@implementation CGXMailComposer
- (id)initWithPresenter:(id)presenter{(void)presenter;return[super init];}
- (id<CGXAPITask>)compose:(NSDictionary*)p completion:(CGXAPIReply)reply{(void)p;if(reply)reply(nil,CGXAPIError(@"capability_unavailable",@"none"));return nil;}
@end
#endif
