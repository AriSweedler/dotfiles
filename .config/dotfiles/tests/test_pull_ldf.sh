#!/usr/bin/env bash
# `dotfiles pull` fast-forwards the local tier's clone (~/local-dotfiles) to its upstream like a dev
# repo, and names `ldf-link --execute` when the move added or removed a file (an edit alone needs
# none); a clone ahead, off main or edited is warned about and left as it is; the old bare layout
# is not pulled; a dry run moves nothing.
set -u
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

world_new
world_use_fixture satisfied
seed_fake_repos
seed_home_baseline

# The shared tier with an origin, so the pull itself has something to pull from.
git clone -q --bare "${ARI_DOTFILES_DF_GIT_DIR}" "${FIX}/remotes/dotfiles.git"
df_git remote add origin "${FIX}/remotes/dotfiles.git"
df_git fetch -q origin
df_git branch -q --set-upstream-to=origin/main main

# ── the old bare layout: not pulled ──
BARE_LDF="${ARI_DOTFILES_LDF_GIT_DIR}"
nm pull
assert_eq "bare layout: exit 0" 0 "${RC}"
assert_contains "bare layout: one info line" "${ERR}" "local tier not pulled: not a clone"
assert_not_contains "bare layout: no local tier line" "${OUT}" "local tier"

# ── the clone layout: ~/local-dotfiles with an origin ──
LDF_ORIGIN="${FIX}/remotes/ldf.git"
LDF_WORK="${FIX}/ldf-work"   # another machine's clone, which pushes to origin
git init -q --bare --initial-branch=main "${LDF_ORIGIN}"
git clone -q "${LDF_ORIGIN}" "${LDF_WORK}" 2> /dev/null
lw() { git -C "${LDF_WORK}" -c user.name=t -c user.email=t@example.invalid -c core.hooksPath=/dev/null "$@"; }
mkdir -p "${LDF_WORK}/local/testhost/bin"
printf 'testhost mac\n' > "${LDF_WORK}/machines"
printf 'echo one\n' > "${LDF_WORK}/local/testhost/bin/one"
lw add -A && lw commit -q -m seed && lw push -q origin main
git clone -q "${LDF_ORIGIN}" "${HOME}/local-dotfiles"
export ARI_DOTFILES_LDF_GIT_DIR="${HOME}/local-dotfiles/.git"
ldf_head() { git -C "${HOME}/local-dotfiles" rev-parse HEAD; }

nm pull
assert_eq "up to date: exit 0" 0 "${RC}"
assert_not_contains "up to date: no local tier line" "${OUT}" "local tier"

# An edit on origin: the move, and no ldf-link (the links point into the clone).
printf 'echo one, edited\n' > "${LDF_WORK}/local/testhost/bin/one"
lw commit -q -am "edit one" && lw push -q origin main
nm pull
assert_eq "an edit: exit 0" 0 "${RC}"
assert_eq "an edit: fast-forwarded" "$(lw rev-parse HEAD)" "$(ldf_head)"
assert_contains "an edit: the move" "${OUT}" "local tier: "
assert_not_contains "an edit: no file in or out" "${OUT}" "in or out"
assert_not_contains "an edit: no ldf-link" "${OUT}" "ldf-link"

# A new file: the move with its count, and ldf-link.
printf 'echo two\n' > "${LDF_WORK}/local/testhost/bin/two"
lw add -A && lw commit -q -m "add two" && lw push -q origin main
before="$(ldf_head)"
nm pull --dry-run
assert_eq "dry run: exit 0" 0 "${RC}"
assert_eq "dry run: HEAD unchanged" "${before}" "$(ldf_head)"
assert_contains "dry run: would move" "${OUT}" "local tier (would move): "
assert_contains "dry run: the hint" "${OUT}" "run: ldf-link --execute"
nm pull
assert_eq "a new file: exit 0" 0 "${RC}"
assert_eq "a new file: fast-forwarded" "$(lw rev-parse HEAD)" "$(ldf_head)"
assert_contains "a new file: counted" "${OUT}" ", 1 file in or out"
assert_contains "a new file: ldf-link named" "${OUT}" "run: ldf-link --execute"
assert_eq "a new file: ldf-link is named, never run (no link made)" 0 "$([[ -e "${HOME}/.local/bin/two" ]] && echo 1 || echo 0)"

# A removal: ldf-link too (it prunes the dangling link).
lw rm -q local/testhost/bin/two && lw commit -q -m "remove two" && lw push -q origin main
nm pull
assert_contains "a removal: ldf-link named" "${OUT}" "run: ldf-link --execute"

# Ahead of origin: an unpushed commit is warned about and never replayed.
printf 'echo local\n' > "${HOME}/local-dotfiles/local/testhost/bin/mine"
git -C "${HOME}/local-dotfiles" add -A
git -C "${HOME}/local-dotfiles" -c user.name=t -c user.email=t@example.invalid -c core.hooksPath=/dev/null commit -q -m "unpushed"
printf 'echo three\n' > "${LDF_WORK}/local/testhost/bin/three"
lw add -A && lw commit -q -m "add three" && lw push -q origin main
before="$(ldf_head)"
nm pull
assert_eq "diverged: exit 0" 0 "${RC}"
assert_eq "diverged: HEAD unchanged" "${before}" "$(ldf_head)"
assert_contains "diverged: warned with the reason" "${ERR}" "local tier not fast-forwarded: has commits origin lacks"
assert_not_contains "diverged: no move line" "${OUT}" "local tier:"
git -C "${HOME}/local-dotfiles" reset -q --hard '@{u}'

# Off main: the same shape, its own reason.
lw rm -q local/testhost/bin/three && lw commit -q -m "remove three" && lw push -q origin main
git -C "${HOME}/local-dotfiles" switch -q -c side
nm pull
assert_contains "off main: warned with the reason" "${ERR}" "local tier not fast-forwarded: not on main (side)"
git -C "${HOME}/local-dotfiles" switch -q main

# Tracked edits: left alone.
printf 'edited here\n' >> "${HOME}/local-dotfiles/machines"
nm pull
assert_contains "edited: warned with the reason" "${ERR}" "local tier not fast-forwarded: uncommitted changes"
git -C "${HOME}/local-dotfiles" checkout -q -- machines

export ARI_DOTFILES_LDF_GIT_DIR="${BARE_LDF}"
report
