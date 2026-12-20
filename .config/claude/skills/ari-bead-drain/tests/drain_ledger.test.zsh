#!/usr/bin/env zsh
# Proves drain_ledger.zsh in a throwaway root: --path before --init names the same path and says it
# does not exist, --init creates the four tables, a second --init keeps the file and its rows, and a
# missing session id, a bad one, or no mode is refused.
# Run: zsh $HOME/.claude/skills/ari-bead-drain/tests/drain_ledger.test.zsh
set -euo pipefail

readonly SCRIPT_DIR="${0:A:h}"
readonly SKILLS_DIR="${HOME}/.claude/skills"
readonly LIB_LOGGING="${SKILLS_DIR}/ari-skill-shellscripts/lib/logging.zsh"
if [[ ! -r "${LIB_LOGGING}" ]]; then
  print -u2 "[ERROR] missing shared logging lib | path='${LIB_LOGGING}'"
  exit 1
fi
source "${LIB_LOGGING}"

readonly DRAIN_LEDGER="${SCRIPT_DIR:h}/bin/drain_ledger.zsh"

T="$(mktemp -d)" || exit 1
readonly T
trap 'rm -rf -- "${T}"' EXIT
export TMPDIR="${T}"
export ARI_BEAD_DRAIN_ROOT="${T}/root"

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
# Run drain_ledger.zsh with no inherited session id; stdout to $out, exit code to $rc.
# Globals: DRAIN_LEDGER, T, out, rc (written)
# Arguments: the script's flags
#######################################
run_ledger() {
  rc=0
  env -u CLAUDE_CODE_SESSION_ID zsh "${DRAIN_LEDGER}" "$@" >"${T}/out" 2>"${T}/err" || rc=$?
  out="$(<"${T}/out")"
  err="$(<"${T}/err")"
}

#######################################
# Print the value of one key=value output line.
# Globals: out
# Arguments: $1 - key
#######################################
out_value() {
  print -r -- "${out}" | awk -F= -v k="${1}" '$1 == k { print substr($0, length(k) + 2) }'
}

test_path_then_init_then_init() {
  local want="${T}/root/sess-1/ledger.md" before after
  run_ledger --path --session sess-1
  expect_eq "path first: exit 0" 0 "${rc}"
  expect_eq "path first: the path" "${want}" "$(out_value ledger)"
  expect_eq "path first: not there yet" "false" "$(out_value exists)"
  expect_eq "path first: creates nothing" "false" "$([[ -e "${want}" ]] && print true || print false)"

  run_ledger --init --session sess-1 --scope "epic proj-e1"
  expect_eq "init: created" "true" "$(out_value created)"
  expect_eq "init: no temp file left" "ledger.md" "$(ls -A "${want:h}" | paste -sd ' ' -)"
  expect_eq "init: same path" "${want}" "$(out_value ledger)"
  local table
  expect_eq "init: dir and scope printed" "${want:h} epic proj-e1" "$(out_value dir) $(out_value scope)"
  for table in Triage Branches Sessions Asked Trust; do
    expect_eq "init: ${table} table" "1" "$(awk -v h="## ${table}" '$0 == h { n++ } END { print n + 0 }' "${want}")"
  done
  expect_eq "init: scope in the header" "1" "$(awk '/^- Scope: epic proj-e1$/ { n++ } END { print n + 0 }' "${want}")"

  print -r -- "| proj-a01 | 1 | AUTO-S | fixture row | open |" >> "${want}"
  before="$(<"${want}")"
  run_ledger --init --session sess-1 --scope "something else"
  after="$(<"${want}")"
  expect_eq "re-init: not created again" "false" "$(out_value created)"
  expect_eq "re-init: file and rows kept" "${before}" "${after}"
  expect_eq "re-init: the kept scope printed" "epic proj-e1" "$(out_value scope)"
  expect_eq "re-init with another scope: a WARN" "1" "$(print -r -- "${err}" | awk '/WARN.*another scope/ { n++ } END { print n + 0 }')"

  run_ledger --path --session sess-1
  expect_eq "path after: same path, exists" "${want} true" "$(out_value ledger) $(out_value exists)"
}

test_scope_newline_is_flattened() {
  run_ledger --init --session sess-nl --scope $'line one\nline two'
  expect_eq "newline in scope: one header line" "line one line two" "$(out_value scope)"
}

test_session_from_env() {
  rc=0
  CLAUDE_CODE_SESSION_ID=sess-env zsh "${DRAIN_LEDGER}" --path >"${T}/out" 2>"${T}/err" || rc=$?
  out="$(<"${T}/out")"
  expect_eq "env session: used" "${T}/root/sess-env/ledger.md" "$(out_value ledger)"
}

test_refusals() {
  run_ledger --path
  expect_eq "no session: exit 1" 1 "${rc}"
  run_ledger --path --session ../escape
  expect_eq "bad session: exit 1" 1 "${rc}"
  run_ledger --session sess-1
  expect_eq "no mode: exit 1" 1 "${rc}"
  run_ledger --init --path --session sess-1
  expect_eq "two modes: exit 1" 1 "${rc}"
}

main() {
  test_path_then_init_then_init
  test_scope_newline_is_flattened
  test_session_from_env
  test_refusals
  log::info "Done | passed='${passed}' failed='${failed}'"
  (( failed == 0 )) || exit 1
}

main "$@"
