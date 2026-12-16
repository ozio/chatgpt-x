// Included only by main.m in CGX_DEV_RECEIPT builds. The sandbox request
// comes over USB. Darwin notifications carry neither coordinates nor data.
#import <CommonCrypto/CommonDigest.h>
static NSString *WindowNonce;
static NSData *WindowDigest;
static NSTimeInterval WindowTime;

static void ForgetWindow(void) {
    [WindowNonce release]; WindowNonce = nil;
    [WindowDigest release]; WindowDigest = nil;
}

static NSData *WindowPNG(UIWindow *window) {
    UIGraphicsBeginImageContextWithOptions(window.bounds.size, YES, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (context) [window.layer renderInContext:context];
    UIImage *image = context ? UIGraphicsGetImageFromCurrentImageContext() : nil;
    UIGraphicsEndImageContext();
    return image ? UIImagePNGRepresentation(image) : nil;
}

static NSData *WindowHash(NSData *png) {
    if (!png) return nil;
    unsigned char bytes[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(png.bytes, (CC_LONG)png.length, bytes);
    return [NSData dataWithBytes:bytes length:sizeof bytes];
}

static BOOL WindowAction(UIWindow *window, NSArray *args) {
    if (args.count != 5 && args.count != 7) return NO;
    NSString *op = args[2];
    CGFloat scale = window.screen.scale;
    CGPoint point = CGPointMake([args[3] integerValue]/scale, [args[4] integerValue]/scale);
    if (!CGRectContainsPoint(window.bounds,point)) return NO;
    UIView *hit = [window hitTest:point withEvent:nil];
    if ([op isEqual:@"scroll"] && args.count == 7) {
        CGPoint end = CGPointMake([args[5] integerValue]/scale, [args[6] integerValue]/scale);
        if (!CGRectContainsPoint(window.bounds,end)) return NO;
        for (UIView *v=hit; v; v=v.superview) {
            if (![v isKindOfClass:UIScrollView.class]) continue;
            UIScrollView *scroll = (id)v;
            UIEdgeInsets inset = scroll.contentInset;
            CGFloat bottom = scroll.contentSize.height - scroll.bounds.size.height + inset.bottom;
            if (!scroll.scrollEnabled || bottom <= -inset.top) continue;
            CGPoint offset = scroll.contentOffset;
            offset.y = MAX(-inset.top,MIN(bottom,offset.y+point.y-end.y));
            if (CGPointEqualToPoint(offset,scroll.contentOffset)) return NO;
            [scroll setContentOffset:offset animated:NO];
            return YES;
        }
        return NO;
    }
    for (UIView *v=hit; v; v=v.superview) {
        if ([v isKindOfClass:UITextView.class] && [v.accessibilityIdentifier isEqual:@"chat.composer"]) {
            UITextView *text = (id)v;
            if (!text.editable) return NO;
            if ([op isEqual:@"tap"]) return [text becomeFirstResponder];
            if ([op isEqual:@"sample"] && text.isFirstResponder && !text.text.length) {
                // iOS 8 insertText: can leave the backing composer unchanged.
                // Follow the acceptance driver's UITextView delegate path.
                NSString *sample = @"Reply OK ✅";
                id<UITextViewDelegate> delegate = text.delegate;
                if (![delegate respondsToSelector:@selector(textViewDidChange:)]) return NO;
                if ([delegate respondsToSelector:@selector(textView:shouldChangeTextInRange:replacementText:)] &&
                    ![delegate textView:text shouldChangeTextInRange:NSMakeRange(0,0) replacementText:sample]) return NO;
                text.text = sample;
                [delegate textViewDidChange:text];
                return [text.text isEqual:sample];
            }
            return NO;
        }
        if (![op isEqual:@"tap"]) return NO;
        // The native back item is not a UIControl on iOS 8.
        if ([v isKindOfClass:UINavigationBar.class]) {
            UINavigationBar *bar = (id)v;
            CGPoint local = [window convertPoint:point toView:bar];
            if (local.x > 56 || !bar.backItem || bar.topItem.hidesBackButton ||
                bar.topItem.leftBarButtonItem || ![bar.delegate isKindOfClass:UINavigationController.class]) return NO;
            UINavigationController *nav = (id)bar.delegate;
            if (nav.topViewController.navigationItem != bar.topItem) return NO;
            return [nav popViewControllerAnimated:YES] != nil;
        }
        if ([v isKindOfClass:UIControl.class]) {
            UIControl *control = (id)v;
            if (!control.enabled) return NO;
            if ([v isKindOfClass:UISwitch.class]) {
                UISwitch *toggle = (id)v;
                [toggle setOn:!toggle.on animated:NO];
                [toggle sendActionsForControlEvents:UIControlEventValueChanged];
                return YES;
            }
            if (control.allControlEvents & UIControlEventTouchUpInside) {
                [control sendActionsForControlEvents:UIControlEventTouchUpInside];
                return YES;
            }
        }
        if ([v isKindOfClass:UITableViewCell.class]) {
            UIView *parent = v.superview;
            while (parent && ![parent isKindOfClass:UITableView.class]) parent = parent.superview;
            UITableView *table = (id)parent;
            NSIndexPath *path = [table indexPathForCell:(id)v];
            if (!path || !table.allowsSelection || table.editing ||
                ![table.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) return NO;
            if ([table.delegate respondsToSelector:@selector(tableView:willSelectRowAtIndexPath:)])
                path = [table.delegate tableView:table willSelectRowAtIndexPath:path];
            if (!path) return NO;
            [table selectRowAtIndexPath:path animated:NO scrollPosition:UITableViewScrollPositionNone];
            [table.delegate tableView:table didSelectRowAtIndexPath:path];
            return YES;
        }
    }
    return NO;
}

static void CaptureDevelopmentWindow(UIWindow *window) {
    NSString *tmp = NSTemporaryDirectory();
    NSString *request = [tmp stringByAppendingPathComponent:@"CGXWindow.request"];
    NSString *body = [NSString stringWithContentsOfFile:request encoding:NSASCIIStringEncoding error:NULL];
    if (!body || unlink(request.fileSystemRepresentation) || body.length > 160) return;
    NSArray *args = [body componentsSeparatedByString:@" "];
    NSString *nonce = args[0];
    if (nonce.length != 32 || [nonce rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"] invertedSet]].location != NSNotFound) return;
    BOOL active = UIApplication.sharedApplication.applicationState == UIApplicationStateActive &&
        window.isKeyWindow && !window.hidden && !CGRectIsEmpty(window.bounds);
    NSData *png = active ? WindowPNG(window) : nil;
    BOOL capture = args.count == 1;
    BOOL valid = !capture && [WindowNonce isEqual:args[1]] &&
        NSProcessInfo.processInfo.systemUptime - WindowTime <= 30 && [WindowDigest isEqual:WindowHash(png)];
    ForgetWindow();
    NSString *file = [tmp stringByAppendingPathComponent:[NSString stringWithFormat:@"CGXWindow-%@.%@",nonce,capture?@"png":@"result"]];
    if (capture) {
        if (!png) return;
        WindowNonce = [nonce copy];
        WindowDigest = [WindowHash(png) retain];
        WindowTime = NSProcessInfo.processInfo.systemUptime;
        [png writeToFile:file atomically:YES];
    } else {
        NSString *result = !valid ? @"stale" : WindowAction(window,args) ? @"ok" : @"unsupported";
        [result writeToFile:file atomically:YES encoding:NSASCIIStringEncoding error:NULL];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,15*NSEC_PER_SEC),dispatch_get_main_queue(),^{ unlink(file.fileSystemRepresentation); });
}
