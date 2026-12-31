# open_dir — open the directory in the clipboard (or $1) in Finder. An open-* opener, see
# open_any.zsh.
#
# Accepts one line that is nothing but a path starting with /, ~, $HOME or a single-path $XDG_*
# variable (${} forms too), quoted or not. A path to a file is declined, and so is an .app, a
# directory that Finder would launch. A path to nothing is accepted, so the error can name it.
# Disjoint from open-link: text holding an http(s) URL is left to it, and its scheme-less
# hostnames cannot start with /, ~ or $.

(( ${+functions[open_any::input_text]} )) || source "${${(%):-%x}:A:h}/open_any.zsh"

# Input: variable name. Output: its value, else the XDG default (a tmux popup may lack the
# variable). Exit 1 for any other name. The clipboard is untrusted: only these names are looked
# up, and nothing in the text is ever evaluated.
function open_dir::var() {
  case "${1}" in
    HOME)            print -r -- "${HOME}" ;;
    XDG_CONFIG_HOME) print -r -- "${XDG_CONFIG_HOME:-${HOME}/.config}" ;;
    XDG_DATA_HOME)   print -r -- "${XDG_DATA_HOME:-${HOME}/.local/share}" ;;
    XDG_STATE_HOME)  print -r -- "${XDG_STATE_HOME:-${HOME}/.local/state}" ;;
    XDG_CACHE_HOME)  print -r -- "${XDG_CACHE_HOME:-${HOME}/.cache}" ;;
    XDG_RUNTIME_DIR) [[ -n "${XDG_RUNTIME_DIR:-}" ]] && print -r -- "${XDG_RUNTIME_DIR}" ;;
    *) return 1 ;;
  esac
}

# Input: text. Output: the absolute path it names, which may not exist.
function open_dir::path_from() {
  local text="${1}" base
  local -a match mbegin mend
  local MATCH MBEGIN MEND
  [[ "${text}" =~ '^[[:space:]]*(.*[^[:space:]])[[:space:]]*$' ]] || return 1
  text="${match[1]}"
  if [[ "${text}" =~ "^'(.*)'\$" || "${text}" =~ '^"(.*)"$' ]]; then
    text="${match[1]}"
  fi
  [[ "${text}" != *$'\n'* && "${text}" != *http(s|)://* ]] || return 1
  if [[ "${text}" == /* ]]; then
    print -r -- "${text}"
  elif [[ "${text}" =~ '^~(/.*)?$' ]]; then
    print -r -- "${HOME}${match[1]}"
  elif [[ "${text}" =~ '^\$([A-Z_]+)(/.*)?$' || "${text}" =~ '^\$\{([A-Z_]+)\}(/.*)?$' ]]; then
    local rest="${match[2]}"
    base="$(open_dir::var "${match[1]}")" || return 1
    print -r -- "${base}${rest}"
  else
    return 1
  fi
}

# Usage: open_dir [--check] [<path>]   # no arg: clipboard
function open_dir() {
  local check=0
  if open_any::take_check_flag "$@"; then check=1; shift; fi
  local text dir
  text="$(open_any::input_text "$@")"
  if ! dir="$(open_dir::path_from "${text}")"; then
    (( check )) && return 1
    log::err "Not a path | text='$(open_any::snippet "${text}")'"
    return 1
  fi
  if [[ -e "${dir}" && ( ! -d "${dir}" || "${dir%/}" == *.app ) ]]; then
    (( check )) && return 1
    log::err "Not a directory | path='${dir}'"
    return 1
  fi
  (( check )) && return 0
  if [[ ! -d "${dir}" ]]; then
    log::err "No such directory | path='${dir}' text='$(open_any::snippet "${text}")'"
    return 1
  fi
  log::info "Opening directory in Finder | path='${dir}'"
  open -a Finder "${dir}"
}
