#!/usr/bin/env bash
# Before every command: don't let a session freeze on Desktop, Documents or Downloads. macOS asks a person before a program
# may open those. Claude runs with nobody at the screen, so when the permission has gone stale (it does after some Claude
# Code updates) the command waits forever and the session dies. This tries the folder for 3 seconds first and only blocks
# when it is stuck right now. If this script itself fails, it lets the command through.

input=$(cat)
command -v jq   >/dev/null 2>&1 || exit 0
command -v perl >/dev/null 2>&1 || exit 0

tool=$(printf '%s' "$input" | jq -r '.tool_name // empty' 2>/dev/null)
[ -z "$tool" ] && exit 0

case "$tool" in
  Bash) target=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null) ;;
  Read) target=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty' 2>/dev/null) ;;
  Grep|Glob) target=$(printf '%s' "$input" | jq -r '.tool_input.path // empty' 2>/dev/null) ;;
  *) exit 0 ;;
esac
[ -z "$target" ] && exit 0

# Cheap pre-filter: bail immediately unless one of the gated folders is referenced.
printf '%s' "$target" | grep -Eq '(~|\$HOME|/Users/[^/]+)/(Downloads|Desktop|Documents)' || exit 0

hung=""
for d in Downloads Desktop Documents; do
  printf '%s' "$target" | grep -Eq "(~|\\\$HOME|/Users/[^/]+)/${d}" || continue
  perl -e 'alarm 3; exec @ARGV or exit 127' -- /bin/ls -1 "$HOME/$d" >/dev/null 2>&1
  rc=$?
  # >=128 means killed by a signal; SIGALRM (142) == the open() is wedged on TCC.
  [ "$rc" -ge 128 ] && hung="$hung ~/$d"
done

[ -z "$hung" ] && exit 0

reason="BLOCKED (would hang forever):${hung} is wedged on a pending macOS TCC consent prompt.

This is NOT a permissions error you can retry or work around -- the open() syscall
never returns, the tool call never completes, and THIS SESSION WILL DIE if it runs.
Do not retry, do not try a different command against the same folder, and do not
re-issue it from another session. Tell the owner instead.

FIX (needs the owner at the Mac mini): unlock the console and accept the folder-access
dialogs. That resolves the queued prompt immediately for every waiting session.

CAUSE: Claude Code auto-updates install to a new binary path, which invalidates the
TCC folder grant. Expect this after any update.

Meanwhile, work in ~/code or /tmp."

jq -n --arg r "$reason" \
  '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
exit 0
