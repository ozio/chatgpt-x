#import <UIKit/UIKit.h>
#import "CGXModelCatalog.h"

// «Модель»: «По умолчанию», then the catalog's versions, the shown version's modes and the
// chosen mode's thinking efforts (each a models.select). `allow` runs before every change
// (NO: refused, e.g. while a safe Retry keeps the reserved draft's options).
UIViewController *CGXCreateModelPicker(CGXModelCatalog *catalog, BOOL (^allow)(void));
