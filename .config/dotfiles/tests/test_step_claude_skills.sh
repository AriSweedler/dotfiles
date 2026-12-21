#!/usr/bin/env bash
# claude_skills: skip without the registry, fail on missing/dangling links, apply links and
# prunes through the registry skill, warn on a real dir shadowing a tier copy.
set -u
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

world_new
world_use_fixture satisfied
TIER="${HOME}/.config/claude/skills"
FARM="${HOME}/.claude/skills"

check_skills() { bump_now_secs 60; nm check --only claude_skills --json; out_json > /dev/null; }

check_skills
assert_eq "no registry → skip" skip "$(step_get claude_skills .status)"
assert_eq "reason no_registry" no_registry "$(step_get claude_skills .reason)"

# The shared tier as a checkout would leave it: the registry skill, the logging lib it
# sources, and one more skill to link.
mkdir -p "${TIER}"
cp -R "${ORIG_CONFIG_DIR}/claude/skills/ari-dotfiles-skill-registry" "${TIER}/"
cp -R "${ORIG_CONFIG_DIR}/claude/skills/ari-skill-shellscripts" "${TIER}/"
mkdir -p "${TIER}/foo"
printf -- '---\nname: foo\n---\n' > "${TIER}/foo/SKILL.md"

check_skills
assert_eq "tier held, farm empty → fail" fail "$(step_get claude_skills .status)"
assert_eq "reason links_missing" links_missing "$(step_get claude_skills .reason)"
assert_contains "detail names foo" "$(step_get claude_skills .detail)" "foo"
assert_contains "detail names the registry itself" "$(step_get claude_skills .detail)" "ari-dotfiles-skill-registry"
assert_eq "fix is apply" "dotfiles apply claude_skills" "$(step_get claude_skills .fix)"

bump_now_secs 60
nm apply claude_skills
assert_eq "apply exits 0" 0 "${RC}"
assert_eq "foo is a symlink into the tier" "${TIER}/foo" "$(readlink "${FARM}/foo")"
assert_eq "registry is a symlink into the tier" "${TIER}/ari-dotfiles-skill-registry" "$(readlink "${FARM}/ari-dotfiles-skill-registry")"

check_skills
assert_eq "linked → ok" ok "$(step_get claude_skills .status)"
assert_contains "detail counts 3" "$(step_get claude_skills .detail)" "3 skills linked"

rm -rf "${TIER}/foo"
check_skills
assert_eq "tier dir removed → fail" fail "$(step_get claude_skills .status)"
assert_contains "detail says dangling foo" "$(step_get claude_skills .detail)" "dangling='foo'"

bump_now_secs 60
nm apply claude_skills
assert_eq "apply (prune) exits 0" 0 "${RC}"
assert_no_file "dangling link pruned" "${FARM}/foo"

check_skills
assert_eq "after prune → ok" ok "$(step_get claude_skills .status)"
assert_contains "detail counts 2" "$(step_get claude_skills .detail)" "2 skills linked"

mkdir -p "${TIER}/bar" "${FARM}/bar"
check_skills
assert_eq "real dir shadows tier copy → warn" warn "$(step_get claude_skills .status)"
assert_eq "reason needs_hand" needs_hand "$(step_get claude_skills .reason)"
assert_contains "detail names bar:shadowed" "$(step_get claude_skills .detail)" "bar:shadowed"
assert_eq "needs_hand is manual" true "$(step_get claude_skills .manual)"

bump_now_secs 60
nm apply claude_skills
assert_eq "apply leaves the shadowed dir alone" 0 "${RC}"
assert_eq "bar stays a real dir" "" "$(readlink "${FARM}/bar" || true)"

# A registry whose status crashes is an error, never a clean ok.
cp "${TIER}/ari-dotfiles-skill-registry/bin/status" "${FIX}/status.orig"
printf '#!/usr/bin/env zsh\nprint -u2 "status: boom"\nexit 3\n' > "${TIER}/ari-dotfiles-skill-registry/bin/status"
check_skills
assert_eq "status crashes → error" error "$(step_get claude_skills .status)"
assert_eq "reason status_failed" status_failed "$(step_get claude_skills .reason)"
assert_contains "detail quotes its stderr" "$(step_get claude_skills .detail)" "status: boom"
cp "${FIX}/status.orig" "${TIER}/ari-dotfiles-skill-registry/bin/status"

# A Nix machine before its first switch: no ~/.config/claude, the registry only in the clone.
rm -rf "${FARM}/bar" "${TIER}/bar"
CLONE="${FIX}/clone"
mkdir -p "${CLONE}/.config/claude"
mv "${TIER}" "${CLONE}/.config/claude/skills"
export ARI_DOTFILES_DF_WORK_TREE="${CLONE}"
check_skills
# The registry ran from the clone: the farm's links into the moved tier now dangle.
assert_eq "registry found in the clone → its links checked" links_missing "$(step_get claude_skills .reason)"
assert_contains "the moved tier's links dangle" "$(step_get claude_skills .detail)" "dangling='ari-dotfiles-skill-registry"
unset ARI_DOTFILES_DF_WORK_TREE

# A clone machine: the local tier's skills live in the local-dotfiles clone, under
# local/<machine>/share/claude-skills. The first local skill creates that directory, and the
# cached ok must not hide it. Every input is backdated: the cache stores nothing while an input
# is under 2 seconds old, which would make the miss below pass without the root as an input.
mv "${CLONE}/.config/claude/skills" "${TIER}"
LDF="${FIX}/ldf"
git init -q --initial-branch=main "${LDF}"
export ARI_DOTFILES_LDF_GIT_DIR="${LDF}/.git" ARI_DOTFILES_MACHINE=testbox
bump_now_secs 60
nm apply claude_skills
assert_eq "clone machine: apply exits 0" 0 "${RC}"
age() { find "${HOME}/.claude" "${HOME}/.config/claude" "${HOME}/.local" "${HOME}/.gitmodules" "${LDF}" -exec touch -h -t 202001010000 {} + 2>/dev/null || true; }
age
check_skills
assert_eq "clone machine, no local skill → ok" ok "$(step_get claude_skills .status)"
check_skills
assert_contains "unchanged → cache hit" "$(step_get claude_skills .detail)" "cached: true"
mkdir -p "${LDF}/local/testbox/share/claude-skills/newskill"
printf -- '---\nname: newskill\n---\n' > "${LDF}/local/testbox/share/claude-skills/newskill/SKILL.md"
age
check_skills
assert_eq "first local skill in the clone → fail" fail "$(step_get claude_skills .status)"
assert_eq "reason links_missing" links_missing "$(step_get claude_skills .reason)"
assert_contains "detail names newskill" "$(step_get claude_skills .detail)" "newskill"
unset ARI_DOTFILES_LDF_GIT_DIR ARI_DOTFILES_MACHINE

if (( FAIL > 0 )); then jq -c '.steps[] | {step, status, reason, detail, fix}' "${FIX}/out.json" >&2; fi
report
