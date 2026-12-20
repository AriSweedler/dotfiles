#!/usr/bin/env zsh
# Order a bd bead-map snapshot into drain units: priority tier first, autonomous beads before the
# ones that wait on Ari, claims held by another actor last in the tier, epics after every single bead.
# Read-only: it reads the snapshot file and never runs bd.
# Run: zsh $HOME/.claude/skills/ari-bead-drain/bin/drain_order.zsh --help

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

# The parent skill's scope walk and claim holder (lib/scope.jq), the one copy every bead-map script uses.
readonly SCOPE_LIB_DIR="${ARI_BEAD_SCOPE_LIB:-${SKILLS_DIR}/ari-bead-driven-development/lib}"

# --- Constants ---

# The order is Ari's bd memory `ari-drain-order`; the memory wins when the two differ.
# Scope and holder come from the parent's scope.jq; no --root means every bead.
readonly ORDER_JQ='
  include "scope";
  def labels_of: (.labels // []);
  def has_label($l): (labels_of | index($l)) != null;
  def lane_rank: {"auto": 0, "ari": 1, "held": 2}[.lane];

  map(select(.status != "closed"))
  | (INDEX(.id)) as $all
  | ([$roots[] | select($all[.] == null)]) as $missing_roots
  | map(select(($roots | length) == 0 or (.id | inscope($roots; $all))))
  | map(select($label == "" or has_label($label)))
  | (map(select(.status == "deferred")) | length) as $deferred
  | map(select(.status != "deferred"))
  | (INDEX(.id)) as $kept
  | map(.parent as $p | .unit_parent = (
      if $p != null and $kept[$p] != null and (($roots | index($p)) == null)
      then $p else null end))
  | (map({key: .id, value: {parent: .unit_parent}}) | from_entries) as $units
  | map(.unit = (.id | ancestors($units) | last))
  | map(
      .id as $self
      | holder($actor) as $holder
      | ($holder == "other") as $foreign
      | ([(.dependencies // [])[] | select(.type == "blocks" and $all[.depends_on_id // ""] != null and $all[.depends_on_id // ""].status != "deferred")] | length > 0) as $blocked
      | . + {
          foreign: $foreign,
          blocked: $blocked,
          flags: ([
            (if has_label("human") then "human" else empty end),
            (if has_label("needs-advisor") then "needs-advisor" else empty end),
            (if has_label("advisor-planned") then "advisor-planned" else empty end),
            (if $foreign then "foreign" else empty end),
            (if $blocked then "blocked" else empty end),
            (if .status == "in_progress" and $holder == "self" then "mine" else empty end),
            (if ((.created_by // "") | test("^claude(:|$)")) then empty else "ari-created" end),
            (if ($roots | index($self)) != null then "scope-root" else empty end)
          ])
        })
  | group_by(.unit)
  | map(
      (.[0].unit) as $u
      | (map(select(.id == $u))[0]) as $root
      | (map(select(.id != $u)) | sort_by([(if .blocked then 1 else 0 end), (.priority // 4), (.created_at // ""), .id])) as $kids
      | $root + {
          kind: (if $root.issue_type == "epic" or ($kids | length) > 0 then "epic" else "single" end),
          children: [$kids[].id]
        })
  | map(.lane = (
      if .kind == "epic" then "epic"
      elif .foreign then "held"
      elif (.flags | index("human")) != null then "ari"
      else "auto" end))
  | (map(select(.kind == "single")) | sort_by([(.priority // 4), lane_rank, (if .blocked then 1 else 0 end), (.created_at // ""), .id]))
    + (map(select(.kind == "epic")) | sort_by([(.priority // 4), (.created_at // ""), .id]))
  | to_entries
  | map(.value + {rank: (.key + 1)})
  | {deferred: $deferred, missing_roots: $missing_roots, units: map({
      rank, kind, priority: (.priority // 4), lane, id, type: .issue_type, status,
      assignee: (.assignee // ""), flags, children, title
    })}
'

# --- Prerequisites ---

#######################################
# Check that required binaries are installed.
# Globals: None
# Arguments: None
# Returns: 1 if any are missing
#######################################
check_prerequisites() {
  local cmd
  local -a missing
  for cmd in jq; do
    command -v "${cmd}" >/dev/null 2>&1 || missing+=("${cmd}")
  done
  if (( ${#missing} > 0 )); then
    log::err "Missing required commands | missing='${(j:, :)missing}'"
    return 1
  fi
  if [[ ! -r "${SCOPE_LIB_DIR}/scope.jq" ]]; then
    log::err "Missing the parent's scope lib | path='${SCOPE_LIB_DIR}/scope.jq' hint='commit ari-bead-driven-development lib/scope.jq and run dotfiles switch, or set ARI_BEAD_SCOPE_LIB'"
    return 1
  fi
}

########################################################################
# Business logic
########################################################################

#######################################
# Pick the actor whose claims count as this session's: --actor, else claude:<session id>, else none.
# Globals: CLAUDE_CODE_SESSION_ID (optional)
# Arguments: $1 - the --actor value ("" = not given)
# Outputs: the actor on stdout ("" = every claim is foreign)
#######################################
resolve_actor() {
  local given="${1}"
  if [[ -n "${given}" ]]; then
    log::debug "Using the given actor | actor='${given}'"
    print -r -- "${given}"
    return 0
  fi
  if [[ -n "${CLAUDE_CODE_SESSION_ID:-}" ]]; then
    log::debug "Using this session's actor | actor='claude:${CLAUDE_CODE_SESSION_ID}'"
    print -r -- "claude:${CLAUDE_CODE_SESSION_ID}"
    return 0
  fi
  log::warn "No --actor and no CLAUDE_CODE_SESSION_ID; every claim counts as another actor's"
  print -r -- ""
}

#######################################
# Warn when a --root is not in the snapshot or the scope holds no unit: a typo reads like "nothing to do".
# Arguments: $1 - unit count; $2 - missing roots, comma-separated; $3 - label ("" = none)
#######################################
warn_if_empty() {
  local units="${1}" missing_roots="${2}" label="${3}"
  if [[ -n "${missing_roots}" ]]; then
    log::warn "A --root is not open in the snapshot: closed, mistyped or another workspace | missing_roots='${missing_roots}'"
  fi
  if [[ "${units}" == "0" ]]; then
    log::warn "No unit in the scope | label='${label}' hint='check the --root or --label before calling the drain done'"
  fi
}

#######################################
# Order the snapshot into units and print them, one JSON object per line, then the counts.
# Arguments: $1 - snapshot file; $2 - actor; $3 - label ("" = any); $4.. - scope roots
# Outputs: UNITS records and key=value counts on stdout
#######################################
print_units() {
  local snapshot="${1}" actor="${2}" label="${3}"
  shift 3
  local roots_json ordered
  roots_json="$(jq -cn '$ARGS.positional' --args "${@}")"
  ordered="$(jq -c -L "${SCOPE_LIB_DIR}" --arg actor "${actor}" --arg label "${label}" --argjson roots "${roots_json}" "${ORDER_JQ}" "${snapshot}")"

  local units singles epics foreign blocked deferred
  units="$(jq '.units | length' <<<"${ordered}")"
  singles="$(jq '[.units[] | select(.kind == "single")] | length' <<<"${ordered}")"
  epics="$(jq '[.units[] | select(.kind == "epic")] | length' <<<"${ordered}")"
  foreign="$(jq '[.units[] | select(.flags | index("foreign"))] | length' <<<"${ordered}")"
  blocked="$(jq '[.units[] | select(.flags | index("blocked"))] | length' <<<"${ordered}")"
  deferred="$(jq '.deferred' <<<"${ordered}")"
  local missing_roots
  missing_roots="$(jq -r '.missing_roots | join(",")' <<<"${ordered}")"
  warn_if_empty "${units}" "${missing_roots}" "${label}"
  log::info "Ordered the snapshot | units='${units}' singles='${singles}' epics='${epics}' foreign='${foreign}' deferred='${deferred}'"

  print -r -- "=== start UNITS ==="
  jq -c '.units[]' <<<"${ordered}"
  print -r -- "=== end UNITS ==="
  cat <<EOF
actor=${actor}
units=${units}
singles=${singles}
epics=${epics}
foreign=${foreign}
blocked=${blocked}
deferred_skipped=${deferred}
missing_roots=${missing_roots}
EOF
}

# --- Help ---

help() {
  cat <<EOF
${c_green}drain_order.zsh${c_rst} — order a bd bead-map snapshot into drain units (read-only; never runs bd)

${c_bold}Usage:${c_rst}
  zsh $HOME/.claude/skills/ari-bead-drain/bin/drain_order.zsh --snapshot FILE [--actor ACTOR] [--root ID]... [--label LABEL]

${c_bold}Options:${c_rst}
  --snapshot FILE   The JSON array of \`bd list -n 0 -s open,in_progress,blocked,deferred,hooked --json\` (required)
  --actor ACTOR     The actor whose claims are this session's (default: claude:\$CLAUDE_CODE_SESSION_ID)
  --root ID         Keep only this bead and its descendants (repeatable); a root's children become units
  --label LABEL     Keep only beads carrying LABEL
  --verbose         Enable debug logging
  -h, --help        Show this help

${c_bold}Environment:${c_rst}
  ARI_BEAD_SCOPE_LIB  The directory holding the parent's scope.jq (default: ${SCOPE_LIB_DIR})

${c_bold}Order:${c_rst}
  Single beads by priority (P0 first); in a tier, lane auto, then ari (label human), then held (claimed
  by another actor); unblocked before blocked; then oldest first. Every epic unit (an epic, or a bead
  with children in the snapshot) comes after all single beads, by priority; its children unblocked
  first, then by priority. Closed and deferred beads are left out. The order is Ari's bd memory
  ari-drain-order; when they differ, the memory wins.

${c_bold}Output:${c_rst}
  One JSON object per unit between === start UNITS === and === end UNITS ===:
    rank, kind (single|epic), priority, lane (auto|ari|held|epic), id, type, status, assignee,
    flags (human, needs-advisor, advisor-planned, foreign, blocked, mine, ari-created, scope-root),
    children (an epic unit's open descendants, in order), title
  Then actor=, units=, singles=, epics=, foreign=, blocked=, deferred_skipped= (in the scope) and
  missing_roots= (--root ids not open in the snapshot; a WARN too) lines.
  \`blocked\` counts only \`blocks\` edges to beads in the snapshot; bd's own ready read decides at the claim.

${c_bold}Sample unit:${c_rst}
  {"rank":1,"kind":"single","priority":0,"lane":"auto","id":"proj-a03","type":"bug","status":"open","assignee":"","flags":[],"children":[],"title":"Area: P0 autonomous"}

${c_bold}Examples:${c_rst}
  zsh $HOME/.claude/skills/ari-bead-drain/bin/drain_order.zsh --snapshot /tmp/ari-bead-drain/<session>/snapshot.json
  zsh $HOME/.claude/skills/ari-bead-drain/bin/drain_order.zsh --snapshot /tmp/ari-bead-drain/<session>/snapshot.json --root proj-a1b
EOF
}

# --- Main ---

main() {
  check_prerequisites || exit 1

  # === PARSE ===
  local verbose=false snapshot="" actor_flag="" label=""
  local -a roots

  while (( $# > 0 )); do case "${1}" in
    -h|--help)   help; return 0 ;;
    --verbose)   verbose=true; shift ;;
    --snapshot)  snapshot="${2:?--snapshot requires a value}"; shift 2 ;;
    --actor)     actor_flag="${2:?--actor requires a value}"; shift 2 ;;
    --root)      roots+=("${2:?--root requires a value}"); shift 2 ;;
    --label)     label="${2:?--label requires a value}"; shift 2 ;;
    -*)          log::err "Unknown flag | flag='${1}'"; help; return 1 ;;
    *)           log::err "Unexpected argument | argument='${1}'"; help; return 1 ;;
  esac; done

  export VERBOSE="${verbose}"

  # === MASSAGE ===
  local actor
  actor="$(resolve_actor "${actor_flag}")"

  # === VALIDATE ===
  if [[ -z "${snapshot}" ]]; then
    log::err "Missing --snapshot | expected='a file holding bd list --json output'"
    help
    return 1
  fi
  if [[ ! -r "${snapshot}" ]]; then
    log::err "Snapshot not readable | snapshot='${snapshot}'"
    return 1
  fi
  if ! jq -e 'type == "array"' "${snapshot}" >/dev/null 2>&1; then
    log::err "Snapshot is not a JSON array | snapshot='${snapshot}' expected='the output of bd list --json'"
    return 1
  fi

  # === LOGIC ===
  print_units "${snapshot}" "${actor}" "${label}" "${roots[@]}"
}

main "$@"
