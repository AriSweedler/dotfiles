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

# What Ctrl-W leaves of $1.
function _kept() {
  local REPLY
  zle::path_word_edge "$1"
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

# The binding Ari's own shell ends up with, after zvm's lazy init.
_t "viins ^W is bound to it" '"^W" backward-kill-path-word' \
  "$(ZVM_INIT_MODE=sourcing zsh -ic "bindkey -M viins '^W'" 2>/dev/null | tail -1)"

# The key itself, typed into an interactive shell: zvm with this file, fzf::init stubbed.
zmodload zsh/zpty
local _plugin="${HOME}/.config/zsh/plugins/zsh-vi-mode.zsh" _buf _out="" _line
_buf="$(mktemp "${TMPDIR:-/tmp}/zvm_test_buf.XXXXXX")"
zpty -b _cw "zsh -fi"
zpty -w _cw "PS1='READY> '; function fzf::init() { :; }; ZVM_INIT_MODE=sourcing; source ${(q)_plugin}"
# SET''UP is spelled split so the echo of this line does not match.
zpty -w _cw "function _report() { print -r -- \"\$BUFFER\" > ${(q)_buf}; BUFFER=; zle accept-line }; zle -N _report; bindkey -M viins '^Xr' _report; print SET''UP"
# Type only once zle reads the line: before that, the tty's own werase handles ^W.
for _n in {1..100}; do
  while zpty -r -t _cw _line 2>/dev/null; do _out+="$_line"; done
  [[ "$_out" == *SETUP*READY\>* ]] && break
  sleep 0.1
done
zpty -wn _cw $'ls /Volumes/Li\\ Kui/media/books/ebooks/\x17\x18r'
for _n in {1..50}; do [[ -s "$_buf" ]] && break; sleep 0.1; done
zpty -d _cw
_t "Ctrl-W typed at the prompt" 'ls /Volumes/Li\ Kui/media/books/' "$(<"$_buf")"
rm -f "$_buf"

print "── ${_pass} passed, ${_fail} failed"
(( _fail == 0 ))
