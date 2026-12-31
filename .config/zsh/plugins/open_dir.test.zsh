# Tests for open_dir.zsh. `open` is a stub that records its arguments: Finder is never touched.
# Only runs when OTTO_TEST__ZSH_PLUGINS_OPEN_DIR=true
[[ "$OTTO_TEST__ZSH_PLUGINS_OPEN_DIR" == "true" ]] || return 0

local _pass=0 _fail=0
local _plugins="${${(%):-%x}:A:h}"
source "${_plugins}/log.zsh"
source "${_plugins}/open_link.zsh"
source "${_plugins}/open_dir.zsh"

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

local _dir
_dir="$(mktemp -d /tmp/open-dir-test.XXXXX)"
mkdir -p "${_dir}/a folder" "${_dir}/Fake.app"
: > "${_dir}/a folder/note.txt"
function open() { print -r -- "${(j:|:)@}" > "${_dir}/opened"; }

# Input: text. Output: the path, or "declined".
function _p() { open_dir::path_from "$1" || print declined; }

_t "tilde" "${HOME}/Desktop" "$(_p '~/Desktop')"
_t "tilde alone" "${HOME}" "$(_p '~')"
_t '$HOME' "${HOME}/Desktop" "$(_p '$HOME/Desktop')"
_t '${HOME}' "${HOME}/Desktop" "$(_p '${HOME}/Desktop')"
_t "absolute" "/usr/local" "$(_p '/usr/local')"
_t "surrounding whitespace is trimmed" "${HOME}/x" "$(_p $'  ~/x\n')"
_t "spaces inside are kept" "${HOME}/a b/c" "$(_p '~/a b/c')"
_t "double quotes" "${HOME}/a b" "$(_p '"$HOME/a b"')"
_t "single quotes" "${HOME}/a b" "$(_p "'~/a b'")"

local _v _default
for _v _default in XDG_CONFIG_HOME .config XDG_DATA_HOME .local/share XDG_STATE_HOME .local/state XDG_CACHE_HOME .cache; do
  _t "\$${_v} set" "/xdg/z" "$(export ${_v}=/xdg; _p "\$${_v}/z")"
  _t "\${${_v}} set" "/xdg/z" "$(export ${_v}=/xdg; _p "\${${_v}}/z")"
  _t "\$${_v} unset takes its default" "${HOME}/${_default}/z" "$(unset ${_v}; _p "\$${_v}/z")"
done
_t "XDG_RUNTIME_DIR set" "/run/z" "$(export XDG_RUNTIME_DIR=/run; _p '$XDG_RUNTIME_DIR/z')"
_t "XDG_RUNTIME_DIR unset declines: it has no default" "declined" "$(unset XDG_RUNTIME_DIR; _p '$XDG_RUNTIME_DIR/z')"

_t "a variable off the list declines" "declined" "$(_p '$PATH/x')"
_t "an XDG list variable declines" "declined" "$(_p '$XDG_DATA_DIRS')"
_t "a longer variable name is not HOME" "declined" "$(_p '$HOMEBREW/x')"
_t "an unclosed brace declines" "declined" "$(_p '${HOME/x')"
_t "a command substitution declines" "declined" "$(_p "\$(touch ${_dir}/pwned)")"
_t "one later in the path stays literal" "${HOME}/\$(touch ${_dir}/pwned)\`id\`\$PATH" "$(_p "~/\$(touch ${_dir}/pwned)\`id\`\$PATH")"
_t "and nothing ran" "0" "$([[ -e "${_dir}/pwned" ]] && print 1 || print 0)"
_t "another user's home declines" "declined" "$(_p '~root/x')"
_t "relative path declines" "declined" "$(_p 'src/main.zsh')"
_t "two lines decline" "declined" "$(_p $'~/a\n~/b')"
_t "empty declines" "declined" "$(_p '')"
_t "a URL is open-link's" "declined" "$(_p '/see https://x.io/a')"

local _s
for _s in '~/Desktop/pps-radar' '$HOME/github.com/o/r' '${XDG_CONFIG_HOME}/zsh' '/tmp/example.com'; do
  _t "open-link declines ${_s}" "1" "$(open_link --check "${_s}"; print -- $?)"
  _t "--check accepts ${_s} silently" "0:" "$(open_dir --check "${_s}" 2>&1; print -n -- "$?:")"
done
_t "--check declines junk silently" "1:" "$(open_dir --check 'junk' 2>&1; print -n -- "$?:")"
_t "--check accepts a missing path" "0" "$(open_dir --check '/no/such/path'; print -- $?)"

open_dir "${_dir}/a folder" >/dev/null 2>&1
_t "a folder opens in Finder" "-a|Finder|${_dir}/a folder" "$(cat "${_dir}/opened")"

: > "${_dir}/opened"
local _out _rc _f
for _f in "${_dir}/a folder/note.txt" "${_dir}/Fake.app"; do
  _t "--check declines ${_f:t} silently" "1:" "$(open_dir --check "${_f}" 2>&1; print -n -- "$?:")"
  _out="$(open_dir "${_f}" 2>&1)"; _rc=$?
  _t "opening ${_f:t}: rc 1" "1" "${_rc}"
  _t "opening ${_f:t}: says why" "1" "$(print -r -- "${_out}" | grep -cF "Not a directory | path='${_f}'")"
done
_out="$(HOME="${_dir}" open_dir '~/missing' 2>&1)"; _rc=$?
_t "missing path: rc 1" "1" "${_rc}"
_t "missing path: names the expanded path" "1" "$(print -r -- "${_out}" | grep -cF "No such directory | path='${_dir}/missing'")"
_t "none of these opened anything" "" "$(cat "${_dir}/opened")"

unfunction open
rm -rf "${_dir:?}"

if (( _fail == 0 )); then
  log::info "open_dir: all ${_pass} passed"
else
  log::err "open_dir: ${_pass} passed, ${_fail} failed"
  return 1
fi
