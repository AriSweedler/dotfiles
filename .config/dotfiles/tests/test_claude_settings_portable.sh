#!/usr/bin/env bash
# The personal tier's Claude Code settings serve macOS and NixOS from one file, so no hook command
# may name a home directory: each says $HOME. Claude Code expands $HOME when it rewrites the file,
# and accepting that rewrite breaks every hook on a machine whose home differs.
set -u
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SETTINGS="${ORIG_CONFIG_DIR}/dotfiles/nix/personal/claude-settings.json"

# Every hook command in the settings on stdin that names an absolute home directory, one per line.
home_paths() {
  jq -r '[.hooks[]?[]?.hooks[]?.command] | .[] | select(test("/Users/|/home/"))'
}

assert_file "the settings file exists" "${SETTINGS}"
assert_eq "the settings file is JSON" 0 "$(jq -e . "${SETTINGS}" > /dev/null; echo $?)"
assert_eq "no hook command names a home directory" "" "$(home_paths < "${SETTINGS}")"
# shellcheck disable=SC2016  # the literal $HOME, as the settings file spells it
assert_contains "the guard hook says \$HOME" \
  "$(jq -r '.hooks.PreToolUse[].hooks[].command' "${SETTINGS}")" \
  '$HOME/.config/claude/bin/pretooluse-headless-chrome-guard.sh'

# The $HOME commands work under any home: a stand-in home laid out as home-manager lays out a real
# one (~/.config/claude linked whole to the clone, ~/.claude/skills/* linked to the tier's skills),
# and each command run through /bin/sh, as Claude Code runs a hook.
CLONE="$(cd "${ORIG_CONFIG_DIR}/.." && pwd)"
FAKE_HOME="$(mktemp -d "$(cd "${TMPDIR:-/tmp}" && pwd)/claude-settings-home.XXXXXX")" || abort "mktemp failed"
trap 'rm -rf "${FAKE_HOME}"' EXIT
mkdir -p "${FAKE_HOME}/.config" "${FAKE_HOME}/.claude"
ln -s "${CLONE}/.config/claude" "${FAKE_HOME}/.config/claude"
ln -s "${CLONE}/.config/claude/skills" "${FAKE_HOME}/.claude/skills"

# The script a hook command runs once /bin/sh expands it: its first absolute word.
hook_script() {
  # shellcheck disable=SC2016  # expanded by the inner sh, under the stand-in HOME
  HOME="${FAKE_HOME}" /bin/sh -c 'set -- '"$1"'; for w; do case "$w" in /*) printf "%s\n" "$w"; exit;; esac; done'
}

while IFS= read -r cmd; do
  script="$(hook_script "${cmd}")"
  assert_contains "${cmd%% --*} expands into the stand-in home" "${script}" "${FAKE_HOME}/"
  assert_file "${cmd%% --*} resolves to a file" "${script}"
done < <(jq -r '.hooks[][].hooks[].command' "${SETTINGS}")

guard="$(jq -r '.hooks.PreToolUse[].hooks[].command' "${SETTINGS}")"
run_guard() {
  jq -nc --arg c "$1" '{tool_name:"Bash",tool_input:{command:$c}}' \
    | HOME="${FAKE_HOME}" /bin/sh -c "${guard}" 2> /dev/null
  echo $?
}
assert_eq "the guard, run as a hook, blocks headless Chrome.app" 2 \
  "$(run_guard 'open -a "Google Chrome" --args --headless')"
assert_eq "the guard, run as a hook, allows everything else" 0 "$(run_guard 'ls --headless')"

# initialize.sh (dotfiles apply claude_notifications) on a linked settings file: it leaves wired
# hooks alone, and writes a missing one through the link, spelled $HOME. A brew that fails keeps
# it from installing anything, so this needs a terminal-notifier already here.
if [[ -x "/etc/profiles/per-user/$(id -un)/bin/terminal-notifier" || -x /opt/homebrew/bin/terminal-notifier ]]; then
  mkdir -p "${FAKE_HOME}/stubs" "${FAKE_HOME}/.config/zsh"
  printf '#!/bin/sh\nexit 1\n' > "${FAKE_HOME}/stubs/brew"
  chmod +x "${FAKE_HOME}/stubs/brew"
  ln -s "${CLONE}/.config/zsh/plugins" "${FAKE_HOME}/.config/zsh/plugins"
  linked="${FAKE_HOME}/tracked.json"
  ln -s "${linked}" "${FAKE_HOME}/.claude/settings.json"
  init() { HOME="${FAKE_HOME}" PATH="${FAKE_HOME}/stubs:${PATH}" "${FAKE_HOME}/.config/claude/bin/initialize.sh" > /dev/null 2>&1; echo $?; }

  cp "${SETTINGS}" "${linked}"
  assert_eq "initialize.sh accepts the shipped settings" 0 "$(init)"
  assert_eq "initialize.sh leaves wired \$HOME hooks unchanged" "$(cat "${SETTINGS}")" "$(cat "${FAKE_HOME}/.claude/settings.json")"

  jq 'del(.hooks.Notification, .hooks.Stop, .hooks.PreToolUse)' "${SETTINGS}" > "${linked}"
  assert_eq "initialize.sh wires the missing hooks" 0 "$(init)"
  assert_eq "settings.json is still a link" yes "$([[ -L "${FAKE_HOME}/.claude/settings.json" ]] && echo yes || echo no)"
  assert_eq "the wired hooks equal the shipped ones" "$(jq -S .hooks "${SETTINGS}")" "$(jq -S .hooks "${linked}")"
fi

# The check itself catches the rewrite Claude Code makes. No world: this suite reads one file and
# runs on any OS.
expanded="$(jq '.hooks.Stop[0].hooks[0].command = "/Users/someone/.config/claude/bin/stop-fire.sh"' "${SETTINGS}")"
assert_eq "an expanded home path is caught" \
  "/Users/someone/.config/claude/bin/stop-fire.sh" "$(home_paths <<< "${expanded}")"

report
