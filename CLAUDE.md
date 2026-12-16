# StackandDash

## Token use

This project uses two tools to keep agent token use down:

- **Ponytail** (Claude Code plugin, enabled in `.claude/settings.json`): write only what the task needs. Reuse what is already in the repo, then the standard library, then native platform features, before adding code or dependencies.
- **RTK** (`rtk` CLI): compresses command output. When the hook from `scripts/setup-token-tools.sh` is installed, shell commands are rewritten automatically. If `rtk` is on PATH but the hook is not, prefix noisy commands yourself (`rtk git status`, `rtk npm test`). Use `rtk bypass <cmd>` when you need the full, unfiltered output.

## Skills

Enabled as plugins in `.claude/settings.json`, so they stay up to date:

- **Matt Pocock's skills** (`mattpocock/skills`): grilling, spec and ticket flows, TDD, code review, domain modelling.
- **Paul Hudson's Swift skills** (from `twostraws/swift-agent-skills`): SwiftUI Pro, SwiftData Pro, Swift Concurrency Pro, Swift Testing Pro.
