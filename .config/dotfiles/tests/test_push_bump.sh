#!/usr/bin/env bash
# `dotfiles push`'s pointer bump pins the commit it just pushed: `nix flake lock --override-input
# <input> github:<owner>/<repo>/<sha>`, never a branch lookup. Proven on bump_pointer itself, with
# the nix shim's cached-rev mode (NIX_SHIM_UPDATE_REV) standing in for a rate-limited lookup that
# would otherwise decide which rev lands in flake.lock, and the real pre-commit hook guarding the
# commit it makes.
set -u
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

PUSH_ZSH="${ORIG_CONFIG_DIR}/dotfiles/cmd/push.zsh"

# pz SCRIPT [ARG…]: the kernel plus cmd/push.zsh in the hermetic environment, then SCRIPT (zsh)
# with ARGs as its positional parameters; captures OUT, ERR, RC.
pz() {
  local script="$1"; shift
  hermetic_env
  RC=0
  env -i "${HERMETIC_ENV[@]}" "${FIX}/tools/zsh" -c 'for f in "$1"/*.zsh(N); do source "${f}"; done; source "$2"; s="$3"; shift 3; eval "${s}"' _ \
    "${ORIG_CONFIG_DIR}/dotfiles/lib" "${PUSH_ZSH}" "${script}" "$@" > "${FIX}/pz.out" 2> "${FIX}/pz.err" || RC=$?
  OUT="$(cat "${FIX}/pz.out")"
  ERR="$(cat "${FIX}/pz.err")"
}

# bump PATH: bump_pointer for ~/PATH, with PUSH_ROWS in the caller's scope, so the row it records
# comes back in ROWS; RC is bump_pointer's.
bump() {
  pz 'local -a PUSH_ROWS=()
    bump_pointer "$1"
    rc=$?
    print -rl -- "${PUSH_ROWS[@]}"
    (( rc == 0 )) || exit "${rc}"' "$1"
  ROWS="${OUT}"
}

# ── A world: the shared tier with a lock, and one dev repo pushed past it ────

world_new
seed_fake_repos

# The dev repo: A published and locked, B pushed to origin/main (what a push leaves behind), C on
# a branch nobody published — the rev a stale cache could hand a lookup.
PINNED="${HOME}/.config/pinned"
PINNED_BARE="${FIX}/remotes/pinned.git"
git init -q --initial-branch=main "${PINNED}"
printf 'one\n' > "${PINNED}/f"
git -C "${PINNED}" add f && git -C "${PINNED}" commit -q -m one
git init -q --bare --initial-branch=main "${PINNED_BARE}"
git -C "${PINNED}" push -q "${PINNED_BARE}" main
git -C "${PINNED}" fetch -q "${PINNED_BARE}" main:refs/remotes/origin/main
git -C "${PINNED}" remote add origin "https://github.com/test/pinned.git"
A_SHA="$(git -C "${PINNED}" rev-parse HEAD)"

world_dev_repos .config/pinned
world_lock_dev .config/pinned "${A_SHA}"
df_git add "${HOME}/.config/dotfiles/dev-repos" "${HOME}/.config/dotfiles/nix/flake.lock"
df_git -c core.hooksPath=/dev/null commit -q -m "submodules"

# The shared tier's real pre-commit hook: it refuses a lock rev that is not on the dev repo's
# origin/main, so a bump that lands commits a published rev.
mkdir -p "${ARI_DOTFILES_DF_HOOKS}"
cp "${PRE_COMMIT_HOOK:-$(dirname "${REPO_DIR}")/git/dotfiles-hooks/pre-commit}" "${ARI_DOTFILES_DF_HOOKS}/pre-commit"
chmod +x "${ARI_DOTFILES_DF_HOOKS}/pre-commit"

printf 'two\n' >> "${PINNED}/f"
git -C "${PINNED}" commit -q -am two
git -C "${PINNED}" push -q "${PINNED_BARE}" main
git -C "${PINNED}" fetch -q "${PINNED_BARE}" main:refs/remotes/origin/main
B_SHA="$(git -C "${PINNED}" rev-parse HEAD)"
git -C "${PINNED}" checkout -q -b cache
printf 'cache\n' >> "${PINNED}/f"
git -C "${PINNED}" commit -q -am cache
C_SHA="$(git -C "${PINNED}" rev-parse HEAD)"
git -C "${PINNED}" checkout -q main
LOCK="${HOME}/.config/dotfiles/nix/flake.lock"
T=$'\t'
# locked_rev: the lock's rev for the pinned input.
locked_rev() { jq -r '.nodes.pinned.locked.rev // empty' "${LOCK}"; }

