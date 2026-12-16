#!/bin/sh
# Install RTK and hook it into Claude Code for this project.
# Ponytail needs no install step: Claude Code offers it from .claude/settings.json
# when you trust this folder.
set -e
cd "$(dirname "$0")/.."

if ! command -v rtk >/dev/null 2>&1; then
  if command -v brew >/dev/null 2>&1; then
    brew install rtk
  else
    curl -fsSL https://raw.githubusercontent.com/rtk-ai/rtk/refs/heads/master/install.sh | sh
  fi
fi

# A different crate is also named "rtk"; the right one has `rtk gain`.
rtk gain >/dev/null 2>&1 || { echo "The rtk on PATH is not rtk-ai/rtk. See https://github.com/rtk-ai/rtk"; exit 1; }

# Project-level hook, written to .claude/settings.local.json (gitignored).
rtk init
echo "Done. Restart Claude Code in this folder, and run 'rtk gain' later to see savings."
