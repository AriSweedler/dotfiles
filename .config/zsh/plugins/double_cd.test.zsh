# Tests for double_cd.zsh. Fixture JSON in a scratch dir (one file reached through a symlink, one
# dir with a space); the Nix-written source ignored, the `cc new` state file in the scratch dir;
# fzf, gum and the after-cd hook are replaced, so nothing is listed, asked or renamed.
# Only runs when OTTO_TEST__ZSH_PLUGINS_DOUBLE_CD=true
[[ "$OTTO_TEST__ZSH_PLUGINS_DOUBLE_CD" == "true" ]] || return 0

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

local _root; _root="$(mktemp -d "${TMPDIR:-/tmp}/double_cd_test.XXXXXX")"; _root="${_root:a}"
mkdir -p "${_root}/base/alpha" "${_root}/base/beta" "${_root}/sp ace/inner" "${_root}/other" \
  "${_root}/cfg" "${_root}/store" "${_root}/state" "${_root}/r1" "${_root}/r2"
cat > "${_root}/cfg/a.json" <<EOF
[
  {"name": "zz", "dir": "${_root}/base", "text": "fixture base", "aliases": ["zq"]},
  {"name": "bad name", "dir": "${_root}/base"},
  {"name": "d", "dir": "${_root}/base"},
  {"name": "list", "dir": "${_root}/base"},
  {"name": "zr", "dirs": ["${_root}/r1", "${_root}/r2"], "label": "fx", "text": "fixture repos"},
  {"name": "zp", "dir": "${_root}/base", "picker": false},
  {"name": "zw", "dir": "${_root}/work", "ignore": ["homelab resources"]},
  {"name": "zh", "dir": "${_root}/work/homelab", "aliases": ["zl"], "picker": false, "windowName": "cc: lab"}
]
EOF
mkdir -p "${_root}/work/homelab/apps" "${_root}/work/homelab resources" "${_root}/work/google-apps"
# The regression: home-manager places the Nix-written file as a symlink into the store.
cat > "${_root}/store/b.json" <<EOF
[
  {"name": "zy", "dir": "~/nonexistent-double-cd-base"},
  {"name": "zs", "dir": "${_root}/sp ace", "text": "has a space", "aliases": ["zz", "zt"]}
]
EOF
ln -s "${_root}/store/b.json" "${_root}/cfg/b.json"
# Read only by the warning capture: `repo` reads DOUBLE_CD_DIRS too, and need not survive it.
mkdir -p "${_root}/bad"; print -r -- '{"not": "a list"}' > "${_root}/bad/c.json"

export DOUBLE_CD_IGNORE_DIR_GLOBAL=1 DOUBLE_CD_DIRS="${_root}/cfg" XDG_STATE_HOME="${_root}/state"
unset DOUBLE_CD_IGNORE_DIR_LOCAL
local _warn
_warn="$(DOUBLE_CD_DIRS="${_root}/cfg:${_root}/bad" source "${HOME}/.config/zsh/plugins/double_cd.zsh" 2>&1)"
source "${HOME}/.config/zsh/plugins/double_cd.zsh" 2>/dev/null
function double_cd::_after_cd() { print -r -- "after:$*" }

# Loading
_t "a symlinked file loads" "czs: function" "$(whence -w czs)"
_t "names and aliases define c<x> and cc<x>" "czz czq cczz cczq czs czt cczs cczt" \
  "$(for f in czz czq cczz cczq czs czt cczs cczt; do (( ${+functions[$f]} )) && print -rn -- "$f "; done | sed 's/ $//')"
_t "a bad name is skipped with a warning" "1" "$(print -r -- "${_warn}" | grep -c "name='bad name'.*why='bad name'")"
_t "an entry that would shadow cd is refused" "1|cd: builtin" \
  "$(print -r -- "${_warn}" | grep -c "name='d'.*cd is already a builtin")|$(whence -w cd)"
_t "a reserved name is refused" "1" "$(print -r -- "${_warn}" | grep -c "name='list'.*why='reserved'")"
_t "an alias repeating a name is refused" "1" "$(print -r -- "${_warn}" | grep -c "alias='zz'.*already used by zz")"
_t "a file that is not a list is skipped with a warning" "1" "$(print -r -- "${_warn}" | grep -c "not a JSON list.*c.json")"
_t "cc is a function" "cc: function" "$(whence -w cc)"
_t "re-sourcing keeps one set of functions" "czz: function" "$(source "${HOME}/.config/zsh/plugins/double_cd.zsh" 2>/dev/null; whence -w czz)"

# repo's contract
_t "entries: one compact object per line, no _src" "0|7" \
  "$(double_cd::entries 2>/dev/null | grep -c _src)|$(double_cd::entries 2>/dev/null | jq -s 'map(select(.name | test("^z"))) | length')"
