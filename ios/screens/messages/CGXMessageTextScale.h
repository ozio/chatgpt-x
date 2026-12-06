#import <Foundation/Foundation.h>

// content.scale ↔ CGXTextSize steps 0…4 (14/15/16/19/22 pt over the 16 pt base).
double CGXMessageScaleForTextSize(int size);
int CGXMessageTextSizeForScale(double scale);
