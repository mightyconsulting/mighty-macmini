#!/usr/bin/env bash
# Before every read or command: block reading or printing secrets (.env files, private keys, credentials.json, .netrc,
# 1Password and Keychain values, environment dumps). A backstop, not a wall: it catches the usual ways a secret ends up in
# a chat. Templates (*.example), public keys and .ssh/config are allowed. If this script itself fails, it lets the call through.

input=$(cat)
command -v jq >/dev/null 2>&1 || exit 0   # no jq -> fail open
tool=$(printf '%s' "$input" | jq -r '.tool_name // empty' 2>/dev/null)
[ -z "$tool" ] && exit 0

deny() {
  jq -n --arg r "$1" \
    '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
  exit 0
}

# is_secret_path PATH -> return 0 (true) if the path denotes a secret-bearing
# file. Public/template/config files are explicitly NOT secret.
is_secret_path() {
  local path="$1" base="${1##*/}"
  # Inside an .ssh dir: private keys are secret; .pub/config/known_hosts/
  # authorized_keys are not.
  case "$path" in
    */.ssh/*)
      case "$base" in
        *.pub|config|known_hosts*|authorized_keys*) return 1 ;;
        *) return 0 ;;
      esac ;;
  esac
  case "$base" in
    *.example|*.sample|*.template|*.dist|*.pub) return 1 ;;   # secret-free
    .env|.env.*) return 0 ;;
    .credentials|*.credentials|credentials.json) return 0 ;;
    .npmrc|.pypirc|.netrc) return 0 ;;
    *.pem|*.key|*.pfx|*.p12) return 0 ;;
    id_rsa|id_dsa|id_ecdsa|id_ed25519) return 0 ;;
  esac
  return 1
}

case "$tool" in
  Read)
    fp=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty' 2>/dev/null)
    if [ -n "$fp" ] && is_secret_path "$fp"; then
      deny "Blocked: reading ${fp##*/} is prohibited: secret files must never be read into chat. Load env files with 'node --env-file=<file>' into process.env and verify by key-presence/count or sha256, never by reading values. Edit env files with 'sed -i'."
    fi
    ;;
  Bash)
    cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null)
    # Strip the sanctioned loader (node --env-file=...) and secret-free files
    # (templates, *.pub) so they don't trip the value-printing reader check below.
    san=$(printf '%s' "$cmd" \
      | sed -E 's/--env-file[=[:space:]]+[^[:space:]]+//g' \
      | sed -E 's/[^[:space:]]*\.(example|sample|template|dist|pub)[^[:space:]]*//g')

    readers='cat|tac|nl|grep|egrep|fgrep|rg|head|tail|less|more|strings|xxd|od|hexdump|base64'
    secrets='\.env|\.pem|\.pfx|\.p12|\.credentials|credentials\.json|\.npmrc|\.pypirc|\.netrc|id_rsa|id_dsa|id_ecdsa|id_ed25519'
    if printf '%s' "$san" | grep -Eq "\b(${readers})\b[^|;&]*(${secrets})"; then
      deny "Blocked: dumping a secret-bearing file (.env*/.pem/SSH key/.credentials/.npmrc/...) via a reader (cat/grep/head/tail/strings/...). Load env secrets with 'node --env-file=<file>'; edit with 'sed -i'; never print values."
    fi
    # 1Password / Keychain value-printing forms. `op run -- <cmd>` (injects into a child process,
    # prints nothing) and `op item list/get` without --reveal stay allowed.
    if printf '%s' "$cmd" | grep -Eq '(^|[|;&[:space:]])op[[:space:]]+read\b'; then
      deny "Blocked: 'op read' prints a secret value. Use 'op run -- <command>' so the value goes into the process environment, never to output."
    fi
    if printf '%s' "$cmd" | grep -Eq '(^|[|;&[:space:]])op[[:space:]]+(item[[:space:]]+get|inject)\b[^|;&]*--reveal'; then
      deny "Blocked: '--reveal' prints secret values. Use 'op run -- <command>'."
    fi
    # The same for Bitwarden, Proton Pass and Dashlane.
    if printf '%s' "$cmd" | grep -Eq '(^|[|;&(/[:space:]])(bws[[:space:]]([^|;&]*[[:space:]])?secret[[:space:]]+(get|list|edit)|bw[[:space:]]+(get|list|export)|pass-cli[[:space:]]+(item[[:space:]]+(view|get|read)|run[[:space:]][^|;&]*--no-masking)|dcli[[:space:]]+(read|password|p))([[:space:]]|$)'; then
      deny "Blocked: this prints secret values. Use the password manager's own run command, so the value goes into the program and never to output."
    fi
    if printf '%s' "$cmd" | grep -Eq 'security[[:space:]]+find-(generic|internet)-password\b[^|;&]*[[:space:]]-w\b'; then
      deny "Blocked: 'security find-*-password -w' prints a Keychain secret. Read it inside a script that uses it without printing (e.g. node execFileSync into a variable)."
    fi
    if printf '%s' "$cmd" | grep -Eq '(^|[|;&[:space:]])printenv\b'; then
      deny "Blocked: 'printenv' prints environment values. Verify by key-presence/count, never by printing values."
    fi
    if printf '%s' "$cmd" | grep -Eq '(^|[|;&[:space:]])env[[:space:]]*($|[|>])'; then
      deny "Blocked: bare 'env' dumps all environment values to output."
    fi
    if printf '%s' "$cmd" | grep -Eiq '\b(echo|printf)\b[^|;&]*\$\{?[a-z_]*(secret|token|key|password|passwd|credential|database_url|access|api_?key|private|service_role)'; then
      deny "Blocked: echoing a secret-bearing variable prints its value. Verify by key-presence/count instead."
    fi
    ;;
  Grep)
    gpath=$(printf '%s' "$input" | jq -r '.tool_input.path // empty' 2>/dev/null)
    gglob=$(printf '%s' "$input" | jq -r '.tool_input.glob // empty' 2>/dev/null)
    gmode=$(printf '%s' "$input" | jq -r '.tool_input.output_mode // empty' 2>/dev/null)
    if [ -n "$gpath" ] && is_secret_path "$gpath"; then
      deny "Blocked: Grep on ${gpath##*/} can print secret values to chat."
    fi
    # Content-mode Grep scoped to secret files via glob would print matching lines.
    if [ "$gmode" = "content" ] && printf '%s' "$gglob" | grep -Eq '\.env|\.pem|\.credentials|\.npmrc|\.pypirc'; then
      if ! printf '%s' "$gglob" | grep -Eiq '(example|sample|template|dist)'; then
        deny "Blocked: content-mode Grep scoped to secret files can print secret values."
      fi
    fi
    ;;
esac

exit 0
