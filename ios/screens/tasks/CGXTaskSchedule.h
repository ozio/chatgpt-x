// Project form validation and the schedule editor’s iCalendar representation.
#import "../common/CGXJournaledMutation.h"
#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif
#pragma mark Projects (contracts/workspace-collections/contracts.json)
// projects.create {name, emoji, theme:null, projectOnly}. name 1…240 after trimming; emoji
// optional ≤64 (empty: null). The theme is never invented: no honest choice list exists.
NSDictionary *CGXProjectCreateRequest(NSString *name, NSString *emoji, BOOL projectOnly, NSString **problem);
// projects.update {projectId, name, emoji, theme} from the FRESH projects.detail (WorkspaceCollectionProject):
// name/emoji nil = not edited (the fresh value is sent), emoji @"" = removed (null); the theme is
// always the fresh one. nil + problem when invalid, not writable or nothing changed.
NSDictionary *CGXProjectUpdateRequest(NSDictionary *fresh, NSString *name, NSString *emoji, NSString **problem);
// projects.instructions.update {projectId, instructions} (≤16000, may be empty) from the fresh
// projects.detail; nil + problem when not writable, too long or unchanged.
NSDictionary *CGXProjectInstructionsRequest(NSDictionary *fresh, NSString *instructions, NSString **problem);
// The unresolved-latch key of a project write: "<op>:<projectId>" (create: "<op>:<trimmed lowercased name>").
NSString *CGXProjectIntent(NSString *operation, NSString *target);

#pragma mark Tasks (contracts/account-controls/contracts.json)
// tasks.list base parameters for CGXOperationPager (the pager adds cursor): {filter} where filter is
// scheduled | paused | finished, anything else null (all tasks).
NSDictionary *CGXTaskListParameters(NSString *filter);
// Editor state (mutable; the screen edits its keys and sets scheduleEdited when a schedule field
// changes): title, prompt, timezone (name), timingMode, frequency (once|daily|weekdays|weekly|
// monthly), hour, minute, weekdays (NSNumbers 1 = Monday … 7 = Sunday), monthDay (1…31),
// year/month/day (the date of a one-time run), original (the task's schedule string),
// representable (CGXTaskScheduleParse understood it), scheduleEdited.
// task nil: a new task (daily 09:00 in `local`, exact_schedule); else the fresh tasks.get task.
NSMutableDictionary *CGXTaskEditorState(NSDictionary *task, NSDate *now, NSTimeZone *local);
// YES when the schedule fields may be edited: representable and not a condition_watch task.
BOOL CGXTaskScheduleEditable(NSDictionary *state);
// The first run the edited fields describe (strictly after now for repeating schedules), or nil.
NSDate *CGXTaskEditorStart(NSDictionary *state, NSDate *now);
// The VEVENT to send: the original string unchanged unless scheduleEdited; else built from the
// fields. nil + problem (no weekday, a one-time run in the past, no valid time zone).
NSString *CGXTaskEditorSchedule(NSDictionary *state, NSDate *now, NSString **problem);
// tasks.create {task: AccountControlTaskDraft} (timingMode exact_schedule unless the state says flexible).
NSDictionary *CGXTaskCreateRequest(NSDictionary *state, NSDate *now, NSString **problem);
// tasks.update {expectedRevision, taskId, task} bound to the fresh task's revision; model, effort,
// emoji, email/notification flags and thread mode are kept from the fresh task.
NSDictionary *CGXTaskUpdateRequest(NSDictionary *fresh, NSDictionary *state, NSDate *now, NSString **problem);
// tasks.setSchedule {expectedRevision, taskId, schedule, timezone, timingMode}; nil + problem when
// the schedule is not editable or was not changed.
NSDictionary *CGXTaskSetScheduleRequest(NSDictionary *fresh, NSDictionary *state, NSDate *now, NSString **problem);
// Localized timing mode («Exact time», «Flexible time», «When a condition is met»), nil if unknown.
NSString *CGXTaskTimingText(id timingMode);
#ifdef __cplusplus
}
#endif
