#import "CGXAttachmentPicker.h"
#import <dispatch/dispatch.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <math.h>
@interface CGXAttachmentPickerTask:NSObject<CGXAPITask>{@public void(^stop)(void);BOOL ended;}
@end
@implementation CGXAttachmentPickerTask
- (void)cancel{if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{[self cancel];});return;}if(ended)return;ended=YES;void(^cb)(void)=[[stop copy]autorelease];[stop release];stop=nil;if(cb)cb();}
- (void)dealloc{[stop release];[super dealloc];}
@end
@interface CGXAttachmentPicker()<UIImagePickerControllerDelegate,UINavigationControllerDelegate,UIPopoverControllerDelegate>{UIViewController*_presenter,*_modal;UIPopoverController*_popover;Class<CGXInboxScreen> _screenClass;NSString*_inbox;NSMutableSet*_staged;void(^_completion)(NSURL*,NSError*);CGXAttachmentPickerTask*_task;}
@end
@implementation CGXAttachmentPicker
- (id)initWithPresenter:(UIViewController *)presenter inbox:(NSString *)inbox screenClass:(Class<CGXInboxScreen>)screenClass {
 if ((self = [super init])) {
  _presenter = presenter;
  _inbox = [inbox copy];
  _screenClass = screenClass;
  _staged = [NSMutableSet new];
 }
 return self;
}
- (void)setPresenter:(UIViewController*)presenter{if(NSThread.isMainThread&&!_completion)_presenter=presenter;}
- (void)finish:(NSURL*)url error:(NSError*)error {
 if(!_completion)return;void(^cb)(NSURL*,NSError*)=[[_completion copy]autorelease];[_completion release];_completion=nil;_task->ended=YES;[_task->stop release];_task->stop=nil;[_task release];_task=nil;
 if([_modal isKindOfClass:UIImagePickerController.class])((UIImagePickerController*)_modal).delegate=nil;
 if(_popover){_popover.delegate=nil;[_popover dismissPopoverAnimated:YES];[_popover release];_popover=nil;}
 else if(_presenter.presentedViewController==_modal)[_presenter dismissViewControllerAnimated:YES completion:nil];
 [_modal release];_modal=nil;cb(url,error);
}
- (void)popoverControllerDidDismissPopover:(UIPopoverController*)popover{if(popover==_popover)[self finish:nil error:CGXAPIError(@"cancelled",@"none")];}
- (id<CGXAPITask>)acquire:(NSString*)source selection:(NSString*)selection completion:(void(^)(NSURL*,NSError*))completion {
 (void)selection;if(!NSThread.isMainThread||!_presenter||_completion||_presenter.presentedViewController||_popover)return nil;
 _completion=[completion copy];_task=[CGXAttachmentPickerTask new];_task->stop=[^{[self finish:nil error:CGXAPIError(@"cancelled",@"none")];}copy];
 BOOL pad=UI_USER_INTERFACE_IDIOM()==UIUserInterfaceIdiomPad;
 BOOL usePopover=NO;
 if([source isEqual:@"document"]){
  // iOS 6 has Open In/Inbox, not UIDocumentPicker. Show only app Inbox files.
  if(![_screenClass conformsToProtocol:@protocol(CGXInboxScreen)]){[self finish:nil error:CGXAPIError(@"capability_unavailable",@"none")];return[[[CGXAttachmentPickerTask alloc]init]autorelease];}
  NSMutableArray*files=[NSMutableArray array],*names=[NSMutableArray array];for(NSString*n in [[NSFileManager.defaultManager contentsOfDirectoryAtPath:_inbox error:NULL]sortedArrayUsingSelector:@selector(compare:)]){struct stat st;NSString*path=[_inbox stringByAppendingPathComponent:n];if(!lstat(path.fileSystemRepresentation,&st)&&S_ISREG(st.st_mode)&&st.st_nlink==1&&st.st_size>0&&st.st_size<=8*1024*1024&&![n hasPrefix:@"."]&&[n rangeOfString:@"/"].location==NSNotFound){[files addObject:@{@"name":n,@"bytes":@((unsigned long long)st.st_size)}];[names addObject:n];}if(files.count>=256)break;}
  NSArray*listed=[[names copy]autorelease];
  UIViewController*list=[_screenClass inboxScreenWithFiles:files chosen:^(NSString*n){if(n&&![listed containsObject:n])return;[self finish:n?[NSURL fileURLWithPath:[_inbox stringByAppendingPathComponent:n]]:nil error:n?nil:CGXAPIError(@"cancelled",@"none")];}];
  if(!list){[self finish:nil error:CGXAPIError(@"capability_unavailable",@"none")];return[[[CGXAttachmentPickerTask alloc]init]autorelease];}
  _modal=[[UINavigationController alloc]initWithRootViewController:list];
  if(pad)_modal.modalPresentationStyle=UIModalPresentationFormSheet;
 }else{
  UIImagePickerControllerSourceType kind=[source isEqual:@"camera"]?UIImagePickerControllerSourceTypeCamera:UIImagePickerControllerSourceTypePhotoLibrary;
  if(![@[@"camera",@"photo_library"]containsObject:source]||![UIImagePickerController isSourceTypeAvailable:kind]){[self finish:nil error:CGXAPIError(@"capability_unavailable",@"none")];return[[[CGXAttachmentPickerTask alloc]init]autorelease];}
  UIImagePickerController*p=[[[UIImagePickerController alloc]init]autorelease];p.sourceType=kind;p.mediaTypes=@[@"public.image"];p.delegate=self;_modal=[p retain];
  usePopover=pad&&kind==UIImagePickerControllerSourceTypePhotoLibrary;
 }
 if(usePopover){
  _popover=[[UIPopoverController alloc]initWithContentViewController:_modal];
  _popover.delegate=self;
  UIView*host=_presenter.view;
  CGRect anchor=CGRectMake(24,MAX(44,host.bounds.size.height-44),36,36);
  [_popover presentPopoverFromRect:anchor inView:host permittedArrowDirections:UIPopoverArrowDirectionAny animated:YES];
 }else{
  [_presenter presentViewController:_modal animated:YES completion:nil];
 }
 return[[_task retain]autorelease];
}
- (void)imagePickerController:(UIImagePickerController*)picker didFinishPickingMediaWithInfo:(NSDictionary*)info {
 if(picker!=_modal)return;UIImage*image=info[UIImagePickerControllerOriginalImage];if(![image isKindOfClass:UIImage.class]){[self finish:nil error:CGXAPIError(@"unsupported_media",@"none")];return;}
 CGFloat w=image.size.width,h=image.size.height;CGFloat scale=MIN(1,2048/MAX(w,h));if(!isfinite(w)||!isfinite(h)||w<=0||h<=0){[self finish:nil error:CGXAPIError(@"unsupported_media",@"none")];return;}
 UIGraphicsBeginImageContextWithOptions(CGSizeMake(MAX(1,w*scale),MAX(1,h*scale)),YES,1);[image drawInRect:CGRectMake(0,0,MAX(1,w*scale),MAX(1,h*scale))];UIImage*converted=UIGraphicsGetImageFromCurrentImageContext();NSData*bytes=converted?UIImageJPEGRepresentation(converted,.85):nil;UIGraphicsEndImageContext();
 if(!bytes.length||bytes.length>8*1024*1024){[self finish:nil error:CGXAPIError(@"size_limit",@"none")];return;}
 NSString*path=[_inbox stringByAppendingPathComponent:[[NSProcessInfo.processInfo.globallyUniqueString stringByReplacingOccurrencesOfString:@"/"withString:@"-"]stringByAppendingString:@".jpg"]];int fd=open(path.fileSystemRepresentation,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0600);BOOL okay=fd>=0;NSUInteger at=0;while(okay&&at<bytes.length){ssize_t n=write(fd,(const unsigned char*)bytes.bytes+at,bytes.length-at);if(n<0&&errno==EINTR)continue;if(n<=0)okay=NO;else at+=(NSUInteger)n;}if(okay&&fsync(fd))okay=NO;if(fd>=0&&close(fd))okay=NO;
 if(!okay){if(fd>=0)unlink(path.fileSystemRepresentation);[self finish:nil error:CGXAPIError(@"storage_failure",@"none")];return;}[_staged addObject:path];[self finish:[NSURL fileURLWithPath:path]error:nil];
}
- (void)releaseSelectionURL:(NSURL*)url{NSString*path=url.path;if(![_staged containsObject:path])return;struct stat st;if(!lstat(path.fileSystemRepresentation,&st)&&S_ISREG(st.st_mode)&&st.st_nlink==1&&unlink(path.fileSystemRepresentation)==0)[_staged removeObject:path];}
- (void)imagePickerControllerDidCancel:(UIImagePickerController*)picker{if(picker==_modal)[self finish:nil error:CGXAPIError(@"cancelled",@"none")];}
- (void)dealloc{[self finish:nil error:CGXAPIError(@"cancelled",@"none")];for(NSString*path in [[_staged.allObjects copy]autorelease])[self releaseSelectionURL:[NSURL fileURLWithPath:path]];[_staged release];[_inbox release];[super dealloc];}
@end
