#import "CGXCodexSchedule.h"
#import "../../api/codex/CGXCodexAutomations.h"
#import "../../localization/CGXLocalization.h"

static NSString *ClockText(NSInteger hour, NSInteger minute) {
    NSDateComponents *c = [[[NSDateComponents alloc] init] autorelease]; c.hour = hour; c.minute = minute; c.year = 2001; c.month = 1; c.day = 1;
    NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease]; f.timeStyle = NSDateFormatterShortStyle; f.dateStyle = NSDateFormatterNoStyle;
    return [f stringFromDate:[[NSCalendar currentCalendar] dateFromComponents:c]];
}
// Display only schedules we can describe exactly. Preserve unusual filters in full.
static NSString *Fallback(NSString *rule) {
    return [NSString stringWithFormat:@"%@ · %@", CGXL(@"On a schedule"), rule];
}

NSString *CGXCodexScheduleText(NSString *rule) {
    NSDictionary *r = CGXCodexParseRRule(rule);
    if (!r) return CGXL(@"On a schedule");
    NSString *freq = r[@"FREQ"];
    NSInteger interval = r[@"INTERVAL"] ? [r[@"INTERVAL"] integerValue] : 1;
    NSInteger count = [r[@"COUNT"] integerValue];
    NSArray *hours = r[@"BYHOUR"], *minutes = r[@"BYMINUTE"], *days = r[@"BYDAY"];
    NSArray *dates = r[@"BYMONTHDAY"], *months = r[@"BYMONTH"];
    if (interval < 1 || (r[@"COUNT"] && count < 1) || dates.count > 1 || months.count > 1 ||
        (r[@"BYSECOND"] && ![r[@"BYSECOND"] isEqual:@[@0]])) return Fallback(rule);
    for (NSString *key in r) {
        if (![@[@"FREQ", @"INTERVAL", @"COUNT", @"BYSECOND", @"BYMINUTE", @"BYHOUR",
                @"BYDAY", @"BYMONTHDAY", @"BYMONTH"] containsObject:key]) return Fallback(rule);
    }
    if ((days.count && ![freq isEqual:@"WEEKLY"]) ||
        (dates.count && ![freq isEqual:@"MONTHLY"] && ![freq isEqual:@"YEARLY"]) ||
        (months.count && ![freq isEqual:@"YEARLY"]) ||
        ([freq isEqual:@"YEARLY"] && dates.count && !months.count)) return Fallback(rule);
    NSLocale *language = [[[NSLocale alloc] initWithLocaleIdentifier:
        (NSBundle.mainBundle.preferredLocalizations.count ? NSBundle.mainBundle.preferredLocalizations[0] : nil) ?: @"en"] autorelease];
    NSDateFormatter *f = [[[NSDateFormatter alloc] init] autorelease];
    f.locale = language;
    NSString *text = nil;
    if ([freq isEqual:@"HOURLY"]) {
        if (hours.count || minutes.count > 1) return Fallback(rule);
        text = interval == 1 ? CGXL(@"Every hour") : [NSString stringWithFormat:CGXL(@"Every %ld hours"), (long)interval];
        if (minutes.count) {
            NSInteger m = [minutes[0] integerValue];
            if (m < 0 || m > 59) return Fallback(rule);
            text = [text stringByAppendingFormat:@" %@", [NSString stringWithFormat:CGXL(@"at :%02ld"), (long)m]];
        }
    } else if ([freq isEqual:@"DAILY"]) {
        text = interval == 1 ? CGXL(@"Every day") : [NSString stringWithFormat:CGXL(@"Every %ld days"), (long)interval];
    } else if ([freq isEqual:@"WEEKLY"]) {
        NSArray *codes = @[@"SU", @"MO", @"TU", @"WE", @"TH", @"FR", @"SA"];
        NSArray *every = @[CGXL(@"Every Sunday"), CGXL(@"Every Monday"), CGXL(@"Every Tuesday"), CGXL(@"Every Wednesday"), CGXL(@"Every Thursday"), CGXL(@"Every Friday"), CGXL(@"Every Saturday")];
        NSMutableArray *names = [NSMutableArray array];
        for (NSString *day in days) {
            NSUInteger i = [codes indexOfObject:day];
            if (i == NSNotFound) return Fallback(rule);
            [names addObject:f.shortWeekdaySymbols[i]];
        }
        if (interval > 1) {
            text = CGXCountL(@"Every %lu weeks", interval);
            if (names.count) text = [text stringByAppendingFormat:@", %@", [names componentsJoinedByString:@", "]];
        } else if (days.count == 1) text = every[[codes indexOfObject:days[0]]];
        else if (days.count == 5 && [[NSSet setWithArray:days] isEqualToSet:[NSSet setWithObjects:@"MO",@"TU",@"WE",@"TH",@"FR",nil]]) text = CGXL(@"On weekdays");
        else text = names.count ? [names componentsJoinedByString:@", "] : CGXL(@"Every week");
    } else if ([freq isEqual:@"MONTHLY"] || [freq isEqual:@"YEARLY"]) {
        BOOL yearly = [freq isEqual:@"YEARLY"];
        if (months.count && !dates.count) return Fallback(rule);
        NSString *date = nil;
        if (dates.count) {
            NSInteger day = [dates[0] integerValue];
            if (day < 1 || day > 31) return Fallback(rule);
            if (months.count) {
                NSCalendar *calendar = [[[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar] autorelease];
                NSDateComponents *c = [[[NSDateComponents alloc] init] autorelease];
                c.year = 2000; c.month = [months[0] integerValue]; c.day = day; c.hour = 12;
                if (c.month < 1 || c.month > 12) return Fallback(rule);
                NSDate *value = [calendar dateFromComponents:c];
                if (!value || [calendar components:NSDayCalendarUnit fromDate:value].day != day) return Fallback(rule);
                f.calendar = calendar;
                f.dateFormat = [NSDateFormatter dateFormatFromTemplate:@"dMMM" options:0 locale:language];
                date = [f stringFromDate:value];
            } else date = [NSString stringWithFormat:CGXL(@"day %ld"), (long)day];
        }
        if (count == 1 && date) text = [NSString stringWithFormat:CGXL(@"Once: %@"), date];
        else {
            if (yearly) text = interval == 1 ? CGXL(@"Every year") : CGXCountL(@"Every %lu years", interval);
            else text = interval == 1 ? CGXL(@"Every month") : CGXCountL(@"Every %lu months", interval);
            if (date) text = [text stringByAppendingFormat:@", %@", date];
        }
    } else return Fallback(rule);
    if (![freq isEqual:@"HOURLY"]) {
        if (!hours.count && minutes.count) return Fallback(rule);
        if (!minutes.count) minutes = @[@0];
        if (hours.count * minutes.count > 8) return Fallback(rule);
        NSMutableArray *times = [NSMutableArray array];
        for (NSNumber *hour in hours) for (NSNumber *minute in minutes) {
            if (hour.integerValue < 0 || hour.integerValue > 23 || minute.integerValue < 0 || minute.integerValue > 59) return Fallback(rule);
            [times addObject:ClockText(hour.integerValue, minute.integerValue)];
        }
        if (times.count) text = [text stringByAppendingFormat:@" %@", [NSString stringWithFormat:CGXL(@"at %@"), [times componentsJoinedByString:@", "]]];
    }
    if (count > 1 || (count == 1 && !dates.count))
        text = [text stringByAppendingFormat:@" · %@", CGXCountL(@"%lu times", count)];
    return text;
}