_t "dirs lists the sources looked in" "${_root}/state/double_cd|${_root}/cfg" "$(double_cd::dirs | paste -sd '|' -)"
_t "expand: a leading ~ only" "${HOME}/x/~" "$(double_cd::expand '~/x/~')"

# cc list / help / errors
local _list; _list="$(cc list 2>/dev/null)"
_t "cc list: header and one row per entry" "8" "$(print -r -- "${_list}" | wc -l | tr -d ' ')"
_t "cc list: aliases after the name, dir, source" "1" "$(print -r -- "${_list}" | grep -c "^zz, zq  *${_root}/base  *a.json  *fixture base")"
_t "cc list: a missing dir is marked" "1" "$(print -r -- "${_list}" | grep -c '^zy .*(missing)')"
_t "cc --list is cc list" "${_list}" "$(cc --list 2>/dev/null)"
_t "cc help prints usage" "1" "$(cc help | grep -c '^cc — jump')"
_t "cc nope: rc 1, named" "1|1" "$(cc nope 2>&1 >/dev/null | grep -c "No such entry | name='nope'")|$(cc nope 2>/dev/null; print -rn -- "$?")"
_t "cc --bogus: rc 1" "1" "$(cc --bogus >/dev/null 2>&1; print -rn -- "$?")"

# cc <name|alias> [sub]
_t "cc <alias> <sub> cds" "${_root}/base/alpha" "$(cc zq alpha >/dev/null 2>&1; print -rn -- "$PWD")"
_t "c<alias> into a dir with a space" "${_root}/sp ace/inner|after:czs inner" "$(czt inner >/dev/null 2>&1; print -rn -- "$PWD|"; czt inner 2>/dev/null | tail -1)"

# The menu
function double_cd::_fzf() { grep "^zs"$'\t' }
_t "menu: the pick cds to the entry's base" "${_root}/sp ace|after:czs" "$(cd /; cc >/dev/null 2>&1; print -rn -- "$PWD|"; cc 2>/dev/null | tail -1)"
function double_cd::_fzf() { cat > "${_root}/menu.txt" }
cc >/dev/null 2>&1
_t "menu: missing dirs left out, aligned columns" "6|1" \
  "$(wc -l < "${_root}/menu.txt" | tr -d ' ')|$(cut -f3 "${_root}/menu.txt" | awk '{print index($0, " | ")}' | sort -u | wc -l | tr -d ' ')"
_t "menu: row shows name, aliases, dir, text" "1" "$(cut -f3 "${_root}/menu.txt" | grep -c "^zs, zt  *| ${_root}/sp ace  *| has a space")"
function double_cd::_fzf() { return 130 }
_t "menu cancel: rc 1, stays put" "1|/" "$(cd /; cc >/dev/null 2>&1; print -rn -- "$?|$PWD")"

# Jumping (the dir shape)
_t "exact subdir cds in" "${_root}/base/alpha|after:czz alpha" "$(czz alpha >/dev/null; print -rn -- "$PWD|"; czz alpha 2>/dev/null | tail -1)"
_t "cc<x> is c<x>" "${_root}/base/alpha" "$(cczq alpha >/dev/null 2>&1; print -rn -- "$PWD")"
_t "--new creates and enters" "${_root}/base/gamma" "$(czz --new gamma >/dev/null 2>&1; print -rn -- "$PWD")"
_t "--new on an existing dir just enters" "1" "$(czz --new gamma 2>&1 >/dev/null | grep -c 'already exists')"
_t "--new with no name: rc 1" "1" "$(czz --new >/dev/null 2>&1; print -rn -- "$?")"
function double_cd::_fzf() { print -r -- beta }
_t "no arg: fzf picks" "${_root}/base/beta" "$(czz >/dev/null 2>&1; print -rn -- "$PWD")"
_t "query with no such subdir goes to fzf" "${_root}/base/beta" "$(czz nope >/dev/null 2>&1; print -rn -- "$PWD")"
function double_cd::_fzf() { print -r -- . }
_t "picking '.' lands on the base and hints --new" "${_root}/base|1" "$(cd /; czz 2>"${_root}/err" >/dev/null; print -rn -- "$PWD|"; grep -c -- '--new' "${_root}/err")"
function double_cd::_fzf() { return 130 }
_t "fzf cancel: rc 1, stays put" "1|/" "$(cd /; czz >/dev/null 2>&1; print -rn -- "$?|$PWD")"
_t "missing base: rc 1 with the dir named" "1" "$(czy 2>&1 >/dev/null | grep -c "Base dir is missing | cmd='czy'")"

