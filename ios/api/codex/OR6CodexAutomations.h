#import <Foundation/Foundation.h>
// Local Codex automations of a paired computer. ChatGPT.app (Codex) keeps each one in
// $CODEX_HOME/automations/<id>/automation.toml and runs it itself; the app-server has
// no automation methods, so the phone reads these files with fs/readFile. Two kinds:
//   cron       each run is a new task (threadSource "automation", named after the
//              automation) in the project folders `cwds`, maybe in its own worktree;
//   heartbeat  each run wakes the existing task `target_thread_id`.
// Status ACTIVE or PAUSED; the schedule is an RFC 5545 RRULE.

// The TOML subset ChatGPT.app writes: key = value lines, basic/literal (multi-line)
// strings, numbers, booleans, arrays and inline tables, [table] headers. nil when
// the text is not valid in that subset or exceeds 64 KB.
NSDictionary *OR6CodexParseTOML(NSString *text);

// An automation.toml as the screens use it (only checked, typed fields; the prompt
// cut to 4000 characters), or nil when id/name/kind/status/rrule are missing.
NSDictionary *OR6CodexAutomationRecord(NSDictionary *toml, NSString *folder);

// RRULE parts: FREQ, INTERVAL, COUNT, UNTIL as strings/numbers; BYDAY, BYHOUR,
// BYMINUTE, BYMONTHDAY, BYMONTH as arrays. nil when FREQ is missing.
NSDictionary *OR6CodexParseRRule(NSString *rrule);
