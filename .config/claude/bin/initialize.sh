#!/usr/bin/env zsh
#
# Idempotent setup for the Claude Code hooks this directory provides:
#   1. Ensures terminal-notifier is installed (via Homebrew).
#   2. Ensures ~/.claude/settings.json's Notification hook points at
#      bin/notification-fire.sh in this directory.
#   3. Ensures ~/.claude/settings.json's Stop hook runs bin/stop-fire.sh, a notification at
#      the end of every turn.
#   4. Ensures ~/.claude/settings.json has a PreToolUse (Bash) hook running
#      bin/pretooluse-headless-chrome-guard.sh, gated to commands that mention
#      --headless.
#
# Safe to re-run. Used by `dotfiles setup` and runnable on demand.

set -u

readonly CLAUDE_SCRIPT_ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
# shellcheck source=/dev/null
. "${CLAUDE_SCRIPT_ROOT}/lib/notification-lib.sh"

# The file itself, not a link to it: on a personal machine ~/.claude/settings.json links to the
# tracked copy, and the mv below would replace the link with a real file.
CLAUDE_SETTINGS="${HOME}/.claude/settings.json"
readonly CLAUDE_SETTINGS="${CLAUDE_SETTINGS:A}"
# Written with a literal $HOME, which the shell expands when the hook runs: that file serves
# machines whose home directories differ.
readonly HOOK_BIN_DIR="${CLAUDE_BIN_DIR/#${HOME}\//\$HOME/}"
readonly NOTIFICATION_SCRIPT="${HOOK_BIN_DIR}/notification-fire.sh"
readonly STOP_SCRIPT="${HOOK_BIN_DIR}/stop-fire.sh"
readonly GUARD_SCRIPT="${HOOK_BIN_DIR}/pretooluse-headless-chrome-guard.sh"
# jq: `same` holds when a hook command is $cmd, whichever way it spells the home directory.
readonly JQ_SAME='def spelled: sub("^(\($home)|\\$\\{HOME\\}|~)/"; "$HOME/"); def same: (.command // "" | spelled) == $cmd;'
# Claude Code only spawns the hook for Bash commands matching this rule, so
# ordinary commands pay nothing for it.
readonly GUARD_IF='Bash(*--headless*)'
# Where the binary NOTIFIER (the logging shim) execs can live: the Nix profiles, then Homebrew's.
# The install check looks past the shim.
readonly NOTIFIER_CANDIDATES=("/etc/profiles/per-user/${USER:-$(id -un)}/bin/terminal-notifier" /run/current-system/sw/bin/terminal-notifier /opt/homebrew/bin/terminal-notifier)

#######################################
# Installs terminal-notifier via Homebrew if no copy is present (the flakes declare it).
# Returns:
#   0 on success, 1 if brew is missing or the install failed.
#######################################
ensure_terminal_notifier() {
  local candidate
  for candidate in "${NOTIFIER_CANDIDATES[@]}"; do
    if [[ -x "${candidate}" ]]; then
      log "terminal-notifier present at ${candidate}"
      return 0
    fi
  done
  log "terminal-notifier missing"
  if ! command -v brew >/dev/null 2>&1; then
    log "brew not found; cannot install terminal-notifier"
    return 1
  fi
  log "installing terminal-notifier via brew"
  brew install terminal-notifier >>"${LOG_FILE}" 2>&1
}

