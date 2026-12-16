function zvm_config() {
  ZVM_LINE_INIT_MODE="$ZVM_MODE_INSERT"
  ZVM_VI_INSERT_ESCAPE_BINDKEY="jk"
  ZVM_SYSTEM_CLIPBOARD_ENABLED="true"
  ZVM_CLIPBOARD_COPY_CMD=pbcopy
  ZVM_CLIPBOARD_PASTE_CMD=pbpaste
  ZVM_INSERT_MODE_CURSOR=$ZVM_CURSOR_BEAM
  ZVM_NORMAL_MODE_CURSOR=$ZVM_CURSOR_BLOCK
}

# Sets REPLY to how many characters of $1 Ctrl-W keeps: the last path component goes with its
# trailing slashes, or the last word when it has no slash. An escaped space (`My\ Disk`) is part of
# its word.
function zle::path_word_edge() {
  emulate -L zsh
  local s=" $1"   # a leading blank, so s[i-1] always exists
  local -i i=$(( ${#1} + 1 ))
  while (( i > 1 )) && zle::_word_gap "$s" $i; do (( i-- )); done
  while (( i > 1 )) && [[ "${s[i]}" == / ]]; do (( i-- )); done
  # The component was only slashes (`cd /`): keep what is before it.
  if ! { (( i == 1 )) || zle::_word_gap "$s" $i }; then
    while (( i > 1 )) && [[ "${s[i]}" != / ]] && ! zle::_word_gap "$s" $i; do
      [[ "${s[i]}" == [[:space:]] ]] && (( i-- ))   # an escaped space: its backslash goes too
      (( i-- ))
    done
  fi
  REPLY=$(( i - 1 ))
}

# Sets REPLY to how many characters of $1 Ctrl-X Ctrl-W keeps: the whole last shell word goes,
# slashes and escaped spaces included, with the blanks after it.
function zle::shell_word_edge() {
  emulate -L zsh
  local s=" $1"
  local -i i=$(( ${#1} + 1 ))
  while (( i > 1 )) && zle::_word_gap "$s" $i; do (( i-- )); done
  while (( i > 1 )) && ! zle::_word_gap "$s" $i; do (( i-- )); done
  REPLY=$(( i - 1 ))
}

# True when character $2 of $1 is whitespace that no backslash escapes.
function zle::_word_gap() {
  [[ "${1[$2]}" == [[:space:]] && "${1[$2-1]}" != '\' ]]
}

# Kills from the edge function $1 computes on LBUFFER to the cursor, into the kill ring.
function zle::_kill_back_to() {
  local REPLY
  "$1" "$LBUFFER"
  (( REPLY < ${#LBUFFER} )) || return 0
  MARK=$REPLY
  zle kill-region
}

function backward-kill-path-word() { zle::_kill_back_to zle::path_word_edge }
function backward-kill-shell-word() { zle::_kill_back_to zle::shell_word_edge }

function zvm_after_init() {
  fzf::init

  function delete-entire-line {
    zle beginning-of-line
    zle kill-line
  }
  zle -N delete-entire-line
  bindkey -M vicmd 'D' delete-entire-line

  # Replaces zvm's own `^W backward-kill-word`, which counts `/` as part of a word.
  zle -N backward-kill-path-word
  bindkey -M viins '^W' backward-kill-path-word
  zle -N backward-kill-shell-word
  bindkey -M viins '^X^W' backward-kill-shell-word

  # TODO: Can we configure changing the cursor when we enter 'menu select' mode?
}

# The shared flake places it (home.nix); Homebrew's copy is the fallback on a machine not on
# Nix yet.
() {
  local f
  for f in "${XDG_DATA_HOME:-${HOME}/.local/share}/zsh-vi-mode" /opt/homebrew/opt/zsh-vi-mode/share/zsh-vi-mode; do
    [[ -r "${f}/zsh-vi-mode.plugin.zsh" ]] && { source "${f}/zsh-vi-mode.plugin.zsh"; return; }
  done
}
