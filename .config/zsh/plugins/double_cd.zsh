# double_cd — `cc` and the short `c<x>` / `cc<x>` commands that jump to important directories.
#
#   cc                     pick an entry from an aligned menu (fzf) and cd to it
#   cc list | --list       every entry: name and aliases, dir, source, text
#   cc new  | --new        add an entry; missing fields are asked through gum
#   cc <name> [sub]        the same as c<name> [sub]
#   c<x>, cc<x>            for every entry name and alias x:
#     c<x>                 pick a subdir with fzf ('.' is the dir itself)
#     c<x> <sub>           cd straight in when it exists, else fzf with that query
#     c<x> --new <sub>     create it first
# `command cc` is still the C compiler; scripts and make never see these functions.
#
# Entries: a JSON list in each source, read in this order (a name defined twice keeps the first):
#   ${XDG_CONFIG_HOME}/double_cd/entries.json   written by Nix (double-cd.nix: shared + local flake)
#   ${XDG_STATE_HOME}/double_cd/entries.json    written by `cc new`
#   every *.json in each dir of DOUBLE_CD_DIRS (a colon list)
# DOUBLE_CD_IGNORE_DIR_GLOBAL / DOUBLE_CD_IGNORE_DIR_LOCAL skip the first / second source.
# Two entry shapes:
#   {"name": "homelab", "dir": "~/Desktop/workspace/homelab", "text": "…", "aliases": ["lab"]}
#     "picker": false      c<x> never opens fzf: bare goes to the dir, c<x> <sub> only to an existing subdir
#     "ignore": ["a b"]    subdirs left out of the picker, its query match and completion
#     "windowName": "cc: lab"   the tmux window's name after any jump that lands in this dir (below
#                          it: plus the relative path), whichever command got there
#   {"name": "w", "dirs": ["~/src/a", "~/src/b"], "label": "wk", "default": true}
#     c<x> cycles through the checkouts, c<x> <N> is the Nth, c<x> <query> picks with fzf.
#     `repo` (~/.config/bin/repo) owns those sets and reads them through double_cd::entries.
# Only a leading ~ in a path is expanded, so `repo`, outside the interactive shell, sees the same dirs.
# A name or alias that is not [A-Za-z0-9_-]+, is reserved, repeats another, or whose c<x> or cc<x>
# would shadow an existing command, builtin, alias or function is skipped with a warning.

(( ${+functions[log::info]} )) || source "${${(%):-%x}:A:h}/log.zsh"

# Survive a re-source: the previous pass's functions are found through DOUBLE_CD_FN and removed.
(( ${+DOUBLE_CD_FN} )) || typeset -gA DOUBLE_CD_FN    # function name → entry name
typeset -gA DOUBLE_CD_DIR DOUBLE_CD_TEXT DOUBLE_CD_KIND DOUBLE_CD_ALIASES DOUBLE_CD_SRC DOUBLE_CD_NAME_OF
typeset -gA DOUBLE_CD_PICKER DOUBLE_CD_IGNORE    # name → true|false; name → ignored subdirs, \x1e-separated
typeset -gA DOUBLE_CD_WINDOW                     # name → tmux window name, or empty
typeset -ga DOUBLE_CD_ORDER
typeset -ga DOUBLE_CD_RESERVED=(c list new help)

############################### Sources ###############################

function double_cd::config_file() { print -r -- "${XDG_CONFIG_HOME:-${HOME}/.config}/double_cd/entries.json" }
function double_cd::state_file()  { print -r -- "${XDG_STATE_HOME:-${HOME}/.local/state}/double_cd/entries.json" }

# Output: the directories entries are read from, one per line (repo names them in its error).
function double_cd::dirs() {
  [[ -z "${DOUBLE_CD_IGNORE_DIR_GLOBAL:-}" ]] && print -r -- "${$(double_cd::config_file):h}"
  [[ -z "${DOUBLE_CD_IGNORE_DIR_LOCAL:-}" ]]  && print -r -- "${$(double_cd::state_file):h}"
  local d
  for d in ${(s.:.)${DOUBLE_CD_DIRS:-}}; do
    print -r -- "${d/#\~/${HOME}}"
  done
  return 0
}

