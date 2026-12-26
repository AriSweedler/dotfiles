# step claude_notifications — the Claude Code hooks initialize.sh wires: Notification →
# notification-fire.sh, Stop → stop-fire.sh (a banner at the end of every turn) and the
# PreToolUse headless-Chrome guard; terminal-notifier resolves.
step::declare claude_notifications --group tools \
  --desc "Claude Code hooks wired: Notification → notification-fire.sh, Stop → stop-fire.sh, PreToolUse guard → pretooluse-headless-chrome-guard.sh; terminal-notifier resolves and macOS allows its notifications" \
  --apply "runs ~/.config/claude/bin/initialize.sh: installs terminal-notifier and writes the three hooks into ~/.claude/settings.json"
step::watches claude_notifications '.config/claude/bin/**'

readonly CLAUDE_NOTIFIER_BUNDLE='fr.julienxx.oss.terminal-notifier'

# Prints every command settings.json wires to <event>, one per line, with a leading $HOME, ${HOME}
# or ~ expanded as the shell does when the hook runs: Nix's file spells the home directory $HOME, so
# one file serves every machine.
step::claude_notifications::hook_commands() {
  local event="${1}" settings="${2}"
  jq -r --arg event "${event}" --arg home "${HOME}" \
    '.hooks[$event] // [] | .[].hooks[]?.command // empty | sub("^(\\$HOME|\\$\\{HOME\\}|~)/"; "\($home)/")' \
    "${settings}" 2>/dev/null || true
}

# Prints "on <style>", off, unregistered (no entry for the bundle) or unknown (no usernoted prefs
# file, as in the test world, or an unreadable one). The style is the app's alert style in System
# Settings > Notifications: persistent (flags bit 4: the banner stays until dismissed), temporary
# (bit 3: it leaves after a few seconds) or none. ~/.config/claude/bin/notification-style.sh reads
# the same file with the same bits; change them together.
step::claude_notifications::allowed() {
  local plist="${ARI_DOTFILES_USERNOTED_PLIST:-${HOME}/Library/Group Containers/group.com.apple.usernoted/Library/Preferences/group.com.apple.usernoted.plist}"
  [[ -r "${plist}" ]] || { print -r -- unknown; return 0; }
  python3 -I - "${plist}" "${CLAUDE_NOTIFIER_BUNDLE}" 2>/dev/null <<'PY' || print -r -- unknown
import plistlib, sys
apps = plistlib.load(open(sys.argv[1], "rb")).get("apps", [])
hit = [a for a in apps if a.get("bundle-id") == sys.argv[2]]
flags = hit[0].get("flags", 0) if hit else 0
style = "persistent" if flags >> 4 & 1 else "temporary" if flags >> 3 & 1 else "none"
print("unregistered" if not hit else (f"on {style}" if flags >> 25 & 1 else "off"))
PY
}

check::claude_notifications() {
  local init="${HOME}/.config/claude/bin/initialize.sh" expected="${HOME}/.config/claude/bin/notification-fire.sh"
  local settings="${HOME}/.claude/settings.json"
  if [[ ! -x "${init}" ]]; then
    verdict skip no_initialize -d "init script missing | path='${init}'"
    return 0
  fi
  local current=""
  if [[ -f "${settings}" ]]; then
    current="${"$(step::claude_notifications::hook_commands Notification "${settings}")"%%$'\n'*}"
  fi
  if [[ "${current}" != "${expected}" ]]; then
    verdict fail hook_mismatch -d "hook='${current}' expected='${expected}' settings='${settings}'" -f "${CLI_NAME} apply claude_notifications"
    return 0
  fi
  # The headless-Chrome guard is a second hook initialize.sh wires (PreToolUse, matcher Bash).
  local guard="${HOME}/.config/claude/bin/pretooluse-headless-chrome-guard.sh" guard_hooks
  guard_hooks="$(step::claude_notifications::hook_commands PreToolUse "${settings}" | grep -cxF -- "${guard}" || true)"
  if [[ "${guard_hooks}" != 1 ]]; then
    verdict fail guard_mismatch -d "PreToolUse guard hooks=${guard_hooks} expected=1 | guard='${guard}' settings='${settings}'" -f "${CLI_NAME} apply claude_notifications"
    return 0
  fi
  local stop="${HOME}/.config/claude/bin/stop-fire.sh" stop_hooks
  stop_hooks="$(step::claude_notifications::hook_commands Stop "${settings}" | grep -cxF -- "${stop}" || true)"
  if [[ "${stop_hooks}" != 1 ]]; then
    verdict fail stop_mismatch -d "Stop hooks=${stop_hooks} expected=1 | stop='${stop}' settings='${settings}'" -f "${CLI_NAME} apply claude_notifications"
    return 0
  fi
  if [[ -z "${ARI_DOTFILES_NOTIFIER}" ]] || ! command -v "${ARI_DOTFILES_NOTIFIER}" >/dev/null 2>&1; then
    verdict fail notifier_missing -d "atn (the terminal-notifier shim, ~/.config/bin) not found" -f "${CLI_NAME} apply claude_notifications"
    return 0
  fi
  # macOS can switch terminal-notifier off (System Settings > Notifications); then every banner is
  # dropped silently. usernoted keeps the switch as bit 25 of the app's flags; the file is read
  # only (macOS does not support writing it), so this is a manual fix.
  local allowed
  allowed="$(step::claude_notifications::allowed)"
  case "${allowed}" in
    off)
      verdict fail notifications_off -d "terminal-notifier's notifications are switched off in macOS | bundle='${CLAUDE_NOTIFIER_BUNDLE}'" -f "System Settings > Notifications > terminal-notifier > Allow Notifications" -m
      return 0 ;;
    unregistered)
      verdict warn notifier_unregistered -d "macOS has no notification setting for terminal-notifier yet; it appears after the first banner | bundle='${CLAUDE_NOTIFIER_BUNDLE}'" -f "~/.config/claude/bin/notification-fire.sh test, then allow it when macOS asks; then ~/.config/claude/bin/notification-style.sh for the alert style" -m
      return 0 ;;
  esac
  # The alert style: Ari wants persistent, and only a click in System Settings sets it (no Nix
  # option, no writable file), so it is reported, never judged. notification-style.sh prints the
  # state, the steps for Ari and why an agent cannot do it; the detail names it for whoever reads
  # the healthcheck.
  local style="unknown"
  [[ "${allowed}" == on\ * ]] && style="${allowed#on }"
  verdict ok configured -d "alert style='${style}' (Ari wants persistent; more: ~/.config/claude/bin/notification-style.sh) | hook='${current}' stop='${stop}' guard='${guard}' notifier='${ARI_DOTFILES_NOTIFIER}'"
}

apply::claude_notifications() {
  run_mut "${HOME}/.config/claude/bin/initialize.sh"
}
