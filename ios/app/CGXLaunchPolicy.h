#pragma once
#include <string.h>

// Leave the launch watchdog enough time to present the first frame before
// opening the database and creating the composer on 3GS and A4 phones/iPods.
static inline int CGXDeferChatLaunch(const char *model) {
    return model && (!strcmp(model, "iPhone2,1") || !strncmp(model, "iPhone3,", 8) ||
                     !strcmp(model, "iPod4,1"));
}

// The engine must load before UIKit, but its UIKit bridge can wait on iOS 9+.
static inline int CGXDeferWebCoreBridge(long major) {
    return major >= 9;
}
