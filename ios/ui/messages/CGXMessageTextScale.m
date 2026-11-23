#import "CGXMessageTextScale.h"

static const double kMessageFontSizes[5] = {14, 15, 16, 19, 22};
double CGXMessageScaleForTextSize(int size) { return kMessageFontSizes[MAX(0, MIN(4, size))] / 16.0; }
int CGXMessageTextSizeForScale(double scale) {
    int best = 2; double distance = 1e9;
    for (int i = 0; i < 5; i++) { double d = fabs(kMessageFontSizes[i] / 16.0 - scale); if (d < distance) { distance = d; best = i; } }
    return best;
}
