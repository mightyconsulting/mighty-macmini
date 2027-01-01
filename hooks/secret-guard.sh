#!/usr/bin/env bash
# Before every read or command: block reading or printing secrets (.env files, private keys, credentials.json, .netrc,
# 1Password and Keychain values, environment dumps). A backstop, not a wall: it catches common ways a secret ends up in
# a chat by accident, and a command written to get around it can. Templates (*.example), public keys and .ssh/config are
# allowed. If this script itself fails, it lets the call through.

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
    */.op/*|*/.aws/credentials|*/.config/gh/hosts.yml) return 0 ;;
    */.ssh/*)
      case "$base" in
        *.pub|config|known_hosts*|authorized_keys*) return 1 ;;
        *) return 0 ;;
      esac ;;
  esac
  case "$base" in
    *.example|*.sample|*.template|*.dist|*.pub|example.env|sample.env) return 1 ;;   # secret-free
    .env|.env.*|*.env|.envrc) return 0 ;;
    .credentials|*.credentials|credentials.json|.credentials.json) return 0 ;;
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
    # Take out what is fine, so it doesn't trip the checks below: the sanctioned loader (node --env-file=...), secret-free
    # files (templates, *.pub, .ssh/config), process.env in code, changing a file with sed -i, and what prints only names,
    # counts or yes/no (cut -d= -f1, grep -c, -l, -q).
    san=$(printf '%s' "$cmd" \
      | sed -E 's/--env-file[=[:space:]]+[^[:space:]]+//g; s/--exclude(-dir)?[=[:space:]]+[^[:space:]]+/--exclude/g' \
      | sed -E 's/[^[:space:]]*\.(example|sample|template|dist|pub)[^[:space:]]*//g' \
      | sed -E 's/(process|import\.meta|Deno)\.env//g; s#\.ssh/(config|known_hosts|authorized_keys)##g' \
      | sed -E 's/(^|[^[:alnum:]_])sed([[:space:]]+-[[:alnum:]]+)*[[:space:]]+-i/\1EDIT/g' \
      | sed -E "s/(^|[^[:alnum:]_])cut[[:space:]]+-d[[:space:]]*[\"']?=[\"']?[[:space:]]+-f[[:space:]]*1([[:space:]])/\1NAMES\2/g" \
      | sed -E 's/(^|[^[:alnum:]_])(grep|egrep|fgrep|rg)[[:space:]]+-[[:alnum:]]*[clq]/\1COUNT/g')

    plain='cat|tac|nl|head|tail|less|more|strings|xxd|od|hexdump|base64|bat|fold|rev|column|paste'
    readers="${plain}|grep|egrep|fgrep|rg|sed|awk|gawk|cut|sort|uniq|diff|comm|jq|yq"
    secrets='\.env([^[:alpha:]]|rc|$)|\.pem|\.pfx|\.p12|\.credentials|credentials\.json|\.npmrc|\.pypirc|\.netrc|id_rsa|id_dsa|id_ecdsa|id_ed25519|\.op/|\.aws/credentials|gh/hosts\.yml'
    if printf '%s' "$san" | grep -Eq "\b(${readers})\b[^|;&]*(${secrets})|\b(${plain})\b[^|;&]*(\.ssh/[[:alnum:]_]|\.key([[:space:]\"';|&)]|$))"; then
      deny "Blocked: dumping a secret-bearing file (.env*/.pem/SSH key/.credentials/.npmrc/...) via a reader (cat/grep/sed/awk/head/...). Load env secrets with 'node --env-file=<file>'; edit with 'sed -i'; for the names in it: cut -d= -f1 <file>; never print values."
    fi
    # An older version of the same file, out of git.
    if printf '%s' "$san" | grep -Eq "\bgit\b[^|;&]*[[:space:]](show|diff|cat-file|blame|grep|log[^|;&]*[[:space:]](-p|--patch))[[:space:]][^|;&]*(${secrets})"; then
      deny "Blocked: this prints a secret-bearing file out of git. To see whether it was ever committed: git log --oneline -- <file>."
    fi
    # Searching a whole folder for words like token or password prints the lines from its .env files too.
    if printf '%s' "$san" | grep -Eiq '\b(grep|egrep|fgrep)[[:space:]]+(-[a-z]+[[:space:]]+)*-[a-z]*r[a-z]*\b[^|;&]*(api_?key|secret|token|passw)' \
      && ! printf '%s' "$san" | grep -Eq -e '--(include|exclude)|[[:space:]]-[a-zA-Z]*[lLcq][a-zA-Z]*[[:space:]]'; then
      deny "Blocked: a search through every file for a word like token or password also prints the lines in .env files. Add --exclude='.env*', or -l for only the file names."
    fi
    # A one-line script that prints the environment, or one secret in it.
    named='[^[:space:],)]*(key|token|secret|passw|credential)[a-z0-9_]*'
    if printf '%s' "$cmd" | grep -Eiq "(console\.(log|error|table|dir)|print|puts)\([[:space:]]*((json\.stringify|json\.dumps|dict)\([[:space:]]*)?(process\.env|os\.environ)([[:space:]]*[,)]|${named}[]\"')]*[[:space:]]*\))" \
      || printf '%s' "$cmd" | grep -Eiq "\b(node|bun)\b[^|;&]*[[:space:]](-p|-pe|--print)[[:space:]]+[\"']?process\.env([\"'[:space:]]|$|[.[]${named}[]\"']*([[:space:]]|$))"; then
      deny "Blocked: this prints values from the environment. Print only the names (Object.keys), or whether one is there (!!process.env.NAME)."
    fi
    # 1Password / Keychain value-printing forms. `op run -- <cmd>` (injects into a child process,
    # prints nothing) and `op item list/get` without --reveal or json stay allowed.
    if printf '%s' "$cmd" | grep -Eq '(^|[|;&(/`"[:space:]])op([[:space:]]+--?[a-z-]+([=[:space:]][^[:space:]]+)?)*[[:space:]]+read\b'; then
      deny "Blocked: 'op read' prints a secret value. Use 'op run -- <command>' so the value goes into the process environment, never to output."
    fi
    if printf '%s' "$cmd" | grep -Eq '(^|[|;&(/`"[:space:]])(op|op-sa)[[:space:]]([^|;&]*[[:space:]])?((item[[:space:]]+get|inject)\b[^|;&]*--reveal|item[[:space:]]+get\b[^|;&]*--format[=[:space:]]*.?json)'; then
      deny "Blocked: '--reveal' and '--format json' print secret values. Use 'op run -- <command>'. For the names of an item's fields: ~/system/bin/op-sa fields <item>."
    fi
    # The same for Bitwarden, Proton Pass and Dashlane.
    if printf '%s' "$cmd" | grep -Eq '(^|[|;&(/[:space:]])(bws[[:space:]]([^|;&]*[[:space:]])?secret[[:space:]]+(get|list|edit)|bw[[:space:]]+(get|list|export)|pass-cli[[:space:]]+(item[[:space:]]+(view|get|read)|run[[:space:]][^|;&]*--no-masking)|dcli[[:space:]]+(read|password|p))([[:space:]]|$)'; then
      deny "Blocked: this prints secret values. Use the password manager's own run command, so the value goes into the program and never to output."
    fi
    if printf '%s' "$cmd" | grep -Eq 'security[[:space:]]+find-(generic|internet)-password\b[^|;&]*[[:space:]]-[a-z]*w\b'; then
      deny "Blocked: 'security find-*-password -w' prints a Keychain secret. Read it inside a script that uses it without printing (e.g. node execFileSync into a variable)."
    fi
    if printf '%s' "$cmd" | grep -Eq '(^|[|;&[:space:]])printenv\b'; then
      deny "Blocked: 'printenv' prints environment values. Verify by key-presence/count, never by printing values."
    fi
    if printf '%s' "$cmd" | grep -Eq '(^|[|;&[:space:]])env[[:space:]]*($|[|>])|(^|[;&|])[[:space:]]*((export|declare|typeset)[[:space:]]+-p\b|(set|export)[[:space:]]*($|[|>]))'; then
      deny "Blocked: this dumps all environment values to output."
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
    if [ "$gmode" = "content" ] && printf '%s' "$gglob" | grep -Eq '\.env|\.pem|\.key$|\.credentials|credentials\.json|\.npmrc|\.pypirc'; then
      if ! printf '%s' "$gglob" | grep -Eiq '(example|sample|template|dist)'; then
        deny "Blocked: content-mode Grep scoped to secret files can print secret values."
      fi
    fi
    ;;
esac

exit 0
