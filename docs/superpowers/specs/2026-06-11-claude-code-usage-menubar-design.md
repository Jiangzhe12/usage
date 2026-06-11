# Claude Code Usage Menu Bar App Design

## Goal

Build a native macOS menu bar utility that shows Claude Code usage in a compact panel similar to the provided reference image. The first version reads local Claude Code logs automatically, calculates session and weekly usage, and converts those totals into percentage progress using user-configured limits.

## Scope

The app targets Claude Code local usage only. It does not attempt to read Claude.ai subscription quota from Anthropic servers. Percentages are derived from local token totals divided by user-configured limits.

Initial features:

- Menu bar item with compact Week and Session indicators.
- Popover panel with dark UI, operational status, refresh and settings actions.
- Session usage based on a 5-hour rolling window.
- Weekly usage across all models based on a configurable week reset day/time.
- Automatic discovery of Claude Code logs, defaulting to `~/.claude`.
- Configurable log directory, session token limit, weekly token limit, and weekly reset day/time.
- Local-only parsing and storage.

Out of scope for the first version:

- Anthropic account authentication.
- Remote billing or subscription quota APIs.
- Multi-machine sync.
- App Store packaging.

## Recommended Approach

Use a SwiftUI native macOS app. In an Xcode project this can use `MenuBarExtra`; in this repository, the first implementation should use a Swift Package executable with `NSStatusItem` and a SwiftUI popover so it can build with the installed Command Line Tools.

This gives the closest fit for the requested experience: a persistent menu bar control with a native popover, local file access, lightweight background refresh, and simple packaging for personal use. The project will keep usage parsing and aggregation separate from UI code so log format changes can be handled without rewriting the app shell.

## Architecture

The app is split into three boundaries:

- `ClaudeUsageApp`: macOS application entry point, menu bar item, popover, settings scene, and refresh scheduling.
- `UsageCore`: local log discovery, log parsing, aggregation, reset-time calculation, and configuration models.
- `UsageCoreTests`: fixtures and unit tests for parser and usage math.

Core types:

- `UsageConfig`: log path, session limit, weekly limit, weekly reset day/time, refresh interval.
- `LogDiscovery`: finds likely Claude Code log directories and files.
- `ClaudeLogParser`: parses supported JSONL or JSON log entries into normalized usage events.
- `UsageEvent`: timestamp, model, input tokens, output tokens, cache tokens, total tokens, source file.
- `UsageAggregator`: computes current session and weekly totals from events.
- `UsageSnapshot`: display-ready status, percentages, reset times, model breakdown, warnings.

## Data Flow

1. On launch, the app loads `UsageConfig` from user defaults.
2. `LogDiscovery` locates candidate Claude Code log files under the configured directory, defaulting to `~/.claude`.
3. `ClaudeLogParser` reads files incrementally and normalizes token-bearing records into `UsageEvent` values.
4. `UsageAggregator` filters events into:
   - Current session: events inside the last 5 hours.
   - Current week: events since the configured weekly reset boundary.
5. The app converts totals into percentages using configured limits.
6. SwiftUI renders a compact menu bar view and the expanded popover.
7. Manual refresh and scheduled refresh both rebuild the latest `UsageSnapshot`.

## UI Design

The menu bar item shows two compact indicators:

- `Week`: green progress bar.
- `Session`: orange progress bar.

The popover uses a dark, compact utility style:

- Header: `Claude Code Usage`, status line, refresh button, settings button.
- Session card: title, `5-hour rolling window`, percentage, progress bar, reset time.
- Weekly card: title `All models`, `Weekly` badge, percentage, progress bar, reset time.
- Optional model breakdown appears below when space allows.

States:

- Logs found and parsed: normal usage cards.
- No logs found: status explains the default search path and opens settings.
- Logs found but no token records: status explains that the log format was not recognized.
- Partial parse errors: usage still displays, with a warning count in settings/details.

## Configuration

Settings are local only and stored in user defaults:

- Log directory path.
- Session token limit.
- Weekly token limit.
- Weekly reset weekday.
- Weekly reset time.
- Refresh interval.

Defaults:

- Log directory: `~/.claude`.
- Session window: 5 hours.
- Session token limit: user-editable placeholder default.
- Weekly token limit: user-editable placeholder default.
- Weekly reset: Monday 00:00 local time unless changed.
- Refresh interval: 60 seconds.

## Error Handling

The app should never fail closed on a single bad file or malformed row.

- Missing log directory produces a `No Logs Found` snapshot.
- Permission errors are surfaced with the affected path.
- Malformed records are skipped and counted.
- Unknown token field shapes are recorded as parser warnings.
- If configured limits are zero or missing, the UI shows token totals but no percentage.
- Percentages can exceed 100% and should visually cap progress bars while preserving the numeric value.

## Testing Strategy

Unit tests cover the non-UI core:

- Log discovery from fixture directories.
- Parser support for known Claude Code log samples.
- Graceful handling of malformed JSONL rows.
- Session window filtering.
- Weekly reset boundary calculation.
- Percentage calculation, including missing limits and over-limit usage.

UI verification will be manual for the first version:

- Launch app locally.
- Confirm menu bar item appears.
- Confirm popover states for no logs, fixture logs, and configured limits.
- Confirm refresh updates after log changes.

## Open Risks

- Claude Code log file structure may vary by version. The parser should start conservative and fixture-driven.
- Exact subscription quota is not available from local logs, so displayed percentages are estimates based on configured limits.
- macOS sandboxing may affect access to `~/.claude` if the app is later packaged with stricter entitlements.
