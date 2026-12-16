# Tests for zsh-vi-mode.zsh's Ctrl-W: zle::path_word_edge on fixed buffers, then the real key
# typed into an interactive shell from Ari's config through zpty.
# Only runs when OTTO_TEST__ZSH_PLUGINS_ZSH_VI_MODE=true
[[ "$OTTO_TEST__ZSH_PLUGINS_ZSH_VI_MODE" == "true" ]] || return 0

local _pass=0 _fail=0
source "${HOME}/.config/zsh/plugins/log.zsh"

function _t() {
  local name="$1" expected="$2" actual="$3"
  if [[ "$expected" == "$actual" ]]; then
    log::info "PASS: ${name}"
    ((_pass++))
  else
    log::err "FAIL: ${name}"
    print "  expected: $(print -r -- "$expected" | cat -v)"
    print "  actual:   $(print -r -- "$actual" | cat -v)"
    ((_fail++))
  fi
}

source "${HOME}/.config/zsh/plugins/zsh-vi-mode.zsh"

# What Ctrl-W (or the edge function $2) leaves of $1.
function _kept() {
  local REPLY
  "${2:-zle::path_word_edge}" "$1"
  print -rn -- "${1[1,REPLY]}"
}

local _p='ls /Volumes/Li\ Kui/media/books'
_t "trailing slash: one component goes" "${_p}/" "$(_kept "${_p}/ebooks/")"
_t "no trailing slash: one component goes" "${_p}/" "$(_kept "${_p}/ebooks")"
_t "an escaped space stays in its component" 'ls /Volumes/' "$(_kept 'ls /Volumes/Li\ Kui/')"
_t "an escaped space inside the last word" 'ls ' "$(_kept 'ls Li\ Kui')"
_t "a plain word" 'git commit -m ' "$(_kept 'git commit -m hello')"
_t "a word with - and _" 'cd ' "$(_kept 'cd foo-bar_baz')"
_t "trailing blanks go with the word" 'echo ' "$(_kept 'echo a   ')"
_t "a lone slash" 'cd ' "$(_kept 'cd /')"
_t "repeated slashes: the separator before stays" 'cd /a//' "$(_kept 'cd /a//b//')"
_t "the whole buffer" '' "$(_kept 'word')"
_t "an empty buffer" '' "$(_kept '')"
local _s="${_p}/ebooks/" _n
for _n in 1 2 3 4 5; do _s="$(_kept "$_s")"; done
_t "five Ctrl-Ws walk back to the root" 'ls /' "$_s"

local _sw=zle::shell_word_edge
_t "^X^W: the whole path goes" 'ls ' "$(_kept 'ls /Volumes/Li\ Kui/media/books/' $_sw)"
_t "^X^W: trailing blanks go with the word" 'echo a ' "$(_kept 'echo a b  ' $_sw)"
_t "^X^W: the whole buffer" '' "$(_kept '/a/b\ c' $_sw)"
_t "^X^W: an empty buffer" '' "$(_kept '' $_sw)"

# The bindings Ari's own shell ends up with, after zvm's lazy init.
_t "viins ^W and ^X^W are bound" $'"^W" backward-kill-path-word\n"^X^W" backward-kill-shell-word' \
  "$(ZVM_INIT_MODE=sourcing zsh -ic "bindkey -M viins '^W'; bindkey -M viins '^X^W'" 2>/dev/null | tail -2)"

# The key itself, typed into an interactive shell: zvm with this file, fzf::init stubbed.
zmodload zsh/zpty
local _plugin="${HOME}/.config/zsh/plugins/zsh-vi-mode.zsh" _buf _out="" _line
_buf="$(mktemp "${TMPDIR:-/tmp}/zvm_test_buf.XXXXXX")"
zpty -b _cw "zsh -fi"
zpty -w _cw "PS1='READY> '; function fzf::init() { :; }; ZVM_INIT_MODE=sourcing; source ${(q)_plugin}"
# ^Xr saves the line and runs `print REPORTED`. SET''UP and RE''PORTED are spelled split, so only
# their output matches, never the echo of the line that prints them.
zpty -w _cw "function _report() { print -r -- \"\$BUFFER\" > ${(q)_buf}; BUFFER=\"print RE''PORTED\"; zle accept-line }; zle -N _report; bindkey -M viins '^Xr' _report; print SET''UP"
# Type only once zle reads the line: before that, the tty's own werase handles ^W.
function _type() {
  local _n
  for _n in {1..100}; do
    while zpty -r -t _cw _line 2>/dev/null; do _out+="$_line"; done
    [[ "$_out" == *"$1"*READY\>* ]] && break
    sleep 0.1
  done
  _out=""; : > "$_buf"
  zpty -wn _cw "$2"$'\x18r'
  for _n in {1..50}; do [[ -s "$_buf" ]] && break; sleep 0.1; done
}
_type SETUP $'ls /Volumes/Li\\ Kui/media/books/ebooks/\x17'
_t "Ctrl-W typed at the prompt" 'ls /Volumes/Li\ Kui/media/books/' "$(<"$_buf")"
_type REPORTED $'ls /Volumes/Li\\ Kui/media/books/\x18\x17'
_t "Ctrl-X Ctrl-W typed at the prompt" 'ls ' "$(<"$_buf")"
zpty -d _cw
rm -f "$_buf"

print "── ${_pass} passed, ${_fail} failed"
(( _fail == 0 ))
