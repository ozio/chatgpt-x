#import <Foundation/Foundation.h>
#include <sys/utsname.h>
#include <string.h>

// Foundation selects en/ru from the user's preferred languages (or the in-app
// language setting). The development region is English and keys are the English
// text, so a missing translation falls back to the key itself.
// The same strings run on iPhone and iPad: on an iPad «iPhone» in a string reads
// «iPad» («этого iPhone» → «этого iPad», «on the iPhone» → «on the iPad»). A model
// name («iPhone 5», «iPhone 4») stays, since it names that hardware. Foundation and
// libc only (uname), so the API layer can use it too.
static inline BOOL CGXDeviceIsPad(void) {
    static int pad = -1;
    if (pad < 0) { struct utsname u; pad = (uname(&u) == 0 && strncmp(u.machine, "iPad", 4) == 0) ? 1 : 0; }
    return pad == 1;
}
static inline NSString *CGXDeviceText(NSString *text) {
    if (!text.length || !CGXDeviceIsPad() || [text rangeOfString:@"iPhone"].location == NSNotFound) return text;
    static NSRegularExpression *re = nil;
    if (!re) re = [[NSRegularExpression alloc] initWithPattern:@"iPhone(?! ?[0-9])" options:0 error:NULL];
    return [re stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0, text.length) withTemplate:@"iPad"];
}

static inline NSString *CGXLocalizedStringInBundle(NSBundle *bundle, NSString *key) {
    return CGXDeviceText([bundle localizedStringForKey:key value:key table:@"Client"]);
}

static inline NSString *CGXL(NSString *key) {
    return CGXLocalizedStringInBundle([NSBundle mainBundle], key);
}
