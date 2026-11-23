#import "../auth/CGXAuthEngine.h"
#import "../webport/CGXWebPortBootstrap.h"

NSDictionary *CGXAuthEngine(void) {
    NSDictionary *diagnostics = CGXWebPortDiagnostics();
    NSNumber *ready = @([diagnostics[@"ready"] boolValue]);
    return @{
        @"modernJSC": ready,
        @"modernWebKit": ready,
        @"secureBridge": ready,
        @"webPortAvailable": ready,
        @"source": diagnostics[@"source"] ?: @"none",
        @"bootstrap": diagnostics,
    };
}