# picker = false: never fzf
function double_cd::_fzf() { print -r -- called >> "${_root}/fzf_calls"; print -r -- beta }
_t "no picker: bare goes to the dir, no fzf" "${_root}/base|absent" \
  "$(cd /; czp >/dev/null 2>&1; print -rn -- "$PWD|"; [[ -e "${_root}/fzf_calls" ]] && print -rn present || print -rn absent)"
_t "the fzf probe sees a picker entry's call" "present" \
  "$(czz >/dev/null 2>&1; [[ -e "${_root}/fzf_calls" ]] && print -rn present || print -rn absent; rm -f "${_root}/fzf_calls")"
_t "no picker: an existing sub cds in" "${_root}/base/alpha" "$(cczp alpha >/dev/null 2>&1; print -rn -- "$PWD")"
_t "no picker: another arg fails, no fzf" "1|1|absent" \
  "$(cd /; czp nope 2>&1 >/dev/null | grep -c 'opens no picker')|$(czp nope >/dev/null 2>&1; print -rn -- "$?")|$([[ -e "${_root}/fzf_calls" ]] && print -rn present || print -rn absent)"
_t "no picker: --new still creates" "${_root}/base/delta" "$(czp --new delta >/dev/null 2>&1; print -rn -- "$PWD")"
_t "cc list marks no picker and ignores" "1|1" \
  "$(cc list 2>/dev/null | grep -c '^zp .*\[no picker\]')|$(cc list 2>/dev/null | grep -c '^zw .*\[ignores: homelab resources\]')"

# ignore: left out of the picker and its query match. The seam filters as fzf would and
# auto-picks a single match, as --select-1 does.
function double_cd::_fzf() {
  local input; input="$(cat)"; print -r -- "${input}" > "${_root}/fzf_input"
  local q="${${(M)@:#--query=*}#--query=}" hits
  hits="$(print -r -- "${input}" | fzf --filter "${q}")"
  [[ "$(print -r -- "${hits}" | wc -l | tr -d ' ')" == 1 ]] && print -r -- "${hits}"
}
_t "ignore: cwork lab lands on the one match" "${_root}/work/homelab" "$(czw lab >/dev/null 2>&1; print -rn -- "$PWD")"
_t "ignore: the ignored dir is not offered" "0|1" \
  "$(czw lab >/dev/null 2>&1; grep -c 'homelab resources' "${_root}/fzf_input")|$(grep -cx homelab "${_root}/fzf_input")"
_t "ignore: an ignored dir named exactly still cds" "${_root}/work/homelab resources" \
  "$(czw 'homelab resources' >/dev/null 2>&1; print -rn -- "$PWD")"

# windowName: decided by the destination, whatever command got there
_t "windowName: cwork homelab" "after:cc: lab" "$(czw homelab 2>/dev/null | tail -1)"
_t "windowName: c<alias>, cc<alias>, cc <alias>" "after:cc: lab|after:cc: lab|after:cc: lab" \
  "$(czl 2>/dev/null | tail -1)|$(cczl 2>/dev/null | tail -1)|$(cc zl 2>/dev/null | tail -1)"
_t "windowName: below the dir adds the relative path" "after:cc: lab apps" "$(czl apps 2>/dev/null | tail -1)"
function double_cd::_fzf() { grep "^zh"$'\t' }
_t "windowName: the cc menu" "after:cc: lab" "$(cc 2>/dev/null | tail -1)"
_t "windowName: an entry without one keeps the default" "after:czw google-apps" "$(czw google-apps 2>/dev/null | tail -1)"

# cc new
# In this shell, not a subshell, so the definitions it makes are visible below.
cc new -a zo2 zo "${_root}/other" "other text" > "${_root}/new.out" 2>&1
local _out; _out="$(< "${_root}/new.out")"
_t "cc new NAME DIR TEXT writes the state file, defaults unasked" '[{"name":"zo","dir":"'"${_root}/other"'","text":"other text","aliases":["zo2"],"windowName":"cc: zo2"}]' \
  "$(jq -c . "${_root}/state/double_cd/entries.json")"
_t "cc new prints the Nix line" "1" "$(print -r -- "${_out}" | grep -cF "programs.doubleCd.entries.zo = { dir = \"${_root}/other\"; text = \"other text\"; aliases = [ \"zo2\" ]; windowName = \"cc: zo2\"; };")"
_t "the new entry and alias are defined in this shell" "czo: function|cczo2: function|${_root}/other" \
  "$(whence -w czo)|$(whence -w cczo2)|$(cd /; czo2 . >/dev/null 2>&1; print -rn -- "$PWD")"
_t "cc new on a taken name: rc 1, file untouched" "1|1" \
  "$(cc new zz "${_root}/other" >/dev/null 2>&1; print -rn -- "$?|"; jq length "${_root}/state/double_cd/entries.json")"
