#import "../../ios/chat/codex/CGXCodexSchedule.h"
#import "../../ios/localization/CGXLocalization.h"
#include <assert.h>

int main(int argc, char **argv) {
    @autoreleasepool {
        assert(argc == 2);
        BOOL ru = !strcmp(argv[1], "ru");
        assert([CGXL(@"Work · %@") isEqual:ru ? @"Работа · %@" : @"Work · %@"]);
        NSBundle *bundle = NSBundle.mainBundle;
        assert([[bundle localizedStringForKey:@"Loading…" value:nil table:@"Kit"] isEqual:ru ? @"Загрузка…" : @"Loading…"]);
        for (NSNumber *number in @[@0,@1,@2,@4,@5,@11,@12,@14,@21,@22,@25,@101]) {
            NSUInteger n = number.unsignedIntegerValue;
            NSString *form = ru ? ((n == 1 || n == 21 || n == 101) ? @"one" :
                (n == 2 || n == 4 || n == 22) ? @"few" : @"many") : (n == 1 ? @"one" : @"other");
            assert([CGXPluralCategory(n) isEqual:form]);
            NSString *key = [NSString stringWithFormat:@"%%lu sources (%@)", CGXPluralCategory(n)];
            NSString *word = ru ? ([form isEqual:@"one"] ? @"источник" : [form isEqual:@"few"] ? @"источника" : @"источников")
                                : n == 1 ? @"source" : @"sources";
            assert([[bundle localizedStringForKey:key value:nil table:@"Kit"] hasSuffix:word]);
        }
        NSString *leap = CGXCodexScheduleText(@"FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=29");
        assert([leap rangeOfString:@"29"].location != NSNotFound);
        assert([leap.lowercaseString rangeOfString:ru ? @"фев" : @"feb"].location != NSNotFound);
        NSString *daily = CGXCodexScheduleText(@"FREQ=DAILY;BYHOUR=9,17;BYMINUTE=0,30;COUNT=3");
        assert([[daily componentsSeparatedByString:@":30"] count] == 3);
        assert([daily hasSuffix:ru ? @"3 раза" : @"3 times"]);
        assert([CGXCodexScheduleText(@"FREQ=DAILY;COUNT=1") hasSuffix:ru ? @"1 раз" : @"1 time"]);
        NSString *unboundMonth = @"FREQ=YEARLY;BYMONTHDAY=15";
        assert([CGXCodexScheduleText(unboundMonth) hasSuffix:unboundMonth]);
        NSString *quarter = CGXCodexScheduleText(@"FREQ=MONTHLY;INTERVAL=3;BYMONTHDAY=15");
        assert([quarter rangeOfString:ru ? @"3 месяца" : @"3 months"].location != NSNotFound);
        assert([quarter rangeOfString:@"15"].location != NSNotFound);
        NSString *complex = @"FREQ=MONTHLY;BYDAY=1MO";
        assert([CGXCodexScheduleText(complex) hasSuffix:complex]);
    }
    return 0;
}
