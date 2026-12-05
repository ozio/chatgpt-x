// Device-side client: cgxtouch '<json>' → io.ozio.chatgptx.touch (CGXTouchHID in backboardd),
// prints the JSON reply. The token is read from /var/root/ChatGPTXTouch/token (root only).
#import <Foundation/Foundation.h>
int main(int argc, char **argv) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    if (argc != 2) { fprintf(stderr, "usage: cgxtouch JSON\n"); return 2; }
    NSString *token = [[NSString stringWithContentsOfFile:@"/var/root/ChatGPTXTouch/token" encoding:NSUTF8StringEncoding error:NULL] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    id request = [NSJSONSerialization JSONObjectWithData:[[NSString stringWithUTF8String:argv[1]] dataUsingEncoding:NSUTF8StringEncoding] options:NSJSONReadingMutableContainers error:NULL];
    if (![request isKindOfClass:[NSMutableDictionary class]] || !token.length) { fprintf(stderr, "bad request or token\n"); return 2; }
    [request setObject:token forKey:@"auth"];
    CFMessagePortRef port = CFMessagePortCreateRemote(NULL, CFSTR("io.ozio.chatgptx.touch"));
    if (!port) { fprintf(stderr, "touch bridge not loaded\n"); return 4; }
    NSData *data = [NSJSONSerialization dataWithJSONObject:request options:0 error:NULL]; CFDataRef reply = NULL;
    SInt32 status = CFMessagePortSendRequest(port, 1, (CFDataRef)data, 2, 15, kCFRunLoopDefaultMode, &reply);
    CFRelease(port);
    if (status || !reply) { fprintf(stderr, "request failed %d\n", (int)status); return 4; }
    fwrite(CFDataGetBytePtr(reply), 1, CFDataGetLength(reply), stdout); fputc('\n', stdout);
    CFRelease(reply); [pool drain];
    return 0;
}
