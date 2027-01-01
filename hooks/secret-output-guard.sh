#!/usr/bin/env bash
# After every command: replace anything that looks like a key, token or password-in-a-URL in the output before Claude sees
# it. Catches what secret-guard.sh can't: a secret inside an API's reply. Only well-known shapes, so normal output is left
# alone. It sees the output of commands that worked, not of other tools or of a command that failed.
# If this script itself fails, the output goes through unchanged.

command -v jq >/dev/null 2>&1 || exit 0
input=$(cat)
tool=$(printf '%s' "$input" | jq -r '.tool_name // empty' 2>/dev/null)
[ "$tool" = "Bash" ] || exit 0

printf '%s' "$input" | jq -c '
  # High-confidence secret token shapes (provider key prefixes, JWTs, private keys, and
  # connection-string credentials). Deliberately specific to avoid false hits.
  # The same shapes as in secret-scan.py: change both.
  ([ "sk-(ant|proj|svcacct|admin)-[A-Za-z0-9_-]{20,}", "\\bsk-[A-Za-z0-9]{20,}",
     "\\b[sr]k_(live|test)_[A-Za-z0-9]{16,}", "\\bwhsec_[A-Za-z0-9+/=]{24,}",
     "gh[pousr]_[A-Za-z0-9]{20,}", "github_pat_[A-Za-z0-9_]{20,}", "glpat-[A-Za-z0-9_-]{20,}",
     "\\bnpm_[A-Za-z0-9]{36}", "\\bhf_[A-Za-z0-9]{30,}", "shp(at|ss|ca|pa)_[0-9a-fA-F]{20,}",
     "(AKIA|ASIA)[0-9A-Z]{16}", "xox[abposr]-[A-Za-z0-9-]{10,}", "hooks\\.slack\\.com/services/T[A-Za-z0-9]+/B[A-Za-z0-9]+/[A-Za-z0-9]{16,}",
     "AIza[A-Za-z0-9_-]{30,}", "GOCSPX-[A-Za-z0-9_-]{20,}", "\\b1//0[A-Za-z0-9_-]{30,}", "\\bops_[A-Za-z0-9_-]{40,}",
     "eyJ[A-Za-z0-9_-]{10,}\\.[A-Za-z0-9_-]{10,}\\.[A-Za-z0-9_-]{10,}",
     "-----BEGIN [A-Z ]*PRIVATE KEY-----[A-Za-z0-9+/=\\s:,-]*?(-----END [A-Z ]*PRIVATE KEY-----|$)",
     "(postgres|postgresql|mysql|mongodb|mongodb\\+srv|redis|amqp|amqps|https?)://[^:@/\\s]*:[^@/\\s]+@"
   ] | join("|") | "(" + . + ")") as $pat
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
