#!/usr/bin/env zsh
# Proves drain_order.zsh on a fixture of fictional beads: P0 before P1, autonomous before `human`
# before another actor's claim in a tier, unblocked before blocked, epics after every single bead
# with their children in order, deferred and closed beads left out, --root and --label narrowing,
# and the refusals of a missing or malformed snapshot. Never runs bd.
# Run: zsh $HOME/.claude/skills/ari-bead-drain/tests/drain_order.test.zsh
set -euo pipefail

readonly SCRIPT_DIR="${0:A:h}"
readonly SKILLS_DIR="${HOME}/.claude/skills"
readonly LIB_LOGGING="${SKILLS_DIR}/ari-skill-shellscripts/lib/logging.zsh"
if [[ ! -r "${LIB_LOGGING}" ]]; then
  print -u2 "[ERROR] missing shared logging lib | path='${LIB_LOGGING}'"
  exit 1
fi
source "${LIB_LOGGING}"

readonly DRAIN_ORDER="${SCRIPT_DIR:h}/bin/drain_order.zsh"
readonly FIXTURE="${SCRIPT_DIR}/fixtures/snapshot.json"
# The parent's scope.jq: an inherited ARI_BEAD_SCOPE_LIB, else the sibling in this checkout, else the farm's.
if [[ -z "${ARI_BEAD_SCOPE_LIB:-}" && -r "${SCRIPT_DIR:h:h}/ari-bead-driven-development/lib/scope.jq" ]]; then
  export ARI_BEAD_SCOPE_LIB="${SCRIPT_DIR:h:h}/ari-bead-driven-development/lib"
fi

T="$(mktemp -d)" || exit 1
readonly T
trap 'rm -rf -- "${T}"' EXIT
export TMPDIR="${T}"

typeset -i passed=0 failed=0
out="" err="" rc=0

#######################################
# Record one check: pass when the two strings are equal.
# Arguments: $1 test name, $2 wanted, $3 got
#######################################
expect_eq() {
  local name="${1}" want="${2}" got="${3}"
  if [[ "${want}" == "${got}" ]]; then
    passed=$(( passed + 1 ))
    log::info "ok | test='${name}'"
    return 0
  fi
  failed=$(( failed + 1 ))
  log::err "FAIL | test='${name}' want='${want}' got='${got}'"
}

#######################################
# Run drain_order.zsh; stdout to $out, stderr to $err, exit code to $rc.
# Globals: DRAIN_ORDER, T, out, err, rc (written)
# Arguments: the script's flags
#######################################
run_order() {
  rc=0
  zsh "${DRAIN_ORDER}" "$@" >"${T}/out" 2>"${T}/err" || rc=$?
  out="$(<"${T}/out")"
  err="$(<"${T}/err")"
}

#######################################
# Print one field of every UNITS record, space-joined.
# Globals: out
# Arguments: $1 - jq expression for the field
#######################################
units_field() {
  print -r -- "${out}" \
    | awk '/^=== start UNITS ===$/ { on = 1; next } /^=== end UNITS ===$/ { on = 0 } on' \
    | jq -r "${1}" \
    | paste -sd ' ' -
}

#######################################
# Print the value of one key=value output line.
# Globals: out
# Arguments: $1 - key
#######################################
out_value() {
  print -r -- "${out}" | awk -F= -v k="${1}" '$1 == k { print substr($0, length(k) + 2) }'
}

test_whole_snapshot() {
  run_order --snapshot "${FIXTURE}" --actor claude:me
  expect_eq "whole: exit 0" 0 "${rc}"
  expect_eq "whole: P0 auto (oldest first), P0 human, P0 foreign, P1 auto, P1 blocked, then epics" \
    "proj-a03 proj-a07 proj-a02 proj-a04 proj-a01 proj-a05 proj-a06 proj-e1 proj-e2" "$(units_field '.id')"
  expect_eq "whole: lanes" "auto auto ari held auto auto auto epic epic" "$(units_field '.lane')"
  expect_eq "whole: epic children, unblocked first" "proj-e1.1,proj-e1.2" \
    "$(units_field 'select(.id == "proj-e1") | .children | join(",")')"
  expect_eq "whole: a foreign claim is flagged" "foreign" \
    "$(units_field 'select(.id == "proj-a04") | .flags | map(select(. == "foreign")) | join(",")')"
  expect_eq "whole: this session's claim is mine, not foreign" "mine" \
    "$(units_field 'select(.id == "proj-a05") | .flags | join(",")')"
  expect_eq "whole: blocked only by an open bead" "blocked" \
    "$(units_field 'select(.id == "proj-a06") | .flags | join(",")')"
  expect_eq "whole: Ari's bead is flagged ari-created" "human,ari-created" \
    "$(units_field 'select(.id == "proj-a02") | .flags | join(",")')"
  expect_eq "whole: needs-advisor flag" "needs-advisor" \
    "$(units_field 'select(.id == "proj-a07") | .flags | join(",")')"
  expect_eq "whole: counts" "9 7 2 1 1" \
    "$(out_value units) $(out_value singles) $(out_value epics) $(out_value foreign) $(out_value deferred_skipped)"
}

test_no_actor_makes_every_claim_foreign() {
  run_order --snapshot "${FIXTURE}" --actor claude:nobody
  expect_eq "other actor: both claims foreign" "2" "$(out_value foreign)"
  expect_eq "other actor: both claims held last in their tier" "held held" \
    "$(units_field 'select(.id == "proj-a04" or .id == "proj-a05") | .lane')"
}