_t "cc new on a missing dir: rc 1" "1" "$(cc new zn "${_root}/nope" >/dev/null 2>&1; print -rn -- "$?")"
_t "cc new with a shadowing name: rc 1" "1" "$(cc new d "${_root}/other" 2>&1 >/dev/null | grep -c 'cd is already a builtin')"
function double_cd::_gum() {
  case "$*" in
    *"name> "*) print -r -- zg ;;
    *"dir> "*) print -r -- "${_root}/base/alpha" ;;
    *"text> "*) print -r -- "asked" ;;
    *"aliases> "*) print -r -- "zg2, zg3" ;;
  esac
}
_t "cc new with no args asks through gum; Enter accepts the defaults" '{"name":"zg","dir":"'"${_root}/base/alpha"'","text":"asked","aliases":["zg2","zg3"],"windowName":"cc: zg2"}|czg3: function' \
  "$(cc new >/dev/null 2>&1; print -rn -- "$(jq -c '.[-1]' "${_root}/state/double_cd/entries.json")|"; whence -w czg3)"
function double_cd::_gum() { return 130 }
_t "cc new cancelled in gum: rc 1, nothing written (zo, zg stay)" "1|2" \
  "$(cc --new >/dev/null 2>&1; print -rn -- "$?|"; jq length "${_root}/state/double_cd/entries.json")"

# cc new: overriding the defaults. The seam logs every question it is asked.
function double_cd::_gum() {
  print -r -- "$*" >> "${_root}/asked"
  case "$*" in
    confirm*) return 1 ;;                                   # "Accept defaults?" → no
    *"Override picker"*) print -r -- "${_ov_picker}" ;;
    *"Override windowName"*) print -r -- "${_ov_window}" ;;
    *"picker: does"*) print -r -- false ;;
    *"windowName> "*) print -r -- "custom win" ;;
    *"name> "*) print -r -- "${_ov_name}" ;;
    *"dir> "*) print -r -- "${_root}/base/beta" ;;
    *"text> "*) print -r -- "" ;;
    *"aliases> "*) print -r -- "" ;;
  esac
}
local _ov_name=zi _ov_picker=yes _ov_window=no
_t "no, then yes / no: picker asked and overridden, windowName kept" '{"name":"zi","dir":"'"${_root}/base/beta"'","picker":false,"windowName":"cc: zi"}' \
  "$(cc new >/dev/null 2>&1; jq -c '.[-1]' "${_root}/state/double_cd/entries.json")"
rm -f "${_root}/asked"
_ov_name=zj _ov_picker="yes to all" _ov_window=unused
_t "yes to all: every value asked, windowName's override question skipped" '{"name":"zj","dir":"'"${_root}/base/beta"'","picker":false,"windowName":"custom win"}|0' \
  "$(cc new >/dev/null 2>&1; print -rn -- "$(jq -c '.[-1]' "${_root}/state/double_cd/entries.json")|"; grep -c 'Override windowName' "${_root}/asked")"
_t "flags: --no-picker and --window, nothing asked" '{"name":"zk","dir":"'"${_root}/base"'","picker":false,"windowName":"W k"}|0' \
  "$(rm -f "${_root}/asked"; cc new --no-picker --window 'W k' zk "${_root}/base" >/dev/null 2>&1; print -rn -- "$(jq -c '.[-1]' "${_root}/state/double_cd/entries.json")|"; [[ -e "${_root}/asked" ]] && print -rn 1 || print -rn 0)"

# The dirs shape delegates to `repo`
_t "czr N goes to the Nth checkout" "${_root}/r2" "$(czr 2 >/dev/null 2>&1; print -rn -- "$PWD")"
_t "czr with no arg cycles (from r2 wraps to r1)" "${_root}/r1" "$(cd "${_root}/r2"; czr >/dev/null 2>&1; print -rn -- "$PWD")"
_t "czr out-of-range N fails" "1" "$(czr 9 2>&1 >/dev/null | grep -c 'No such checkout')"

# Completion data
_t "every name and alias maps to its entry" "zs|zz|zr" "${DOUBLE_CD_NAME_OF[zt]}|${DOUBLE_CD_NAME_OF[zq]}|${DOUBLE_CD_NAME_OF[zr]}"
_t "every function maps to its entry" "zs|zz" "${DOUBLE_CD_FN[cczt]}|${DOUBLE_CD_FN[czq]}"

unset DOUBLE_CD_IGNORE_DIR_GLOBAL DOUBLE_CD_DIRS XDG_STATE_HOME
for _f in ${(k)DOUBLE_CD_FN}; do unfunction "${_f}" 2>/dev/null; done
rm -rf "${_root}"

if (( _fail == 0 )); then
  log::info "double_cd: all ${_pass} passed"
else
  log::err "double_cd: ${_pass} passed, ${_fail} failed"
  return 1
fi