#######################################
# Ensures ${CLAUDE_SETTINGS} has a Notification hook pointing at
# ${NOTIFICATION_SCRIPT}. Creates the file if missing. Uses jq to merge so
# unrelated settings are preserved.
# Returns:
#   0 on success, non-zero on jq failure.
#######################################
ensure_claude_hook() {
  mkdir -p "$(dirname "${CLAUDE_SETTINGS}")"
  if [[ ! -f "${CLAUDE_SETTINGS}" ]]; then
    log "creating ${CLAUDE_SETTINGS}"
    printf '{}\n' >"${CLAUDE_SETTINGS}"
  fi

  local current
  current=$(jq -r '.hooks.Notification[0].hooks[0].command // ""' "${CLAUDE_SETTINGS}" 2>/dev/null || true)
  if jq -e --arg cmd "${NOTIFICATION_SCRIPT}" --arg home "${HOME}" "${JQ_SAME}"' .hooks.Notification[0].hooks[0] // {} | same' "${CLAUDE_SETTINGS}" >/dev/null 2>&1; then
    log "hook already configured"
    return 0
  fi
  log "updating hook: was='${current}' now='${NOTIFICATION_SCRIPT}'"

  local tmp
  tmp=$(mktemp)
  jq --arg cmd "${NOTIFICATION_SCRIPT}" \
    '.hooks.Notification = [{hooks: [{type: "command", command: $cmd}]}]' \
    "${CLAUDE_SETTINGS}" >"${tmp}" && mv "${tmp}" "${CLAUDE_SETTINGS}"
}

#######################################
# Ensures ${CLAUDE_SETTINGS} has a Stop hook running ${STOP_SCRIPT}. Other Stop entries (a
# plugin's, a hand-added one) are kept; an entry for this script is replaced, never doubled.
# Returns:
#   0 on success, non-zero on jq failure.
#######################################
ensure_stop_hook() {
  if [[ "$(jq -r --arg cmd "${STOP_SCRIPT}" --arg home "${HOME}" "${JQ_SAME}"' [.hooks.Stop // [] | .[].hooks[]? | select(same)] | length' "${CLAUDE_SETTINGS}" 2>/dev/null)" == "1" ]]; then
    log "stop hook already configured"
    return 0
  fi
  log "adding stop hook: ${STOP_SCRIPT}"
  local tmp
  tmp=$(mktemp)
  jq --arg cmd "${STOP_SCRIPT}" --arg home "${HOME}" \
    "${JQ_SAME}"' .hooks.Stop = ([.hooks.Stop // [] | .[] | select(any(.hooks[]?; same) | not)] + [{hooks: [{type: "command", command: $cmd}]}])' \
    "${CLAUDE_SETTINGS}" >"${tmp}" && mv "${tmp}" "${CLAUDE_SETTINGS}"
}

#######################################
# Ensures ${CLAUDE_SETTINGS} has a PreToolUse hook (matcher Bash) running
# ${GUARD_SCRIPT}. Other PreToolUse entries are kept; an entry for this script
# is rewritten in place when its shape drifts.
# Returns:
#   0 on success, non-zero on jq failure.
#######################################
ensure_headless_chrome_guard() {
  local want current
  want=$(jq -nc --arg cmd "${GUARD_SCRIPT}" --arg if "${GUARD_IF}" \
    '{matcher: "Bash", hooks: [{type: "command", command: $cmd, if: $if, timeout: 5}]}')
  current=$(jq -c --arg cmd "${GUARD_SCRIPT}" --arg home "${HOME}" \
    "${JQ_SAME}"' [.hooks.PreToolUse // [] | .[] | select(any(.hooks[]?; same))] | first // empty | .hooks[]?.command |= spelled' \
    "${CLAUDE_SETTINGS}" 2>/dev/null || true)
  if [[ "${current}" == "${want}" ]]; then
    log "guard hook already configured"
    return 0
  fi
  log "updating guard hook: was='${current}' now='${want}'"

  local tmp
  tmp=$(mktemp)
  jq --arg cmd "${GUARD_SCRIPT}" --arg home "${HOME}" --argjson want "${want}" \
    "${JQ_SAME}"' .hooks.PreToolUse = ([.hooks.PreToolUse // [] | .[] | select(any(.hooks[]?; same) | not)] + [$want])' \
    "${CLAUDE_SETTINGS}" >"${tmp}" && mv "${tmp}" "${CLAUDE_SETTINGS}"
}

main() {
  log_init
  log "initialize start"
  ensure_terminal_notifier || { log "ensure_terminal_notifier failed"; return 1; }
  ensure_claude_hook || { log "ensure_claude_hook failed"; return 1; }
  ensure_stop_hook || { log "ensure_stop_hook failed"; return 1; }
  ensure_headless_chrome_guard || { log "ensure_headless_chrome_guard failed"; return 1; }
  log "initialize end"
}

main "$@"
