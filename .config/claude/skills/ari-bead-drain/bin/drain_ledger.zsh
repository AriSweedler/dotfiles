#!/usr/bin/env zsh
# Make or find a drain's ledger: one markdown file per Claude session, at a path that survives a
# compaction, with the Triage, Branches, Sessions and Asked tables. No bd, no network.
# The ledger folder is this script's own state, so --init is not a mutation (/ari-skill-shellscripts
# § Mutations): it creates the file only when absent and never rewrites one. It is keyed by session
# id, not made with mk_investigation_dir: a compacted session must find it again from its id alone.
# Run: zsh $HOME/.claude/skills/ari-bead-drain/bin/drain_ledger.zsh --help

set -euo pipefail

readonly SCRIPT_DIR="${0:A:h}"
readonly SKILLS_DIR="${HOME}/.claude/skills"
readonly LIB_LOGGING="${SKILLS_DIR}/ari-skill-shellscripts/lib/logging.zsh"
if [[ ! -r "${LIB_LOGGING}" ]]; then
  print -u2 "[ERROR] missing shared logging lib | path='${LIB_LOGGING}'"
  exit 1
fi
source "${LIB_LOGGING}"

# --- Environment variables ---

readonly LEDGER_ROOT="${ARI_BEAD_DRAIN_ROOT:-/tmp/ari-bead-drain}"

# --- Constants ---

readonly SESSION_RE='^[A-Za-z0-9][A-Za-z0-9._-]*$'

########################################################################
# Business logic
########################################################################

#######################################
# Pick the session id: --session, else CLAUDE_CODE_SESSION_ID.
# Globals: CLAUDE_CODE_SESSION_ID (optional)
# Arguments: $1 - the --session value ("" = not given)
# Outputs: the session id on stdout ("" = none)
#######################################
resolve_session() {
  local given="${1}"
  if [[ -n "${given}" ]]; then
    log::debug "Using the given session | session='${given}'"
    print -r -- "${given}"
    return 0
  fi
  log::debug "Using this shell's session | session='${CLAUDE_CODE_SESSION_ID:-}'"
  print -r -- "${CLAUDE_CODE_SESSION_ID:-}"
}

#######################################
# Print the ledger's starting text.
# Arguments: $1 - session id; $2 - scope ("" = unset)
#######################################
ledger_template() {
  local session="${1}" scope="${2:-<scope>}" started
  started="$(date -u +%Y-%m-%dT%H:%MZ)"
  cat <<EOF
# Drain ledger

- Session: ${session}
- Scope: ${scope}
- Started: ${started}

Bead state lives in bd; this file holds only what bd does not: triage verdicts, branches, peer sessions, questions asked.

## Triage

| id | P | class | evidence | state |
|---|---|---|---|---|

## Branches

| id | where (session, worktree or branch) | owner | hand-off note | returned |
|---|---|---|---|---|

## Sessions

| session | owns (stacks, paths, beads) | last seen |
|---|---|---|

## Asked

| id | question | answer |
|---|---|---|

## Trust

| worker kind | checks held in a row | next spot-check |
|---|---|---|
EOF
}

#######################################
# Print the scope a ledger's header records ("" when absent).
# Arguments: $1 - ledger path
#######################################
stored_scope() {
  local ledger="${1}"
  [[ -r "${ledger}" ]] || return 0
  awk 'sub(/^- Scope: /, "") && !done { print; done = 1 }' "${ledger}"
}

#######################################
# Warn when a kept ledger records another scope than the one asked for.
# Arguments: $1 - stored scope; $2 - asked scope ("" = none)
#######################################
warn_scope_mismatch() {
  local stored="${1}" asked="${2}"
  if [[ -n "${asked}" && "${stored}" != "${asked}" ]]; then
    log::warn "The ledger holds another scope; its rows are not this drain's | stored_scope='${stored}' scope='${asked}' hint='pass --session <id>-<slug> for a second drain in one session'"
  fi
}