# ── Dry run: the plan, and no nix at all ────────────────────────────────────

export ARI_DOTFILES_DRY_RUN=1
shim_logs_reset
bump .config/pinned
unset ARI_DOTFILES_DRY_RUN
assert_eq "dry-run: rc 0" 0 "${RC}"
assert_eq "dry-run: one would-bump row" "pinned pointer${T}would bump${T}${B_SHA}${T}${T}" "${ROWS}"
assert_contains "dry-run: says what it would bump from and to" "${ERR}" "dry-run, would bump | repo='.config/pinned' input='pinned' from='${A_SHA:0:7}' to='${B_SHA:0:7}'"
assert_eq "dry-run: nix never runs" "" "$(shim_log nix)"
assert_eq "dry-run: the lock is untouched" "${A_SHA}" "$(locked_rev)"

# ── A dev repo that is not on GitHub has no slug to pin ────────────────────

shim_logs_reset
pz 'SUBMODULE_URL[.config/pinned]="https://gitlab.com/x/y.git"
  local -a PUSH_ROWS=()
  bump_pointer .config/pinned
  rc=$?
  print -rl -- "${PUSH_ROWS[@]}"
  (( rc == 0 )) || exit "${rc}"'
assert_eq "not a GitHub slug: rc 1" 1 "${RC}"
assert_contains "not a GitHub slug: says why and names the fix" "${ERR}" \
  "pointer not bumped: the dev repo's url is not a GitHub slug | repo='.config/pinned' url='https://gitlab.com/x/y.git' fix='dev-repos: url = https://github.com/<owner>/<repo>.git'"
assert_eq "not a GitHub slug: nix never runs" "" "$(shim_log nix)"
assert_eq "not a GitHub slug: the lock is untouched" "${A_SHA}" "$(locked_rev)"
assert_eq "not a GitHub slug: one failed row" "pinned pointer${T}failed${T}${B_SHA}${T}${T}" "${OUT}"

# ── The bump pins the pushed rev, whatever a lookup would resolve ───────────

# A rate-limited GitHub ref lookup falls back to Nix's cache and resolves a commit that is not the
# one just pushed: C here. The bump must not consult it.
export NIX_SHIM_UPDATE_REV="${C_SHA}"
shim_logs_reset
bump .config/pinned
unset NIX_SHIM_UPDATE_REV
assert_eq "bump: rc 0" 0 "${RC}"
assert_contains "bump: pins the pushed rev through the input's GitHub slug" "$(shim_log nix)" \
  "flake lock --override-input pinned github:test/pinned/${B_SHA} path:${HOME}/.config/dotfiles/nix"
assert_not_contains "bump: no branch lookup runs" "$(shim_log nix)" "flake update"
assert_eq "bump: the lock holds the pushed rev, not the cached one" "${B_SHA}" "$(locked_rev)"
assert_eq "bump: the lock names the input's owner and repo" "github test pinned" \
  "$(jq -r '.nodes.pinned.locked | "\(.type) \(.owner) \(.repo)"' "${LOCK}")"
assert_eq "bump: the commit message names the pushed rev and its subject" "pinned: bump to ${B_SHA:0:7} (two)" \
  "$(df_git log -1 --format=%s)"
assert_eq "bump: one bumped row" "pinned pointer${T}bumped${T}${B_SHA}${T}${T}" "${ROWS}"

# ── At the pointer: nothing to do, and no nix ───────────────────────────────

shim_logs_reset
bump .config/pinned
assert_eq "at the pointer: rc 2 (nothing to do)" 2 "${RC}"
assert_eq "at the pointer: no nix call" "" "$(shim_log nix)"
assert_eq "at the pointer: the lock stays" "${B_SHA}" "$(locked_rev)"

printf 'suites: %s passed, %s failed\n' "${PASS}" "${FAIL}"
(( FAIL == 0 ))
