#!/bin/sh
set -u

: <<'DOC'
A stand-in for the Cursor CLI, for the cursor-cli adaptor's suite. Records
every invocation's arguments, one line each, in AGENT_STUB_LOG, and the key
it was handed beside it. Answers create-chat with AGENT_STUB_CHAT and then
reads stdin to its end, as the CLI does, keeping what it read in
AGENT_STUB_LOG.stdin; answers models with
AGENT_STUB_MODELS; and answers a headless run by waiting for the file
AGENT_STUB_RELEASE when one is named, printing AGENT_STUB_REPLY and exiting
AGENT_STUB_EXIT.
DOC

printf '%s\n' "$*" >> "$AGENT_STUB_LOG"
printf '%s\n' "${CURSOR_API_KEY:-}" > "$AGENT_STUB_LOG.key"

case "$1" in
  create-chat)
    printf '%s\n' "${AGENT_STUB_CHAT:-chat-1}"
    cat > "$AGENT_STUB_LOG.stdin"
    ;;
  models)
    printf '%s\n' "${AGENT_STUB_MODELS:-No models available for this account.}"
    ;;
  *)
    if [ -n "${AGENT_STUB_RELEASE:-}" ]; then
      while [ ! -f "$AGENT_STUB_RELEASE" ]; do
        sleep 0.05
      done
    fi
    printf '%s\n' "${AGENT_STUB_REPLY:-done}"
    exit "${AGENT_STUB_EXIT:-0}"
    ;;
esac