# Output: "<label>\t<file>" per existing source file, in read order. A symlink to a file counts
# (-f and -. both follow it): home-manager places entries.json as a link into /nix/store.
function double_cd::files() {
  local f d
  if [[ -z "${DOUBLE_CD_IGNORE_DIR_GLOBAL:-}" ]]; then
    f="$(double_cd::config_file)"; [[ -f "${f}" ]] && print -r -- "nix"$'\t'"${f}"
  fi
  if [[ -z "${DOUBLE_CD_IGNORE_DIR_LOCAL:-}" ]]; then
    f="$(double_cd::state_file)"; [[ -f "${f}" ]] && print -r -- "new"$'\t'"${f}"
  fi
  for d in ${(s.:.)${DOUBLE_CD_DIRS:-}}; do
    d="${d/#\~/${HOME}}"
    for f in "${d}"/*.json(N-.); do
      print -r -- "${f}"$'\t'"${f}"
    done
  done
  return 0
}

# Output: one compact JSON object per line, each tagged with its source in `_src`. A file that is
# not a JSON list is skipped with a warning.
function double_cd::_tagged() {
  local label f
  while IFS=$'\t' read -r label f; do
    jq -c --arg src "${label}" 'if type == "array" then .[] | . + {_src: $src} else error("not a list") end' "${f}" 2>/dev/null \
      || log::warn "Skipping double_cd file that is not a JSON list | file='${f}'"
  done < <(double_cd::files)
}

# Output: one compact JSON object per line, every entry from every source, in read order.
function double_cd::entries() {
  double_cd::_tagged | jq -c 'del(._src)'
}

function double_cd::expand() {
  print -r -- "${1/#\~/${HOME}}"
}

############################### Definition ###############################

# Input: a word x. Return 0 when c<x> and cc<x> are free; else set REPLY to why and return 1.
function double_cd::_clash() {
  local x="${1}" fn kind
  REPLY=""
  if [[ ! "${x}" =~ '^[A-Za-z0-9_-]+$' ]]; then REPLY="bad name"; return 1; fi
  if (( ${DOUBLE_CD_RESERVED[(Ie)${x}]} )); then REPLY="reserved"; return 1; fi
  if [[ -n "${DOUBLE_CD_NAME_OF[${x}]:-}" ]]; then REPLY="already used by ${DOUBLE_CD_NAME_OF[${x}]}"; return 1; fi
  for fn in "c${x}" "cc${x}"; do
    if (( ${+functions[${fn}]} )); then kind=function
    elif (( ${+builtins[${fn}]} )); then kind=builtin
    elif (( ${+aliases[${fn}]} )); then kind=alias
    elif (( ${+reswords[${fn}]} )); then kind="reserved word"
    elif (( ${+commands[${fn}]} )); then kind=command
    elif (( ${+parameters[${fn}]} )); then kind=parameter
    else continue
    fi
    REPLY="${fn} is already a ${kind}"
    return 1
  done
  return 0
}

# Defines c<x> and cc<x> for every entry name and alias. Idempotent: `cc new` re-runs it.
function double_cd::define() {
  local fn
  for fn in ${(k)DOUBLE_CD_FN}; do
    (( ${+functions[${fn}]} )) && unfunction "${fn}"
  done
  DOUBLE_CD_FN=() DOUBLE_CD_DIR=() DOUBLE_CD_TEXT=() DOUBLE_CD_KIND=() DOUBLE_CD_ALIASES=()
  DOUBLE_CD_SRC=() DOUBLE_CD_NAME_OF=() DOUBLE_CD_ORDER=() DOUBLE_CD_PICKER=() DOUBLE_CD_IGNORE=()
  DOUBLE_CD_WINDOW=()

  local name kind dir text aliases src picker ignore window x
  local -a words=() fns=()
  while IFS=$'\x1f' read -r name kind dir text aliases src picker ignore window; do
    if ! double_cd::_clash "${name}"; then
      log::warn "Skipping double_cd entry | name='${name}' src='${src}' why='${REPLY}'"
      continue
    fi
    DOUBLE_CD_NAME_OF[${name}]="${name}"
    words=("${name}")
    for x in ${(s:,:)aliases}; do
      if double_cd::_clash "${x}"; then
        DOUBLE_CD_NAME_OF[${x}]="${name}"
        words+=("${x}")
      else
        log::warn "Skipping double_cd alias | name='${name}' alias='${x}' why='${REPLY}'"
      fi
    done
    DOUBLE_CD_ORDER+=("${name}")
    DOUBLE_CD_KIND[${name}]="${kind}" DOUBLE_CD_DIR[${name}]="${dir}" DOUBLE_CD_TEXT[${name}]="${text}"
    DOUBLE_CD_ALIASES[${name}]="${(j:,:)words[2,-1]}" DOUBLE_CD_SRC[${name}]="${src}"
    DOUBLE_CD_PICKER[${name}]="${picker}" DOUBLE_CD_IGNORE[${name}]="${ignore}" DOUBLE_CD_WINDOW[${name}]="${window}"
    for x in "${words[@]}"; do
      for fn in "c${x}" "cc${x}"; do
        # Safe to eval: x and name passed double_cd::_clash's [A-Za-z0-9_-]+ check.
        eval "function ${fn}() { double_cd::jump '${name}' \"\$@\" }"
        DOUBLE_CD_FN[${fn}]="${name}"
        fns+=("${fn}")
      done
    done
  done < <(double_cd::_tagged | jq -r '[
      .name // "",
      (if .dirs then "dirs" else "dir" end),
      (.dir // ((.dirs // []) | join(":"))),
      (.text // ""),
      ((.aliases // []) | join(",")),
      ._src,
      (if .picker == false then "false" else "true" end),
      ((.ignore // []) | join("\u001e")),
      (.windowName // "")
    ] | map(tostring) | join("\u001f")')

  if (( ${+functions[compdef]} )); then
    compdef _double_cd_cc cc
    (( ${#fns} )) && compdef _double_cd "${fns[@]}"
  fi
  return 0
}

############################### Jumping ###############################

# Seams: tests replace these.
function double_cd::_fzf() { fzf "$@" }
function double_cd::_gum() { gum "$@" }
function double_cd::_after_cd() {
  ls
  (( ${+functions[tmux::rename-window]} )) && tmux::rename-window "$@"
  return 0
}

# Input: the destination dir, then the default name. Output: the tmux window name: the windowName
# of the entry whose dir is the destination or its nearest ancestor, plus " <relative path>" below
# it; else the default.
function double_cd::_window_name() {
  local dest="${1:a}" fallback="${2}" name base best="" best_base=""
  for name in ${(k)DOUBLE_CD_WINDOW}; do
    [[ -n "${DOUBLE_CD_WINDOW[${name}]}" && "${DOUBLE_CD_KIND[${name}]}" == dir ]] || continue
    base="$(double_cd::expand "${DOUBLE_CD_DIR[${name}]}")"; base="${base:a}"
    [[ "${dest}" == "${base}" || "${dest}" == "${base}"/* ]] || continue
    (( ${#base} > ${#best_base} )) && best="${name}" best_base="${base}"
  done
  if [[ -z "${best}" ]]; then
    print -r -- "${fallback}"
  else
    print -r -- "${DOUBLE_CD_WINDOW[${best}]}${${dest#${best_base}}:+ ${dest#${best_base}/}}"
  fi
}

# Input: entry name, then the user's args.
function double_cd::jump() {
  local name="${1}"; shift
  if [[ "${DOUBLE_CD_KIND[${name}]}" == dirs ]]; then
    double_cd::_multi "${name}" "$@"
  else
    double_cd::_single "${name}" "$@"
  fi
}

# Input: entry name, its expanded base. Output: its subdir names, one per line, less its ignore list.
function double_cd::_subdirs() {
  local name="${1}" base="${2}" d
  local -a ignored=("${(@ps:\x1e:)DOUBLE_CD_IGNORE[${name}]}")
  for d in "${base}"/*(N/:t); do
    (( ${ignored[(Ie)${d}]} )) || print -r -- "${d}"
  done
}

# The `dir` shape.
function double_cd::_single() {
  local name="${1}"; shift
  local base; base="$(double_cd::expand "${DOUBLE_CD_DIR[${name}]}")"
  local new_dirname="" query=""
  while (( $# > 0 )); do
    case "${1}" in
      --new)
        if [[ -z "${2:-}" ]]; then log::err "--new needs a name | cmd='c${name}'"; return 1; fi
        new_dirname="${2}"; shift 2 ;;
      *) query="${1}"; shift ;;
    esac
  done
  if [[ ! -d "${base}" ]]; then
    log::err "Base dir is missing | cmd='c${name}' dir='${base}'"
    return 1
  fi

  local selected=""
  if [[ -n "${new_dirname}" ]]; then
    if [[ -d "${base}/${new_dirname}" ]]; then
      log::info "Directory already exists | dir='${base}/${new_dirname}'"
    else
      mkdir -p "${base}/${new_dirname}" || return 1
      log::info "Created directory | dir='${base}/${new_dirname}'"
    fi
    selected="${new_dirname}"
  elif [[ -n "${query}" && -d "${base}/${query}" ]]; then
    selected="${query}"
  elif [[ "${DOUBLE_CD_PICKER[${name}]}" == false ]]; then
    if [[ -n "${query}" ]]; then
      log::err "No such subdir, and this entry opens no picker | cmd='c${name}' dir='${base}/${query}'"
      return 1
    fi
    selected=.
  else
    local -a options=(${(f)"$(double_cd::_subdirs "${name}" "${base}")"} .)
    selected="$(print -rl -- "${options[@]}" | double_cd::_fzf --select-1 --exit-0 --query="${query}")"
    if [[ -z "${selected}" ]]; then
      log::warn "Nothing selected | cmd='c${name}'"
      return 1
    fi
  fi

  cd "${base}/${selected}" || return 1
  [[ "${selected}" == . && "${DOUBLE_CD_PICKER[${name}]}" != false ]] && log::info "Use c${name} --new <name> to create and enter a subdir"
  double_cd::_after_cd "$(double_cd::_window_name "${PWD}" "c${name} ${selected}")"
}

# The `dirs` shape: at most one arg; `repo` owns the cycling logic.
function double_cd::_multi() {
  local name="${1}"; shift
  local dest
  if (( $# == 0 )); then
    dest="$(repo cycle --set "${name}")" || return 1
  elif [[ "${1}" == <-> ]]; then
    dest="$(repo list --set "${name}" | sed -n "${1}p")"
    if [[ -z "${dest}" ]]; then
      log::err "No such checkout | cmd='c${name}' index='${1}'"
      return 1
    fi
  else
    dest="$(repo list --set "${name}" | double_cd::_fzf --select-1 --exit-0 --query="${1}")"
    if [[ -z "${dest}" ]]; then
      log::warn "Nothing selected | cmd='c${name}'"
      return 1
    fi
  fi
  cd "${dest}" || return 1
  ls
  repo rename --set "${name}"
}

############################### cc ###############################

function double_cd::usage() {
  cat <<'EOF'
cc — jump to an important directory

  cc                     pick an entry from a menu and cd to it
  cc list | --list       every entry: name and aliases, dir, source, text
  cc new  | --new [-a ALIAS].. [--no-picker] [--window NAME] [NAME [DIR [TEXT]]]
                         add an entry (with fewer than two args, the rest is asked through gum;
                         Enter accepts picker true and windowName "cc: <first alias | name>")
  cc help | --help       this message
  cc NAME [SUB]          the same as cNAME [SUB]

  cNAME, ccNAME          for every entry name and alias:
    cNAME                pick a subdir with fzf ('.' is the dir itself)
    cNAME SUB            cd straight in when it exists, else fzf with that query
    cNAME --new SUB      create it first

Entries come from Nix (programs.doubleCd.entries: ~/.config/dotfiles/nix/double-cd.nix for every
machine, the local flake for this one) and from `cc new`. `command cc` is the C compiler.
EOF
}

function cc() {
  case "${1-}" in
    "")                double_cd::menu ;;
    list|--list|-l)    double_cd::list ;;
    new|--new|-n)      shift; double_cd::new "$@" ;;
    help|--help|-h)    double_cd::usage ;;
    -*)
      log::err "Unknown option | option='${1}'"
      double_cd::usage >&2
      return 1
      ;;
    *)
      local name="${DOUBLE_CD_NAME_OF[${1}]:-}"
      if [[ -z "${name}" ]]; then
        log::err "No such entry | name='${1}' hint='cc list'"
        return 1
      fi
      shift
      double_cd::jump "${name}" "$@"
      ;;
  esac
}

# Output: "<name>, <alias>…" for an entry.
function double_cd::_words() {
  local name="${1}"
  print -r -- "${name}${DOUBLE_CD_ALIASES[${name}]:+, ${DOUBLE_CD_ALIASES[${name}]//,/, }}"
}

function double_cd::_no_entries() {
  log::info "No double_cd entries | looked_in='${(j:, :)${(f)"$(double_cd::dirs)"}}' hint='cc new'"
}

function double_cd::list() {
  (( ${#DOUBLE_CD_ORDER} )) || { double_cd::_no_entries; return 0; }
  local name words dir text w=4 d=3
  for name in "${DOUBLE_CD_ORDER[@]}"; do
    words="$(double_cd::_words "${name}")"
    (( ${#words} > w )) && w=${#words}
    (( ${#DOUBLE_CD_DIR[${name}]} > d )) && d=${#DOUBLE_CD_DIR[${name}]}
  done
  printf "%-${w}s  %-${d}s  %-6s  %s\n" NAME DIR SOURCE TEXT
  for name in "${DOUBLE_CD_ORDER[@]}"; do
    dir="${DOUBLE_CD_DIR[${name}]}"
    text="${DOUBLE_CD_TEXT[${name}]}"
    if [[ "${DOUBLE_CD_KIND[${name}]}" == dir && ! -d "$(double_cd::expand "${dir}")" ]]; then
      text="(missing) ${text}"
    fi
    [[ "${DOUBLE_CD_PICKER[${name}]}" == false ]] && text+=" [no picker]"
    [[ -n "${DOUBLE_CD_IGNORE[${name}]}" ]] && text+=" [ignores: ${DOUBLE_CD_IGNORE[${name}]//$'\x1e'/, }]"
    printf "%-${w}s  %-${d}s  %-6s  %s\n" "$(double_cd::_words "${name}")" "${dir}" "${DOUBLE_CD_SRC[${name}]:t}" "${text}"
  done
}

# The fzfdb-style menu. Each row is "<name>\t<abs dir>\t<name, aliases> | <dir> | <text>"; fzf
# shows only the third field. An entry whose dir is missing on this machine is left out.
function double_cd::menu() {
  (( ${#DOUBLE_CD_ORDER} )) || { double_cd::_no_entries; return 1; }
  local name words dir w=0 d=0
  local -a shown=()
  for name in "${DOUBLE_CD_ORDER[@]}"; do
    dir="$(double_cd::expand "${DOUBLE_CD_DIR[${name}]%%:*}")"
    [[ -d "${dir}" ]] || continue
    shown+=("${name}")
    words="$(double_cd::_words "${name}")"
    (( ${#words} > w )) && w=${#words}
    (( ${#DOUBLE_CD_DIR[${name}]} > d )) && d=${#DOUBLE_CD_DIR[${name}]}
  done
  if (( ${#shown} == 0 )); then
    log::err "No double_cd entry has a dir on this machine | hint='cc list'"
    return 1
  fi
  local selected
  selected="$(for name in "${shown[@]}"; do
      printf "%s\t%s\t%-${w}s | %-${d}s | %s\n" "${name}" "$(double_cd::expand "${DOUBLE_CD_DIR[${name}]%%:*}")" \
        "$(double_cd::_words "${name}")" "${DOUBLE_CD_DIR[${name}]}" "${DOUBLE_CD_TEXT[${name}]}"
    done | double_cd::_fzf --delimiter $'\t' --with-nth '3..' --prompt 'cc> ' \
      --preview 'ls -A {2}' --preview-window 'up:40%')"
  if [[ -z "${selected}" ]]; then
    log::warn "Nothing selected | cmd='cc'"
    return 1
  fi
  name="${selected%%$'\t'*}"
  if [[ "${DOUBLE_CD_KIND[${name}]}" == dirs ]]; then
    double_cd::_multi "${name}"
    return
  fi
  cd "$(double_cd::expand "${DOUBLE_CD_DIR[${name}]}")" || return 1
  double_cd::_after_cd "$(double_cd::_window_name "${PWD}" "c${name}")"
}

############################### cc new ###############################

# Input: prompt, then gum input flags. Output: the answer. rc non-zero when cancelled.
function double_cd::_ask() {
  local prompt="${1}"; shift
  double_cd::_gum input --prompt "${prompt}> " "$@"
}

# Input: a string. Output: it escaped as the body of a Nix "…" string.
function double_cd::_nix_str() {
  local s="${1//\\/\\\\}"
  s="${s//\"/\\\"}"
  print -r -- "${s//\$\{/\\\${}"
}

# Input: the entry name, the default picker, the default window name. Asks "Accept defaults?"; on
# no, asks per field whether to override it (no / yes / yes to all) and its value.
# Output: "<picker>\x1f<window>". rc 1 when cancelled.
function double_cd::_ask_overrides() {
  local name="${1}" _picker="${2}" _window="${3}" answer field all=0 rc
  double_cd::_gum confirm --default "Accept defaults? picker: ${_picker}, windowName: ${_window}"
  rc=$?
  (( rc == 0 )) && { print -rn -- "${_picker}"$'\x1f'"${_window}"; return 0; }
  (( rc == 1 )) || return 1
  for field in picker windowName; do
    if (( ! all )); then
      answer="$(double_cd::_gum choose --header "Override ${field} ($( [[ ${field} == picker ]] && print -rn -- "${_picker}" || print -rn -- "${_window}"))?" no yes "yes to all")" || return 1
      [[ "${answer}" == no ]] && continue
      [[ "${answer}" == "yes to all" ]] && all=1
    fi
    case "${field}" in
      picker)     _picker="$(double_cd::_gum choose --header "picker: does a bare c${name} open fzf?" true false)" || return 1 ;;
      windowName) _window="$(double_cd::_ask windowName --value "${_window}")" || return 1 ;;
    esac
  done
  print -rn -- "${_picker}"$'\x1f'"${_window}"
}

function double_cd::new() {
  local -a aliases=()
  local picker=true window="" window_set=0
  while (( $# > 0 )); do
    case "${1}" in
      -a|--alias)
        if [[ -z "${2:-}" ]]; then log::err "--alias needs a value"; return 1; fi
        aliases+=("${2}"); shift 2 ;;
      --no-picker) picker=false; shift ;;
      --window)
        if [[ -z "${2:-}" ]]; then log::err "--window needs a value"; return 1; fi
        window="${2}"; window_set=1; shift 2 ;;
      --) shift; break ;;
      -*) log::err "Unknown option | option='${1}'"; return 1 ;;
      *) break ;;
    esac
  done
  local name="${1:-}" dir="${2:-}" text="${3:-}" interactive=0 why="" x more abs
  (( $# < 2 )) && interactive=1

  if [[ -z "${name}" ]]; then
    name="$(double_cd::_ask name --placeholder "homelab: defines chomelab and cchomelab")" || { log::warn "Cancelled"; return 1; }
  fi
  if ! double_cd::_clash "${name}"; then
    log::err "Cannot add entry | name='${name}' why='${REPLY}'"
    return 1
  fi
  if [[ -z "${dir}" ]]; then
    dir="$(double_cd::_ask dir --value "${PWD/#${HOME}/~}")" || { log::warn "Cancelled"; return 1; }
  fi
  abs="$(double_cd::expand "${dir}")"; abs="${abs:a}"
  if [[ ! -d "${abs}" ]]; then
    log::err "Not a directory | dir='${abs}'"
    return 1
  fi
  dir="${abs/#${HOME}/~}"
  if (( interactive )); then
    text="$(double_cd::_ask text --placeholder "what lives there (optional)")" || { log::warn "Cancelled"; return 1; }
    more="$(double_cd::_ask aliases --placeholder "comma list (optional)")" || { log::warn "Cancelled"; return 1; }
    aliases+=(${(s:,:)${more// /}})
  fi
  for x in "${aliases[@]}"; do
    if [[ "${x}" == "${name}" ]]; then
      why="same as the name"
    elif ! double_cd::_clash "${x}"; then
      why="${REPLY}"
    elif (( ${aliases[(Ie)${x}]} != ${aliases[(ie)${x}]} )); then
      why="listed twice"
    else
      continue
    fi
    log::err "Cannot add alias | name='${name}' alias='${x}' why='${why}'"
    return 1
  done
  (( window_set )) || window="cc: ${aliases[1]:-${name}}"
  if (( interactive )); then
    local chosen
    if ! chosen="$(double_cd::_ask_overrides "${name}" "${picker}" "${window}")"; then
      log::warn "Cancelled"
      return 1
    fi
    picker="${chosen%%$'\x1f'*}" window="${chosen#*$'\x1f'}"
  fi

  local file; file="$(double_cd::state_file)"
  mkdir -p "${file:h}" || return 1
  [[ -s "${file}" ]] || print -r -- '[]' > "${file}"
  local tmp="${file}.tmp.$$" aliases_json
  aliases_json="$(print -rl -- "${aliases[@]}" | jq -R . | jq -sc 'map(select(length > 0))')"
  if ! jq --arg name "${name}" --arg dir "${dir}" --arg text "${text}" --argjson aliases "${aliases_json}" \
      --arg picker "${picker}" --arg window "${window}" \
      '. + [{name: $name, dir: $dir}
            + (if $text == "" then {} else {text: $text} end)
            + (if ($aliases | length) == 0 then {} else {aliases: $aliases} end)
            + (if $picker == "false" then {picker: false} else {} end)
            + (if $window == "" then {} else {windowName: $window} end)]' \
      "${file}" > "${tmp}" || ! mv "${tmp}" "${file}"; then
    rm -f "${tmp}"
    log::err "Could not write | file='${file}'"
    return 1
  fi

  double_cd::define
  log::ok "Added | name='${name}' dir='${dir}' file='${file}'"
  [[ -n "${DOUBLE_CD_IGNORE_DIR_LOCAL:-}" ]] && log::warn "DOUBLE_CD_IGNORE_DIR_LOCAL is set, so this shell does not read that file"

  local nix="programs.doubleCd.entries.${name} = { dir = \"$(double_cd::_nix_str "${dir}")\";"
  [[ -n "${text}" ]] && nix+=" text = \"$(double_cd::_nix_str "${text}")\";"
  if (( ${#aliases} )); then
    nix+=" aliases = ["
    for x in "${aliases[@]}"; do nix+=" \"${x}\""; done
    nix+=" ];"
  fi
  [[ "${picker}" == false ]] && nix+=" picker = false;"
  [[ -n "${window}" ]] && nix+=" windowName = \"$(double_cd::_nix_str "${window}")\";"
  nix+=" };"
  print -r -- "To keep it in Nix, add this line to ~/.config/dotfiles/nix/double-cd.nix (every machine)"
  print -r -- "or to the local flake's home.nix (this machine), dotfiles switch, then drop it from ${file/#${HOME}/~}:"
  print -r -- "  ${nix}"
}

############################### Completion ###############################

# Input: entry name. Completes its subdirs, less its ignore list.
function _double_cd_subdirs() {
  local name="${1}"
  [[ -n "${name}" && "${DOUBLE_CD_KIND[${name}]}" == dir ]] || return 1
  local -a ign=("${(@ps:\x1e:)DOUBLE_CD_IGNORE[${name}]}")
  ign=("${(@b)ign}")
  _files -W "$(double_cd::expand "${DOUBLE_CD_DIR[${name}]}")" -/ -F ign
}

# c<x> / cc<x>: the entry's subdirs.
function _double_cd() {
  _double_cd_subdirs "${DOUBLE_CD_FN[${words[1]}]:-}"
}

# cc: subcommands, names and aliases; after a name or alias, its subdirs.
function _double_cd_cc() {
  if (( CURRENT == 2 )); then
    local -a subs=('list:print every entry' 'new:add an entry through gum' 'help:usage') ents=()
    local x name
    for x in ${(k)DOUBLE_CD_NAME_OF}; do
      name="${DOUBLE_CD_NAME_OF[${x}]}"
      ents+=("${x}:${DOUBLE_CD_TEXT[${name}]:-${DOUBLE_CD_DIR[${name}]}}")
    done
    _describe -t entries 'entry' ents
    _describe -t commands 'subcommand' subs
  elif (( CURRENT == 3 )); then
    _double_cd_subdirs "${DOUBLE_CD_NAME_OF[${words[2]}]:-}"
  fi
}

double_cd::define
