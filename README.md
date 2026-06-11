# Claude Usage

Native macOS menu bar utility for local Claude Code usage.

## Build

```bash
swift build
```

## Test

This machine's Command Line Tools installation does not include XCTest, so the project uses a SwiftPM self-test executable for core coverage:

```bash
swift run UsageCoreSelfTests
```

## Run

```bash
swift run ClaudeUsageApp
```

The app reads Claude Code JSONL logs from `~/.claude` by default. Percentages are estimates based on locally configured token limits, not official Claude subscription quota.
