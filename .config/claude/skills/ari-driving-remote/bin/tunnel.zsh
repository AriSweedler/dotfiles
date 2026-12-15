#!/usr/bin/env zsh
# Open an ssh -L or -R tunnel to a host definition, drawn as tunnel's live portal. Resolves the definition's
# host= and this machine's name, then execs `tunnel open` (a dry run unless --execute; tunnel itself is the
# gate) or `tunnel preview`. The portal holds the terminal: Ari runs --execute in his own pane.
# Run: zsh $HOME/.claude/skills/ari-driving-remote/bin/tunnel.zsh --help

set -euo pipefail

readonly SCRIPT_DIR="${0:A:h}"
readonly SKILLS_DIR="${HOME}/.claude/skills"
readonly LIB_LOGGING="${SKILLS_DIR}/ari-skill-shellscripts/lib/logging.zsh"
if [[ ! -r "${LIB_LOGGING}" ]]; then
  print -u2 "[ERROR] missing shared logging lib | path='${LIB_LOGGING}'"
  exit 1
fi
source "${LIB_LOGGING}"

# --- Constants ---

readonly HOSTS_DIR="${XDG_DATA_HOME:-${HOME}/.local/share}/ari-driving-remote/hosts"
readonly DOTFILES_BIN="${HOME}/.config/bin/dotfiles"
# Nix's build of tunnel is on PATH after a `dotfiles switch`; a machine before its first switch with the
# input falls back to the checkout's dev wrapper, which builds and runs it.
readonly TUNNEL_DEV="${HOME}/dotfiles/.config/tunnel/bin/tunnel"
readonly EXIT_USAGE=2

help() {
  cat <<EOF
${c_green}tunnel.zsh${c_rst} — open an ssh -L/-R tunnel to a host definition, drawn as tunnel's live portal

${c_bold}Usage:${c_rst}
  zsh \$HOME/.claude/skills/ari-driving-remote/bin/tunnel.zsh --host-definition DEF (--L|--R) --local-port X --remote-port Y [options]

${c_bold}Options:${c_rst}
  --host-definition DEF   a file under ${HOSTS_DIR} with host=user@host (not 'local')
  --L                     ssh -L: a client here hits localhost:X; it comes out on DEF's host at TARGET:Y
  --R                     ssh -R: a client on DEF's host hits its localhost:Y; it comes out here at TARGET:X
  --local-port X          the port on this machine
  --remote-port Y         the port on DEF's host
  --target T              where the far end connects, as that end sees it (default localhost)
  --preview               the portal with no ssh (tunnel preview)
  --execute               open the tunnel; without it tunnel open is a dry run
  -h, --help              this help

${c_bold}Output:${c_rst}
  tunnel open's: the grey '# run on <here>' comment, the ssh command, dry_run=1|0
EOF
}

# --- Helpers ---

#######################################
# The host= line of a definition; refuses a missing file and the local definition.
# Arguments: the definition's name
# Outputs: user@host on stdout
#######################################
ssh_host_of() {
  local def="${1}"
  local file="${HOSTS_DIR}/${def}"
  if [[ ! -r "${file}" ]]; then
    log::err "No host definition | definition='${def}' path='${file}' known='$(ls "${HOSTS_DIR}" 2>/dev/null | tr '\n' ' ')'"
    return 1
  fi
  local host
  host="$(awk -F= '$1 == "host" { print substr($0, 6); exit }' "${file}")"
  if [[ -z "${host}" || "${host}" == local ]]; then
    log::err "A tunnel needs an ssh host; this definition has none | definition='${def}' host='${host}'"
    return 1
  fi
  print -r -- "${host}"
}

#######################################
# This machine's name, as the dotfiles know it; the short hostname without them.
#######################################
machine_name() {
  if [[ -x "${DOTFILES_BIN}" ]]; then
    "${DOTFILES_BIN}" machine-name
    return
  fi
  log::warn "No dotfiles command; using the short hostname | path='${DOTFILES_BIN}'"
  hostname -s
}

#######################################
# The tunnel binary: Nix's on PATH, else the checkout's dev wrapper.
#######################################
tunnel_bin() {
  if command -v tunnel >/dev/null; then
    command -v tunnel
    return
  fi
  if [[ -x "${TUNNEL_DEV}" ]]; then
    log::info "tunnel is not on PATH; using the checkout's dev wrapper | path='${TUNNEL_DEV}'"
    print -r -- "${TUNNEL_DEV}"
    return
  fi
  log::err "Missing prerequisite: tunnel | path='${TUNNEL_DEV}' fix='clone github.com/AriSweedler/tunnel to ~/dotfiles/.config/tunnel'"
  return 1
}

# --- Main ---

main() {
  local def="" mode="" lport="" rport="" target=localhost preview=false execute=false
  while (( $# > 0 )); do
    case "${1}" in
      --host-definition) def="${2:-}"; shift 2 ;;
      --L) mode=L; shift ;;
      --R) mode=R; shift ;;
      --local-port) lport="${2:-}"; shift 2 ;;
      --remote-port) rport="${2:-}"; shift 2 ;;
      --target) target="${2:-}"; shift 2 ;;
      --preview) preview=true; shift ;;
      --execute) execute=true; shift ;;
      -h|--help) help; return 0 ;;
      *) log::err "Unknown flag | flag='${1}'"; help >&2; return "${EXIT_USAGE}" ;;
    esac
  done
  if [[ -z "${def}" || -z "${mode}" || -z "${lport}" || -z "${rport}" ]]; then
    log::err "Missing a required flag | host_definition='${def}' mode='${mode}' local_port='${lport}' remote_port='${rport}'"
    help >&2
    return "${EXIT_USAGE}"
  fi

  local ssh_host here bin
  ssh_host="$(ssh_host_of "${def}")" || return "${EXIT_USAGE}"
  here="$(machine_name)"
  bin="$(tunnel_bin)" || return "${EXIT_USAGE}"
  local -a args=(--mode "${mode}" --local-port "${lport}" --remote-port "${rport}" --target "${target}"
                 --host-name "${def}" --ssh-host "${ssh_host}" --here "${here}")
  if [[ "${preview}" == true ]]; then
    log::info "Preview: the portal with no ssh | definition='${def}' ssh_host='${ssh_host}'"
    exec "${bin}" preview "${args[@]}"
  fi
  local -a act=()
  [[ "${execute}" == true ]] && act=(--execute)
  log::info "tunnel open | definition='${def}' ssh_host='${ssh_host}' here='${here}' execute='${execute}'"
  exec "${bin}" open "${args[@]}" "${act[@]}"
}

main "$@"
