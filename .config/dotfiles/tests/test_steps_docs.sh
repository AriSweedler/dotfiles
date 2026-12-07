#!/usr/bin/env bash
# The documentation rule for the whole program (docs::gaps, cmd/steps.zsh): every step
# documented (line 1, --desc, --apply for an apply, watches), every verb's help and the top-level
# one, the declarations lint clean and _dotfiles is what they compile to. The checkout under test
# has no gap; a copy with each kind of gap names it and the edit that fixes it, and `dotfiles
# steps` shows a step's gaps in its docs column.
set -u
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

world_new

# docs_gaps ROOT: docs::gaps of the program at ROOT (its lib/ and cmd/steps.zsh), the kernel loaded
# the way a step subprocess sees it. Fills OUT (the gap lines, or 'documented: …'), ERR, RC.
docs_gaps() {
  hermetic_env
  RC=0
  env -i "${HERMETIC_ENV[@]}" "${FIX}/tools/zsh" -f -c '
    for f in "$1"/lib/*.zsh; do source "$f"; done
    source "$1"/cmd/steps.zsh || exit 3
    docs::gaps' docs "$1" > "${FIX}/docs.out" 2> "${FIX}/docs.err" || RC=$?
  OUT="$(cat "${FIX}/docs.out")"
  ERR="$(cat "${FIX}/docs.err")"
}
# The gap texts alone, and the fix of the first gap.
gaps_text() { awk -F'\t' '{ printf "%s%s", (NR > 1 ? "; " : ""), $1 }' <<< "${OUT}"; }
first_fix() { head -1 <<< "${OUT}" | cut -f2; }

# ── the checkout under test: no gap ──
docs_gaps "${ORIG_CONFIG_DIR}/dotfiles"
assert_eq "this checkout: exit 0" 0 "${RC}"
assert_contains "this checkout: documented, with what it looked at" "${OUT}" "documented: "
assert_contains "this checkout: counts the helps" "${OUT}" " helps"
nm steps
assert_eq "steps: exit 0" 0 "${RC}"
undocumented="$(awk 'NF && $6 != "ok" { print $1 ": " $6 }' <<< "${OUT}")"
assert_eq "every step of this checkout is documented" "" "${undocumented}"
# A watch or a --none on every step: the coverage the pull mapping relies on.
missing=""
for f in "${ORIG_CONFIG_DIR}"/dotfiles/steps/*.zsh; do
  n="$(basename "${f}" .zsh)"
  grep -qE "^step::watches ${n} " "${f}" || missing+=" ${n}"
done
assert_eq "every step file calls step::watches (globs or --none)" "" "${missing}"

# ── a copy of the program the test may break ──
CODE="${HOME}/.config"
rm -f "${CODE}/dotfiles/lib" "${CODE}/dotfiles/cmd" "${CODE}/dotfiles/steps" "${CODE}/bin/dotfiles"
cp -R "${ORIG_CONFIG_DIR}/dotfiles/lib" "${ORIG_CONFIG_DIR}/dotfiles/cmd" "${ORIG_CONFIG_DIR}/dotfiles/steps" "${CODE}/dotfiles/"
mkdir -p "${CODE}/zsh/lib" && cp -R "${ORIG_CONFIG_DIR}/zsh/lib/cli" "${CODE}/zsh/lib/"   # the cli library lib/cli.zsh loads
cp "${ORIG_CONFIG_DIR}/bin/dotfiles" "${CODE}/bin/dotfiles"
STEPS="${CODE}/dotfiles/steps"
copy() {  # ARGS: the world's copy of the CLI
  local verb="$1"; shift
  nm_run "${CODE}/bin/dotfiles" "${verb}" "$@"
}
docs_copy() { docs_gaps "${CODE}/dotfiles"; }

docs_copy
assert_eq "the copy, unbroken: exit 0" 0 "${RC}"

# Every gap at once: no line 1, no --desc, an apply without --apply, no watches.
printf 'step::declare zz_bare --group tools\ncheck::zz_bare() { verdict ok fine; }\napply::zz_bare() { run_mut true; }\n' > "${STEPS}/zz_bare.zsh"
docs_copy
assert_eq "undocumented: exit 1, not 3" 1 "${RC}"
assert_eq "undocumented: the fix" "dotfiles steps edit zz_bare" "$(first_fix)"
assert_eq "undocumented: what it lacks" \
  "zz_bare: line 1 is not '# step zz_bare — <summary>', no --desc, no --apply \"<what the apply changes>\", no step::watches (globs or --none \"<why it reads no repo file>\")" \
  "$(gaps_text)"
copy steps
assert_eq "steps still lists: exit 0" 0 "${RC}"
assert_eq "the docs column names the gaps" "header,--desc,--apply,watches" "$(awk '$1 == "zz_bare" { print $6 }' <<< "${OUT}")"
copy healthcheck --only zz_bare --json
assert_eq "the undocumented step itself still runs" ok "$(jq -r '.steps[] | select(.step=="zz_bare") | .status' "$(out_json)")"

# Two undocumented: both named, in run order, the fix for the first.
cat > "${STEPS}/aa_half.zsh" <<'EOF'
# step aa_half — half documented: a check-only step that claims an apply, and an empty --none.
step::declare aa_half --group repo --desc "half documented" --apply "nothing"
step::watches aa_half --none ""
check::aa_half() { verdict ok fine; }
EOF
docs_copy
assert_eq "two undocumented: the fix names the first in run order" "dotfiles steps edit aa_half" "$(first_fix)"
assert_contains "two undocumented: the first" "$(gaps_text)" \
  "aa_half: --apply but no apply::aa_half, step::watches --none without a reason; zz_bare: "

# Documented: no gap again.
cat > "${STEPS}/zz_bare.zsh" <<'EOF'
# step zz_bare — documented now.
step::declare zz_bare --group tools --desc "fine" --apply "does nothing"
step::watches zz_bare --none "reads nothing"
check::zz_bare() { verdict ok fine; }
apply::zz_bare() { run_mut true; }
EOF
cat > "${STEPS}/aa_half.zsh" <<'EOF'
# step aa_half — documented now.
step::declare aa_half --group repo --desc "fine"
step::watches aa_half '.config/aa/**'
check::aa_half() { verdict ok fine; }
EOF
docs_copy
assert_eq "fixed: exit 0" 0 "${RC}"

# ── the help rule: every verb's help, and the top-level one ──
CMD="${CODE}/dotfiles/cmd"
cat > "${CMD}/zz.zsh" <<'EOS'
# dotfiles/cmd/zz.zsh — a verb the test owns, not declared.
cmd_zz() {
  case "${1:-}" in
    --frob) ;;
  esac
}
EOS
docs_copy
assert_eq "a verb not declared: exit 1" 1 "${RC}"
assert_eq "a verb not declared: the fix" "dotfiles help --edit zz" "$(first_fix)"
assert_contains "a verb not declared: what it lacks" "$(gaps_text)" "dotfiles zz --help: not declared: 'dotfiles help --edit zz' writes the declaration"
# Declared, but still parsing a flag by hand.
cat > "${CMD}/zz.zsh" <<'EOS'
# dotfiles/cmd/zz.zsh — a verb the test owns, declared, parsing by hand.
verb::define zz 'frob the zz'
verb::usage zz 'zz [--frob]'
verb::flag zz '--frob' 'frob it'
verb::edit zz --none 'zz has nothing to edit'
cmd_zz() {
  case "${1:-}" in
    --frob) ;;
  esac
}
EOS
docs_copy
assert_eq "a flag parsed by hand: exit 1" 1 "${RC}"
assert_contains "a flag parsed by hand: named" "$(gaps_text)" "dotfiles zz --help: parses flags outside verb::parse: --frob"
# Declared and parsed by verb::parse; a hand-parsed flag in cmd/VERB/*.zsh counts too.
cat > "${CMD}/zz.zsh" <<'EOS'
# dotfiles/cmd/zz.zsh — a verb the test owns, declared.
verb::define zz 'frob the zz'
verb::usage zz 'zz [--frob]'
verb::flag zz '--frob' 'frob it'
verb::edit zz --none 'zz has nothing to edit'
cmd_zz() { local -A opts; local -a args; verb::parse zz "$@"; }
EOS
mkdir -p "${CMD}/zz"
printf 'zz_sub() {\n  case "${1}" in\n    --sub-flag) ;;\n  esac\n}\n' > "${CMD}/zz/sub.zsh"
docs_copy
assert_contains "a flag of cmd/VERB/*.zsh: named" "$(gaps_text)" "dotfiles zz --help: parses flags outside verb::parse: --sub-flag"
assert_not_contains "the declared flag is not named" "$(gaps_text)" "--frob"
rm -rf "${CMD}/zz"
docs_copy
assert_eq "a whole declaration: exit 0" 0 "${RC}"
# The top-level help is held to main()'s flags; with a verb's gap too, its fix comes first.
DISPATCH="${CODE}/dotfiles/lib/dispatch.zsh"
cp "${DISPATCH}" "${FIX}/dispatch.orig"
awk '/^help\(\) \{/ { h = 1 } h { gsub(/--timing/, "--timingx") } /^}/ { h = 0 } { print }' "${FIX}/dispatch.orig" > "${DISPATCH}"
awk '{ sub(/\x27frob it\x27/, "\x27\x27") } { print }' "${CMD}/zz.zsh" > "${CMD}/zz.zsh.tmp" && mv "${CMD}/zz.zsh.tmp" "${CMD}/zz.zsh"
docs_copy
assert_eq "top-level gap: the fix" "dotfiles help --edit" "$(first_fix)"
assert_contains "top-level gap: named" "$(gaps_text)" "dotfiles --help: flags not in it: --timing"
assert_contains "and the verb's gap after it" "$(gaps_text)" "; dotfiles zz --help: '--frob' has no description"
cp "${FIX}/dispatch.orig" "${DISPATCH}"
rm -f "${CMD}/zz.zsh"
docs_copy
assert_eq "fixed again: exit 0" 0 "${RC}"

# A registry that does not load is a gap of its own, named with the command that shows why.
printf 'step::declare zz_broken\n' > "${STEPS}/zz_broken.zsh"
docs_copy
assert_eq "a broken registry: exit 1" 1 "${RC}"
assert_eq "a broken registry: named" "steps: the registry does not load" "$(head -1 <<< "${OUT}" | cut -f1)"
assert_eq "a broken registry: the fix" "dotfiles steps" "$(first_fix)"

report
