# op-shell.zsh: make 1Password pointer env files transparent in session shells.
# Sourced from ~/.zprofile.
#
# Credential env files hold `KEY=op://…` pointers (first line "# 1PASSWORD-POINTERS"). These
# wrappers notice when a command would load such a file and run it through `op-env`, which resolves
# the pointers into that process only. The command Claude writes (and the safety check reviews) is
# unchanged: `node --env-file=X script.mjs` keeps working exactly as documented everywhere.
#
#   node  --env-file=F / --env-file-if-exists=F   → wrapped with F
#   npm / npx / pnpm / tsx / next                 → wrapped with the nearest .env.local / .env
#                                                    (walking up from $PWD) that holds pointers
# OP_ENV_ACTIVE stops double-wrapping in nested shells. Non-pointer files behave exactly as before.

_op_is_ptr() {
  local f="$1" first
  [[ -f "$f" ]] || return 1
  IFS= read -r first < "$f" 2>/dev/null || return 1
  [[ "$first" == "# 1PASSWORD-POINTERS"* ]]
}

_op_expand() { local p="$1"; p="${p/#\~/$HOME}"; p="${p/#\$HOME/$HOME}"; print -r -- "$p"; }

_op_project_files() {
  # Nearest directory (from $PWD up to $HOME) with .env.local or .env holding pointers.
  local d="$PWD" out=()
  while [[ "$d" == "$HOME"/* ]]; do
    _op_is_ptr "$d/.env" && out+=("--env-file=$d/.env")
    _op_is_ptr "$d/.env.local" && out+=("--env-file=$d/.env.local")
    (( ${#out} )) && break
    d="${d:h}"
  done
  print -r -- "${out[@]}"
}

node() {
  local a prev="" f files=()
  for a in "$@"; do
    f=""
    case "$a" in
      --env-file=*|--env-file-if-exists=*) f="${a#*=}" ;;
      *) [[ "$prev" == --env-file || "$prev" == --env-file-if-exists ]] && f="$a" ;;
    esac
    if [[ -n "$f" ]]; then f="$(_op_expand "$f")"; _op_is_ptr "$f" && files+=("--env-file=$f"); fi
    prev="$a"
  done
  if (( ${#files} )) && [[ -z "$OP_ENV_ACTIVE" ]]; then
    OP_ENV_ACTIVE=1 "$HOME/system/bin/op-env" "${files[@]}" -- "$(whence -p node)" "$@"
  else
    command node "$@"
  fi
}

_op_wrap_project() {
  local cmd="$1"; shift
  local files; files=(${(z)"$(_op_project_files)"})
  if (( ${#files} )) && [[ -z "$OP_ENV_ACTIVE" ]]; then
    OP_ENV_ACTIVE=1 "$HOME/system/bin/op-env" "${files[@]}" -- "$(whence -p "$cmd")" "$@"
  else
    command "$cmd" "$@"
  fi
}
npm()  { _op_wrap_project npm  "$@"; }
npx()  { _op_wrap_project npx  "$@"; }
pnpm() { _op_wrap_project pnpm "$@"; }
tsx()  { _op_wrap_project tsx  "$@"; }
