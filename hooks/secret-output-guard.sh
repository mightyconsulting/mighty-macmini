#!/usr/bin/env bash
# After every command: replace anything that looks like a key, token or password-in-a-URL in the output before Claude sees
# it. Catches what secret-guard.sh can't: a secret inside an API's reply. Only well-known shapes, so normal output is left
# alone. If this script itself fails, the output goes through unchanged.

command -v jq >/dev/null 2>&1 || exit 0
input=$(cat)
tool=$(printf '%s' "$input" | jq -r '.tool_name // empty' 2>/dev/null)
[ "$tool" = "Bash" ] || exit 0

printf '%s' "$input" | jq -c '
  # High-confidence secret token shapes (provider key prefixes, JWTs, and
  # connection-string credentials). Deliberately specific to avoid false hits.
  "(sk-ant-[A-Za-z0-9_-]{20,}|sk-[A-Za-z0-9]{20,}|sk_live_[A-Za-z0-9]{16,}|sk_test_[A-Za-z0-9]{16,}|rk_live_[A-Za-z0-9]{16,}|gh[posru]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|ASIA[0-9A-Z]{16}|xox[baprs]-[A-Za-z0-9-]{10,}|AIza[A-Za-z0-9_-]{30,}|eyJ[A-Za-z0-9_-]{10,}\\.[A-Za-z0-9_-]{10,}\\.[A-Za-z0-9_-]{10,}|(postgres|postgresql|mysql|mongodb|mongodb\\+srv|redis|amqp|https?)://[^:@/\\s]+:[^@/\\s]+@)" as $pat
  | def redact: if type=="string" then gsub($pat; "***REDACTED-SECRET***") else . end;
    (.tool_response.stdout // "") as $o
  | (.tool_response.stderr // "") as $e
  | ($o | redact) as $ro
  | ($e | redact) as $re
  | if ($ro != $o) or ($re != $e)
    then {hookSpecificOutput:{hookEventName:"PostToolUse",
          updatedToolOutput:(.tool_response + {stdout:$ro, stderr:$re})}}
    else empty end
' 2>/dev/null || exit 0
exit 0
