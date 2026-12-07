#!/usr/bin/env bash
# The Documentation rule for tests (test::doc_gaps, cmd/test.zsh): a hermetic tests/test_*.sh says
# what it checks on line 2, a plugin *.test.zsh names an existing target on line 1 ('# Tests for
# <file>'); one that does not is a gap naming `dotfiles test --edit NAME`. A plugin with no suite
# is counted, never a gap. A unit tests/suites.manifest lists keeps its suite. The real suites of
# this checkout have no gap.
set -u
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

world_new

# suite_gaps: test::doc_gaps of the checkout under test, the kernel loaded the way a step
# subprocess sees it; the ARI_DOTFILES_* seams this shell exports pass through. Fills OUT, ERR, RC.
suite_gaps() {
  hermetic_env
  local -a seams=()
  local v
  for v in ARI_DOTFILES_ZSH_PLUGINS ARI_DOTFILES_TESTS ARI_DOTFILES_SUITES_MANIFEST ARI_DOTFILES_SUITES_ROOT; do
    [[ -n "${!v:-}" ]] && seams+=("${v}=${!v}")
  done
  RC=0
  env -i "${HERMETIC_ENV[@]}" "${seams[@]}" "${FIX}/tools/zsh" -f -c '
    for f in "$1"/lib/*.zsh; do source "$f"; done
    source "$1"/cmd/test.zsh || exit 3
    test::doc_gaps' suites "${ORIG_CONFIG_DIR}/dotfiles" > "${FIX}/suites.out" 2> "${FIX}/suites.err" || RC=$?
  OUT="$(cat "${FIX}/suites.out")"
  ERR="$(cat "${FIX}/suites.err")"
}
gaps_text() { awk -F'\t' '{ printf "%s%s", (NR > 1 ? "; " : ""), $1 }' <<< "${OUT}"; }
first_fix() { head -1 <<< "${OUT}" | cut -f2; }

# ── this checkout's own suites: every one documented ──
suite_gaps
assert_eq "this checkout: exit 0" 0 "${RC}"
assert_contains "this checkout: documented" "${OUT}" "documented: "
assert_contains "this checkout: plugins without a suite are a count" "${OUT}" "plugins have no suite"

# ── fixture suites, through the seams ──
PLUG="${FIX}/plugins"
SUITES="${FIX}/tests"
mkdir -p "${PLUG}" "${SUITES}"
export ARI_DOTFILES_ZSH_PLUGINS="${PLUG}" ARI_DOTFILES_TESTS="${SUITES}"
printf '# foo\n' > "${PLUG}/foo.zsh"
printf '# Tests for foo.zsh — the foo helpers.\n' > "${PLUG}/foo.test.zsh"
printf '# Tests for ~/.config/bin/dotfiles.\n' > "${PLUG}/entry.test.zsh"
printf '# bare\n' > "${PLUG}/bare.zsh"
printf '# lonely\n' > "${PLUG}/lonely.zsh"
printf '# the runner\n' > "${PLUG}/run_tests.zsh"
printf '#!/usr/bin/env bash\n# bar: what it checks.\n' > "${SUITES}/test_bar.sh"
printf '#!/usr/bin/env bash\n# baz: what it checks.\n' > "${SUITES}/test_baz.sh"
printf '#!/usr/bin/env bash\n' > "${SUITES}/run.sh"

suite_gaps
assert_eq "documented: exit 0" 0 "${RC}"
assert_contains "documented: the counts" "${OUT}" "2 hermetic and 2 plugin suites say what they test; 2 plugins have no suite; 0 audited units hold their suite"

# A hermetic suite with no description on line 2.
printf '#!/usr/bin/env bash\nset -u\n' > "${SUITES}/test_baz.sh"
suite_gaps
assert_eq "no line 2: exit 1" 1 "${RC}"
assert_contains "no line 2: names the file" "$(gaps_text)" "tests/test_baz.sh: line 2 is not a '# ' line saying what it checks"
assert_eq "no line 2: the fix" "dotfiles test --edit baz" "$(first_fix)"
printf '#!/usr/bin/env bash\n# baz: what it checks.\n' > "${SUITES}/test_baz.sh"
printf '#!/usr/bin/env bash\n#\n' > "${SUITES}/test_foo.sh"
suite_gaps
assert_eq "named like a plugin suite: the fix spells test_NAME" "dotfiles test --edit test_foo" "$(first_fix)"
rm -f "${SUITES}/test_foo.sh"

# A plugin suite without '# Tests for', and one whose target does not exist.
printf '# Checks foo.\n' > "${PLUG}/foo.test.zsh"
printf '# Tests for gone.zsh.\n' > "${PLUG}/bare.test.zsh"
suite_gaps
assert_eq "plugin headers: exit 1" 1 "${RC}"
assert_contains "no '# Tests for': named" "$(gaps_text)" "zsh/plugins/foo.test.zsh: line 1 is not '# Tests for <file>'"
assert_contains "missing target: named" "$(gaps_text)" "zsh/plugins/bare.test.zsh: '# Tests for gone.zsh.' names no file"
assert_contains "the fix names the first" "$(first_fix)" "dotfiles test --edit "
rm -f "${PLUG}/bare.test.zsh"
printf '# Tests for foo.zsh.\n' > "${PLUG}/foo.test.zsh"
suite_gaps
assert_eq "fixed: exit 0 again" 0 "${RC}"

# ── the manifest: an audited unit keeps its suite ──
ROOT="${FIX}/root"
mkdir -p "${ROOT}/bin" "${ROOT}/tests"
printf 'x\n' > "${ROOT}/bin/tool"; printf 'x\n' > "${ROOT}/tests/test_tool.sh"; printf 'x\n' > "${ROOT}/bin/other"
printf '# a comment line\nbin/tool  tests/test_tool.sh\nbin/other tests/test_tool.sh\n' > "${FIX}/suites.manifest"
export ARI_DOTFILES_SUITES_MANIFEST="${FIX}/suites.manifest" ARI_DOTFILES_SUITES_ROOT="${ROOT}"
suite_gaps
assert_eq "manifest held: exit 0" 0 "${RC}"
assert_contains "manifest held: counted" "${OUT}" "2 audited units hold their suite"
rm -f "${ROOT}/tests/test_tool.sh"
suite_gaps
assert_eq "a suite gone: exit 1" 1 "${RC}"
assert_contains "a suite gone: names the unit and the suite" "$(gaps_text)" "bin/tool lost its suite tests/test_tool.sh"
assert_contains "a suite gone: the fix" "$(first_fix)" "restore the suite, or edit ${SUITES}/suites.manifest"
printf 'x\n' > "${ROOT}/tests/test_tool.sh"; rm -f "${ROOT}/bin/other"
suite_gaps
assert_contains "a unit gone: its line must go" "$(gaps_text)" "suites.manifest: bin/other is gone; remove its line"
printf 'bin/tool  tests/test_tool.sh  extra\n' > "${FIX}/suites.manifest"
suite_gaps
assert_contains "a malformed line: named" "$(gaps_text)" "is not 'unit suite'"
rm -f "${FIX}/suites.manifest"
suite_gaps
assert_eq "no manifest: nothing promised, exit 0" 0 "${RC}"
unset ARI_DOTFILES_SUITES_MANIFEST ARI_DOTFILES_SUITES_ROOT

assert_no_mutation "read-only"

if (( FAIL > 0 )); then printf '%s\n' "${ERR}" | tail -n 30 >&2; fi
report