#######################################
# Create the ledger unless it exists; a second --init keeps the file and its rows.
# Arguments: $1 - ledger path; $2 - session id; $3 - scope
# Outputs: true when this call created it, else false
#######################################
init_ledger() {
  local ledger="${1}" session="${2}" scope="${3}"
  if [[ -e "${ledger}" ]]; then
    log::info "Ledger already exists; kept as is | ledger='${ledger}'"
    print -r -- false
    return 0
  fi
  mkdir -p -- "${ledger:h}"
  local tmp="${ledger}.tmp.$$"
  ledger_template "${session}" "${scope}" > "${tmp}"
  if ! ln -- "${tmp}" "${ledger}" 2>/dev/null; then
    rm -f -- "${tmp}"
    log::info "Another call created the ledger first; kept as is | ledger='${ledger}'"
    print -r -- false
    return 0
  fi
  rm -f -- "${tmp}"
  log::info "Created the ledger | ledger='${ledger}'"
  print -r -- true
}

# --- Help ---

help() {
  cat <<EOF
${c_green}drain_ledger.zsh${c_rst} — make or find this session's drain ledger (no bd, no network)

${c_bold}Usage:${c_rst}
  zsh $HOME/.claude/skills/ari-bead-drain/bin/drain_ledger.zsh --init [--scope TEXT] [--session ID]
  zsh $HOME/.claude/skills/ari-bead-drain/bin/drain_ledger.zsh --path [--session ID]

${c_bold}Options:${c_rst}
  --init          Create the ledger when absent (tables: Triage, Branches, Sessions, Asked, Trust); an existing one is kept
  --path          Print where the ledger is and whether it exists; creates nothing
  --scope TEXT    The drain's scope, written into a new ledger's header
  --session ID    The session id (default: \$CLAUDE_CODE_SESSION_ID)
  --verbose       Enable debug logging
  -h, --help      Show this help

${c_bold}Environment:${c_rst}
  ARI_BEAD_DRAIN_ROOT   Where ledgers live (default: /tmp/ari-bead-drain)

${c_bold}Output:${c_rst}
  ledger=<root>/<session>/ledger.md, dir=<root>/<session> (snapshots go here), exists=true|false,
  created=true|false (false: resume from its rows), scope=<the ledger's recorded scope>, session=<id>.
  A kept ledger whose scope differs from --scope logs a WARN.
EOF
}

# --- Main ---

main() {
  # === PARSE ===
  local verbose=false mode="" scope="" session_flag=""

  while (( $# > 0 )); do case "${1}" in
    -h|--help)   help; return 0 ;;
    --verbose)   verbose=true; shift ;;
    --init)      mode="${mode:+${mode},}init"; shift ;;
    --path)      mode="${mode:+${mode},}path"; shift ;;
    --scope)     scope="${2:?--scope requires a value}"; shift 2 ;;
    --session)   session_flag="${2:?--session requires a value}"; shift 2 ;;
    -*)          log::err "Unknown flag | flag='${1}'"; help; return 1 ;;
    *)           log::err "Unexpected argument | argument='${1}'"; help; return 1 ;;
  esac; done

  export VERBOSE="${verbose}"

  # === MASSAGE ===
  scope="${scope//$'\n'/ }"
  local session
  session="$(resolve_session "${session_flag}")"

  # === VALIDATE ===
  if [[ "${mode}" != "init" && "${mode}" != "path" ]]; then
    log::err "Give exactly one of --init or --path | mode='${mode}' valid_modes='init, path'"
    help
    return 1
  fi
  if [[ -z "${session}" ]]; then
    log::err "No session id | hint='pass --session, or run where CLAUDE_CODE_SESSION_ID is set'"
    return 1
  fi
  if [[ ! "${session}" =~ ${SESSION_RE} ]]; then
    log::err "Session id has a character a path cannot take | session='${session}' expected='${SESSION_RE}'"
    return 1
  fi

  # === LOGIC ===
  local ledger="${LEDGER_ROOT}/${session}/ledger.md" created=false exists=false
  if [[ "${mode}" == "init" ]]; then
    created="$(init_ledger "${ledger}" "${session}" "${scope}")"
  fi
  [[ -e "${ledger}" ]] && exists=true
  local kept_scope
  kept_scope="$(stored_scope "${ledger}")"
  [[ "${created}" == "true" ]] || warn_scope_mismatch "${kept_scope}" "${scope}"
  cat <<EOF
ledger=${ledger}
dir=${ledger:h}
exists=${exists}
created=${created}
scope=${kept_scope}
session=${session}
EOF
}

main "$@"