test_root_scope() {
  run_order --snapshot "${FIXTURE}" --actor claude:me --root proj-e1
  expect_eq "root: the epic's children are units, the epic last" "proj-e1.2 proj-e1.1 proj-e1" "$(units_field '.id')"
  expect_eq "root: no missing root" "" "$(out_value missing_roots)"
  expect_eq "root: kinds" "single single epic" "$(units_field '.kind')"
  expect_eq "root: the root is flagged" "scope-root" \
    "$(units_field 'select(.id == "proj-e1") | .flags | map(select(. == "scope-root")) | join(",")')"
}

test_label_scope() {
  run_order --snapshot "${FIXTURE}" --actor claude:me --label human
  expect_eq "label: only the human bead" "proj-a02" "$(units_field '.id')"
}

test_missing_root_warns() {
  run_order --snapshot "${FIXTURE}" --actor claude:me --root proj-zzz
  expect_eq "missing root: exit 0" 0 "${rc}"
  expect_eq "missing root: named, no unit" "proj-zzz 0" "$(out_value missing_roots) $(out_value units)"
  expect_eq "missing root: a WARN" "1" "$(print -r -- "${err}" | awk '/WARN.*missing_roots/ { n++ } END { print n + 0 }')"
  run_order --snapshot "${FIXTURE}" --actor claude:me --label nosuchlabel
  expect_eq "label with no match: a WARN" "1" "$(print -r -- "${err}" | awk '/WARN.*No unit/ { n++ } END { print n + 0 }')"
}

test_cycle_and_bad_edges() {
  cat > "${T}/cycle.json" <<'JSON'
[
  {"id":"cy-1","title":"a","status":"open","priority":2,"issue_type":"task","parent":"cy-2","created_by":"claude:x"},
  {"id":"cy-2","title":"b","status":"open","priority":2,"issue_type":"task","parent":"cy-1","created_by":"claude:x","dependencies":[{"type":"blocks"}]}
]
JSON
  rc=0
  zsh "${DRAIN_ORDER}" --snapshot "${T}/cycle.json" --actor claude:me >"${T}/out" 2>"${T}/err" &
  local pid="${!}" waited=0
  while kill -0 "${pid}" 2>/dev/null && (( waited < 50 )); do sleep 0.1; waited=$(( waited + 1 )); done
  if kill -0 "${pid}" 2>/dev/null; then
    kill "${pid}" 2>/dev/null || true
    rc=124
  else
    wait "${pid}" || rc=$?
  fi
  expect_eq "cycle and a blocks edge with no target: ends, exit 0" 0 "${rc}"
}

test_deferred_parent_keeps_children() {
  cat > "${T}/deferred.json" <<'JSON'
[
  {"id":"df-1","title":"epic","status":"deferred","priority":3,"issue_type":"epic","created_by":"claude:x"},
  {"id":"other-7","title":"adopted child","status":"open","priority":2,"issue_type":"task","parent":"df-1","created_by":"claude:x"}
]
JSON
  run_order --snapshot "${T}/deferred.json" --actor claude:me --root df-1
  expect_eq "deferred root: its adopted child is a unit" "other-7" "$(units_field '.id')"
  expect_eq "deferred root: counted in the scope" "1" "$(out_value deferred_skipped)"
}

test_missing_parent_stays_in_the_walk() {
  cat > "${T}/missing.json" <<'JSON'
[
  {"id":"mp-2","title":"child of a closed parent","status":"open","priority":2,"issue_type":"task","parent":"mp-9","created_by":"claude:x"},
  {"id":"mp-3","title":"unrelated","status":"open","priority":2,"issue_type":"task","created_by":"claude:x"}
]
JSON
  run_order --snapshot "${T}/missing.json" --actor claude:me --root mp-9
  expect_eq "closed root: its open child is in scope" "mp-2" "$(units_field '.id')"
  expect_eq "closed root: named as missing" "mp-9" "$(out_value missing_roots)"
}

test_no_scope_lib_refused() {
  rc=0
  ARI_BEAD_SCOPE_LIB="${T}/nolib" zsh "${DRAIN_ORDER}" --snapshot "${FIXTURE}" --actor claude:me >"${T}/out" 2>"${T}/err" || rc=$?
  expect_eq "no scope lib: exit 1" 1 "${rc}"
}

test_refusals() {
  run_order --actor claude:me
  expect_eq "no snapshot: exit 1" 1 "${rc}"
  print -r -- '{"not": "an array"}' > "${T}/obj.json"
  run_order --snapshot "${T}/obj.json" --actor claude:me
  expect_eq "object snapshot: exit 1" 1 "${rc}"
  run_order --snapshot "${T}/absent.json" --actor claude:me
  expect_eq "absent snapshot: exit 1" 1 "${rc}"
  run_order --snapshot "${FIXTURE}" --bogus
  expect_eq "unknown flag: exit 1" 1 "${rc}"
}

main() {
  test_whole_snapshot
  test_no_actor_makes_every_claim_foreign
  test_root_scope
  test_label_scope
  test_missing_root_warns
  test_cycle_and_bad_edges
  test_deferred_parent_keeps_children
  test_missing_parent_stays_in_the_walk
  test_no_scope_lib_refused
  test_refusals
  log::info "Done | passed='${passed}' failed='${failed}'"
  (( failed == 0 )) || exit 1
}

main "$@"
