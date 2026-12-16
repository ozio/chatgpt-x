#import <Foundation/Foundation.h>

typedef enum {
    CGXPhaseBootstrap, CGXPhaseTLS, CGXPhaseWebPort, CGXPhaseVerify,
    CGXPhaseLaunch, CGXPhaseApp, CGXPhaseLogin, CGXPhasePrepare,
    CGXPhaseStream, CGXPhaseHistory, CGXPhaseBackground
} CGXIncidentPhase;

// These functions run on the main thread. Only the crash marker writer runs
// in signal context. A clean exit or an incomplete record yields no report.
NSDictionary *CGXBeginCrashCapture(NSString *directory, NSDictionary *device);
void CGXIncidentSetPhase(CGXIncidentPhase phase);
void CGXIncidentMemoryWarning(void);
void CGXIncidentCheckpoint(void);
void CGXIncidentForeground(BOOL active);
void CGXIncidentBackground(BOOL background);
BOOL CGXIncidentEarlyCrash(NSDictionary *report);
NSDictionary *CGXIncidentRead(NSData *data);

// Match transport facts to a single in-flight UI operation, never to the
// most recent HTTP request globally. No identifiers leave this module.
void CGXIncidentBeginSend(NSString *operation);
void CGXIncidentTransport(NSString *operation, NSDictionary *metrics, NSString *step);
NSDictionary *CGXIncidentEndSend(NSString *operation, NSError *error, BOOL uncertain);
NSDictionary *CGXIncidentFields(NSDictionary *report);
NSDictionary *CGXReportDevice(NSDictionary *info);
void CGXIncidentHistory(NSString *operation);
