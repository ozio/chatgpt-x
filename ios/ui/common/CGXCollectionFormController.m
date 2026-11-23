#import "CGXCollectionFormController.h"

@implementation CGXCollectionFormController
- (id)initWithCore:(CGXAPICore *)core navigator:(id<CGXChatNavigator>)nav title:(NSString *)title {
    if ((self = [super init])) { _core = [core retain]; _nav = nav; self.title = title; self.delegate = self; _read = [[CGXScopedOperation alloc] initWithCore:core]; _read.delegate = self; }
    return self;
}
- (void)viewWillAppear:(BOOL)a { [super viewWillAppear:a]; if (!_loaded) { _loaded = YES; [self load]; } [self render]; }
- (void)load {}
- (void)render {}
- (void)chatModelDidChange:(id)m { (void)m; self.busy = NO; [self render]; }
- (CGXFormRow *)note:(NSString *)t { return [CGXFormRow rowWithKind:CGXFormRowNote title:t]; }
- (CGXFormRow *)button:(NSString *)t info:(id)info identifier:(NSString *)i { CGXFormRow *r = [CGXFormRow rowWithKind:CGXFormRowButton title:t]; r.userInfo = info; r.identifier = i; return r; }
- (void)dealloc { _read.delegate = nil; [_read cancel]; [_read release]; [_core release]; [_sheetItem release]; [super dealloc]; }
@end
