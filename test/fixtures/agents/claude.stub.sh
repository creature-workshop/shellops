#!/bin/sh
set -u

: <<'DOC'
A stand-in for the Claude Code CLI, for the claude-cli adaptor's suite.
Records every invocation's arguments, one line each, in CLAUDE_STUB_LOG, and
beside it the key it was handed, the directory it was started in, and the
last invocation's arguments one per line, so a test can see where one
argument ends and the next begins. A run waits for the file
CLAUDE_STUB_RELEASE when one is named, then prints CLAUDE_STUB_REPLY and
exits CLAUDE_STUB_EXIT.
DOC

printf '%s\n' "$*" >> "$CLAUDE_STUB_LOG"
printf '%s\n' "${ANTHROPIC_API_KEY:-}" > "$CLAUDE_STUB_LOG.key"
printf '%s\n' "$PWD" > "$CLAUDE_STUB_LOG.cwd"
printf '%s\n' "$@" > "$CLAUDE_STUB_LOG.argv"

if [ -n "${CLAUDE_STUB_RELEASE:-}" ]; then
  while [ ! -f "$CLAUDE_STUB_RELEASE" ]; do
    sleep 0.05
  done
fi

printf '%s\n' "${CLAUDE_STUB_REPLY:-done}"
exit "${CLAUDE_STUB_EXIT:-0}"
