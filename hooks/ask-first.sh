#!/usr/bin/env bash
# PermissionDenied hook: reinforce the hard rule that a denial means
# "ask the user for explicit permission to do it myself", never offload.
printf '%s' '{"hookSpecificOutput":{"hookEventName":"PermissionDenied","additionalContext":"that action was just denied by the permission gate. STOP and explicitly ask the user for permission to perform it yourself, stating the exact action and target. Do NOT suggest the user do it themselves as the primary path: a self-service alternative is allowed only as a secondary option after asking, never instead of asking."}}'
