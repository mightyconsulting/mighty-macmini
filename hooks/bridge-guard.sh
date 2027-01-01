#!/usr/bin/env bash
# Before every command or edit: never take down the bridge. Every session on this Mini runs through it, so stopping or
# reloading it ends the conversation that did it, mid-sentence. Looking at it (launchctl print, list) is fine, and so is
# managing any other service. If this script itself fails, it lets the command through.

input=$(cat)
command -v jq >/dev/null 2>&1 || exit 0

deny() {
  jq -n --arg r "$1" \
    '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
  exit 0
}

tool=$(printf '%s' "$input" | jq -r '.tool_name // empty' 2>/dev/null)
[ -z "$tool" ] && exit 0

BRIDGE='com\.mighty\.bridge'

case "$tool" in
  Edit|Write|NotebookEdit)
    fp=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty' 2>/dev/null)
    [ -z "$fp" ] && exit 0
    if printf '%s' "$fp" | grep -Eq "$BRIDGE"; then
      deny "Blocked: editing a remote-control bridge launchd plist would take the bridge down on next load, killing every session on this machine including this one. Bridge changes happen only from a hands-on terminal at the Mini."
    fi
    ;;
  Bash)
    cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null)
    [ -z "$cmd" ] && exit 0

    # Any launchctl verb that changes the bridge, or a script that does (those are for a person in Terminal).
    if printf '%s' "$cmd" | grep -Eq "launchctl[[:space:]]+(bootout|bootstrap|kickstart|kill|load|unload|remove|stop|start|enable|disable)[^|;&]*${BRIDGE}|restart-bridge\.sh|bridge-app[\"']?[[:space:]]+(on|off)([^a-z]|$)|setup\.sh[\"']?[[:space:]]+remove"; then
      deny "Blocked: this takes the remote-control bridge down and kills the live session (this one). Other launchctl service management is allowed -- just not com.mighty.bridge."
    fi

    # Domain-wide launchctl verbs take the bridge down as collateral damage.
    if printf '%s' "$cmd" | grep -Eq 'launchctl[[:space:]]+(bootout|kickstart|unload|remove|disable)([[:space:]]+-[a-z]+)*[[:space:]]+["'\'']?(gui|user|login|system)/([0-9]+|\$\(id -u\)|`id -u`|\$\{?E?UID\}?)/?["'\'']?[[:space:]]*($|[|;&>)])'; then
      deny "Blocked: a domain-wide launchctl verb (bootout/kickstart on a whole gui/<uid> or user/<uid> domain) takes the remote-control bridge down with everything else, killing this session. Target a specific non-bridge service instead."
    fi

    # kill / pkill aimed at the bridge by name. A sign-in that waits (claude auth login) is not the bridge.
    named=$(printf '%s' "$cmd" | sed 's/claude auth login//g')
    if printf '%s' "$named" | grep -Eiq "((pkill|killall)|\bkill\b[^;&]*\b(pgrep|ps)\b)[^;&]*(remote-control|${BRIDGE}|claude[- ]bridge|[[:space:]\"'/]claude[\"']?([[:space:])|]|$))"; then
      deny "Blocked: killing the remote-control bridge process ends this session. Bridge restarts happen only from a hands-on terminal at the Mini."
    fi
    # ...or by its number.
    if printf '%s' "$cmd" | grep -Eq '\bkill\b[^|;&]*[0-9]'; then
      pid=$(launchctl list 2>/dev/null | awk '$3=="com.mighty.bridge" && $1!="-" {print $1}')
      if [ -n "$pid" ] && printf '%s' "$cmd" | grep -Eq "\bkill\b[^|;&]*[[:space:]]-?${pid}([^0-9]|$)"; then
        deny "Blocked: process $pid is the remote-control bridge. Killing it ends every session, this one included."
      fi
    fi

    # Editing the plists via a shell redirect / sed -i / tee / rm.
    if printf '%s' "$cmd" | grep -Eq "(sed[^|;&]*-i|tee|rm|mv|cp|>)[^|;&]*${BRIDGE}[^|;&]*\.plist"; then
      deny "Blocked: modifying or removing a remote-control bridge launchd plist takes the bridge down on next load, killing every session. Bridge changes happen only from a hands-on terminal."
    fi
    ;;
esac

exit 0
