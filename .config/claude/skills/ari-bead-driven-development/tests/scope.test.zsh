#!/usr/bin/env zsh
# Proves lib/scope.jq on fictional bead maps: a root, a parent chain, a hierarchical id whose middle
# parent is missing, an id that only shares a prefix, a parent cycle, no roots, and every holder case.
# Runs no bd.
# Run: zsh $HOME/.claude/skills/ari-bead-driven-development/tests/scope.test.zsh
set -euo pipefail

readonly SCRIPT_DIR="${0:A:h}"
readonly LIB_DIR="${SCRIPT_DIR:h}/lib"
readonly SKILLS_DIR="${HOME}/.claude/skills"
readonly LIB_LOGGING="${SKILLS_DIR}/ari-skill-shellscripts/lib/logging.zsh"
if [[ ! -r "${LIB_LOGGING}" ]]; then
  print -u2 "[ERROR] missing shared logging lib | path='${LIB_LOGGING}'"
  exit 1
fi
source "${LIB_LOGGING}"

readonly SELF="claude:6efd6194-3949-4fd7-9dc2-ce7b1287ad40"
readonly OTHER="claude:0b8f2c64-7d1e-4c3a-9a55-2f1d6e8b7c10"
# beads-amm was adopted under beads-xy9.2; beads-orp's parent beads-zz1 is closed (unmapped) and was
# under beads-xy9; beads-emp has an empty parent; beads-cy1 and beads-cy2 are each other's parent.
readonly MAP='{
  "beads-xy9": {},
  "beads-xy9.2": {"parent": "beads-xy9"},
  "beads-amm": {"parent": "beads-xy9.2"},
  "beads-xy90": {},
  "beads-q2r": {},
  "beads-orp": {"parent": "beads-zz1"},
  "beads-emp": {"parent": ""},
  "beads-cy1": {"parent": "beads-cy2"},
  "beads-cy2": {"parent": "beads-cy1"}
}'

typeset -i passed=0 failed=0

#######################################
# Compare one result with the expected value and count it.
# Globals: passed, failed
# Arguments: $1 = test name; $2 = want; $3 = got
#######################################
expect() {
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
# Run a filter with scope.jq included, the map as $m and the roots as $roots.
# Arguments: $1 = input JSON; $2 = roots JSON array; $3 = filter
#######################################
run_jq() {
  jq -c -L "${LIB_DIR}" --argjson m "${MAP}" --argjson roots "${2}" "include \"scope\"; ${3}" <<<"${1}"
}

main() {
  if ! command -v jq >/dev/null; then
    log::err "Missing required commands | missing='jq'"
    return 1
  fi

  expect "a root is in its own scope" true "$(run_jq '"beads-xy9"' '["beads-xy9"]' 'inscope($roots; $m)')"
  expect "a parent chain reaches the root" true "$(run_jq '"beads-amm"' '["beads-xy9"]' 'inscope($roots; $m)')"
  expect "a hierarchical id holds with its middle parent unmapped" true "$(run_jq '"beads-xy9.6.1"' '["beads-xy9"]' 'inscope($roots; $m)')"
  expect "a shared prefix is not a child" false "$(run_jq '"beads-xy90"' '["beads-xy9"]' 'inscope($roots; $m)')"
  expect "another root's bead is out of scope" false "$(run_jq '"beads-q2r"' '["beads-xy9"]' 'inscope($roots; $m)')"
  expect "a second root brings its bead in" true "$(run_jq '"beads-q2r"' '["beads-xy9","beads-q2r"]' 'inscope($roots; $m)')"
  expect "no roots means no bead is in scope" false "$(run_jq '"beads-xy9"' '[]' 'inscope($roots; $m)')"
  expect "the walk lists itself first, then each parent" '["beads-amm","beads-xy9.2","beads-xy9"]' "$(run_jq '"beads-amm"' '[]' 'ancestors($m)')"
  expect "an unmapped closed parent ends the walk after its id" '["beads-orp","beads-zz1"]' "$(run_jq '"beads-orp"' '[]' 'ancestors($m)')"
  expect "a bead under an unmapped closed parent reads out of scope" false "$(run_jq '"beads-orp"' '["beads-xy9"]' 'inscope($roots; $m)')"
  expect "an empty parent is not an ancestor" '["beads-emp"]' "$(run_jq '"beads-emp"' '[]' 'ancestors($m)')"
  expect "a parent cycle stops at 64 ids" 64 "$(run_jq '"beads-cy1"' '[]' 'ancestors($m) | length')"
  expect "a parent cycle outside the scope is out" false "$(run_jq '"beads-cy1"' '["beads-xy9"]' 'inscope($roots; $m)')"

  expect "an unassigned bead is held by none" '"none"' "$(run_jq '{"assignee": null}' '[]' "holder(\"${SELF}\")")"
  expect "an empty assignee is held by none" '"none"' "$(run_jq '{"assignee": ""}' '[]' "holder(\"${SELF}\")")"
  expect "this session's claim is self" '"self"' "$(run_jq "{\"assignee\": \"${SELF}\"}" '[]' "holder(\"${SELF}\")")"
  expect "another session's claim is other" '"other"' "$(run_jq "{\"assignee\": \"${OTHER}\"}" '[]' "holder(\"${SELF}\")")"
  expect "a bare claude claim is other" '"other"' "$(run_jq '{"assignee": "claude"}' '[]' "holder(\"${SELF}\")")"
  expect "an empty actor makes a claim other" '"other"' "$(run_jq "{\"assignee\": \"${SELF}\"}" '[]' 'holder("")')"

  cat <<OUT
passed=${passed}
failed=${failed}
OUT
  (( failed == 0 ))
}

main "$@"
