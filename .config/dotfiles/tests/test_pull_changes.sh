#!/usr/bin/env bash
# `dotfiles pull` names the steps its changes affect and runs none of them: the mapping
# (step::watches, watch::map) as a pure function of the changed paths, then a world's pull and
# dry-run, inside the 0.5 s budget and with no check run.
set -u
# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

world_new
LIB="${ORIG_CONFIG_DIR}/dotfiles/lib"
STEPS_DIR="${ORIG_CONFIG_DIR}/dotfiles/steps"

# map_paths STEPS_DIR < name-status lines: watch::map's lines, after the registry and its watches
# load the way a step subprocess sees the kernel (lib/*.zsh only). Fills OUT, ERR, RC.
map_paths() {
  hermetic_env
  RC=0
  env -i "${HERMETIC_ENV[@]}" "${FIX}/tools/zsh" -f -c '
    for f in "$1"/*.zsh; do source "$f"; done
    steps::load "$2" || exit 3
    watch::validate || exit 3
    watch::map' map "${LIB}" "$1" > "${FIX}/map.out" 2> "${FIX}/map.err" || RC=$?
  OUT="$(cat "${FIX}/map.out")"
  ERR="$(cat "${FIX}/map.err")"
}

# --- The mapping ---

map_paths "${STEPS_DIR}" < /dev/null
assert_eq "nothing changed: registry valid" 0 "${RC}"
assert_eq "nothing changed: no lines" "" "${OUT}"

map_paths "${STEPS_DIR}" <<'EOF'
M	.config/karabiner/karabiner.ts
M	.config/claude/skills/ari-dotfiles/SKILL.md
M	.config/dotfiles/nix/flake.lock
M	.config/dotfiles/dev-repos
EOF
assert_eq "karabiner, a skill, the dev-repos manifest; a dev repo's lock is the switch's, no step's" "step dotfiles_repo .config/dotfiles/dev-repos
step claude_skills .config/claude/skills/ari-dotfiles/SKILL.md
step karabiner .config/karabiner/karabiner.ts
step raycast_sync .config/karabiner/karabiner.ts
switch .config/dotfiles/nix/flake.lock" "${OUT}"

map_paths "${STEPS_DIR}" <<'EOF'
M	.config/dotfiles/steps/alttab.zsh
A	.config/dotfiles/steps/zz_new_step.zsh
D	.config/dotfiles/steps/old_step.zsh
EOF
assert_eq "step files: edited and new map to themselves and the switch (the CLI copies steps/), deleted is removed" "step alttab .config/dotfiles/steps/alttab.zsh
step zz_new_step .config/dotfiles/steps/zz_new_step.zsh
switch .config/dotfiles/steps/alttab.zsh
switch .config/dotfiles/steps/zz_new_step.zsh
switch .config/dotfiles/steps/old_step.zsh
removed old_step .config/dotfiles/steps/old_step.zsh" "${OUT}"

map_paths "${STEPS_DIR}" <<'EOF'
M	.config/dotfiles/lib/ui.zsh
A	.config/dotfiles/cmd/verify/new.zsh
M	.config/bin/dotfiles
M	.config/dotfiles/cmd/switch.zsh
M	README.md
EOF
assert_eq "the CLI: the switch's, no step's" "switch .config/dotfiles/lib/ui.zsh
switch .config/dotfiles/cmd/verify/new.zsh
switch .config/bin/dotfiles
switch .config/dotfiles/cmd/switch.zsh" "${OUT}"

map_paths "${STEPS_DIR}" <<'EOF'
M	.config/zsh/plugins/log.zsh
M	.config/claude/skills/ari-skill-shellscripts/lib/logging.zsh
M	.config/bash/plugins/log.bash
M	.config/claude/skills/ari-skill-shellscripts/SKILL.md
EOF
assert_eq "copied sources: the switch's; a skill's SKILL.md is not copied" "step claude_skills .config/claude/skills/ari-skill-shellscripts/lib/logging.zsh
step claude_skills .config/claude/skills/ari-skill-shellscripts/SKILL.md
switch .config/zsh/plugins/log.zsh
switch .config/claude/skills/ari-skill-shellscripts/lib/logging.zsh
switch .config/bash/plugins/log.bash" "${OUT}"

map_paths "${STEPS_DIR}" <<'EOF'
M	.config/alttab/Makefile
EOF
assert_eq "alttab's sources: alttab and the xcode it builds with" "step alttab .config/alttab/Makefile
step xcode .config/alttab/Makefile" "${OUT}"

map_paths "${STEPS_DIR}" <<'EOF'
M	.config/dotfiles/jobs/git-health/run
M	.config/raycast-snippets/snippets.json
M	.config/dotfiles/tests/test_pull.sh
EOF
assert_eq "jobs and snippets; a test maps to no step" "step dotfiles_jobs .config/dotfiles/jobs/git-health/run
step raycast_sync .config/raycast-snippets/snippets.json" "${OUT}"

# A watch must name a declared step, from that step's own file.
bad="${FIX}/bad-steps"
mkdir -p "${bad}"
printf 'step::declare one\nstep::watches nobody x\ncheck::one() { :; }\n' > "${bad}/one.zsh"
map_paths "${bad}" < /dev/null
assert_eq "undeclared watch: exit 3" 3 "${RC}"
assert_contains "undeclared watch: named" "${ERR}" "watch for an undeclared step | step='nobody'"
rm -f "${bad}/one.zsh"
printf 'step::declare one\ncheck::one() { :; }\n' > "${bad}/one.zsh"
printf 'step::declare two\nstep::watches one x\ncheck::two() { :; }\n' > "${bad}/two.zsh"
map_paths "${bad}" < /dev/null
assert_eq "watch from another file: exit 3" 3 "${RC}"
assert_contains "watch from another file: named" "${ERR}" "watch declared in another file | step='one' file='two.zsh'"

# --none: a step that reads no repo file says so; it maps nothing and is checked like a glob.
rm -f "${bad}/one.zsh" "${bad}/two.zsh"
printf 'step::declare one\nstep::watches one --none "reads the agent"\ncheck::one() { :; }\n' > "${bad}/one.zsh"
map_paths "${bad}" <<'EOF'
M	reads/the/agent
EOF
assert_eq "--none: loads" 0 "${RC}"
assert_eq "--none: maps nothing" "" "${OUT}"
printf 'step::declare two\nstep::watches one --none "elsewhere"\ncheck::two() { :; }\n' > "${bad}/two.zsh"
map_paths "${bad}" < /dev/null
assert_eq "--none from another file: exit 3" 3 "${RC}"
assert_contains "--none from another file: named" "${ERR}" "watch declared in another file | step='one' file='two.zsh'"
rm -f "${bad}/two.zsh"
printf 'step::declare one\nstep::watches one --none a b\ncheck::one() { :; }\n' > "${bad}/one.zsh"
map_paths "${bad}" < /dev/null
assert_contains "--none takes one reason" "${ERR}" "step::watches --none takes one reason | step='one'"

# --- A world's pull ---

world_use_fixture satisfied
seed_fake_repos
seed_ldf_remote
seed_home_baseline
REMOTE="${FIX}/remotes/dotfiles.git"
CLONE="${FIX}/clone"
git clone -q --bare "${ARI_DOTFILES_DF_GIT_DIR}" "${REMOTE}"
df_git remote add origin "${REMOTE}"
df_git fetch -q origin
df_git branch -q --set-upstream-to=origin/main main
git clone -q "${REMOTE}" "${CLONE}"

# remote_append FILE TEXT: a line appended to FILE on origin, hooks off.
remote_append() {
  mkdir -p "${CLONE}/$(dirname "$1")"; printf '%s\n' "$2" >> "${CLONE}/$1"
  git -C "${CLONE}" add "$1" && git -C "${CLONE}" -c core.hooksPath=/dev/null commit -q -m "edit $1"
}

nm pull
assert_eq "up to date: exit 0" 0 "${RC}"
assert_eq "up to date: one line after git's" "up to date: nothing to pull" "${OUT##*$'\n'}"

remote_append .config/karabiner/karabiner.ts '// a pulled comment'
remote_append .config/raycast-snippets/snippets.json '[]'
git -C "${CLONE}" push -q origin main
head_before="$(df_git rev-parse HEAD)"

nm pull --dry-run
assert_eq "dry-run: exit 0" 0 "${RC}"
assert_eq "dry-run: HEAD unchanged" "${head_before}" "$(df_git rev-parse HEAD)"
assert_eq "dry-run: origin fetched" "$(git -C "${CLONE}" rev-parse HEAD)" "$(df_git rev-parse origin/main)"
assert_contains "dry-run: says would" "${OUT}" "would pull 2 changed paths"
assert_contains "dry-run: names the apply" "${OUT}" "run: dotfiles apply karabiner raycast_sync"

shim_logs_reset
nm --timing pull
assert_eq "pull: exit 0 with steps affected" 0 "${RC}"
assert_eq "pull: at origin" "$(git -C "${CLONE}" rev-parse HEAD)" "$(df_git rev-parse HEAD)"
assert_contains "pull: counts the paths" "${OUT}" "pulled 2 changed paths"
assert_contains "pull: warns per step with its paths" "${OUT}" "  karabiner     .config/karabiner/karabiner.ts"
assert_contains "pull: raycast_sync for both its paths" "${OUT}" "  raycast_sync  .config/karabiner/karabiner.ts, .config/raycast-snippets/snippets.json"
assert_contains "pull: the one command" "${OUT}" "run: dotfiles apply karabiner raycast_sync"
assert_contains "pull: the warning says what changed, steps plural" "${OUT}" "the pull changed files 2 steps read; check this machine still matches:"
assert_not_contains "pull: linked files only, no switch" "${OUT}" "switch"
assert_contains "pull: logged as a warning" "${ERR}" "pulled changes affect steps | steps='karabiner,raycast_sync'"
assert_no_file "pull: no init run" "${ARI_DOTFILES_STATE_DIR}/runs"
assert_no_file "pull: no init result" "${ARI_DOTFILES_STATE_DIR}/last_result.json"
assert_eq "pull: brew never called" "" "$(shim_log brew)"
took=""
[[ "${ERR}" =~ name=\'pull_changes\'\ took=\'([0-9.]+)s\' ]] && took="${BASH_REMATCH[1]}"
assert_eq "pull: the analysis was timed" 1 "$([[ -n "${took}" ]] && echo 1 || echo 0)"
assert_eq "pull: the analysis within 0.5 s (took ${took:-?}s)" 1 "$(awk -v t="${took:-9}" 'BEGIN { print (t <= 0.5) ? 1 : 0 }')"

# --- One warning: on a terminal the stdout block is it; a kept log still gets the record ---

# Fancy output (seam + fake gum) with stderr in a file: that file is a log, so the record stays.
FAKE_GUM="${FIX}/fakegum"
printf '#!/bin/sh\nexit 0\n' > "${FAKE_GUM}"
chmod +x "${FAKE_GUM}"
remote_append .config/karabiner/karabiner.ts '// another pulled comment'
git -C "${CLONE}" push -q origin main
export ARI_DOTFILES_UI=fancy ARI_DOTFILES_GUM="${FAKE_GUM}"
nm pull --dry-run
unset ARI_DOTFILES_UI ARI_DOTFILES_GUM
assert_eq "fancy, stderr a file: exit 0" 0 "${RC}"
assert_contains "fancy, stderr a file: the block names the apply" "$(printf '%s' "${OUT}" | /usr/bin/sed -E $'s/\x1b\\[[0-9;]*m//g')" "run: dotfiles apply karabiner raycast_sync"
assert_contains "fancy, stderr a file: the record is logged" "${ERR}" "pulled changes affect steps | steps='karabiner,raycast_sync'"

# One step: the warning in the singular (the dry run above left its pull to take first).
nm pull
remote_append .config/raycast-snippets/snippets.json ''
git -C "${CLONE}" push -q origin main
nm pull
assert_contains "one step: the warning in the singular" "${OUT}" "the pull changed files 1 step reads; check this machine still matches:"
assert_contains "one step: its apply" "${OUT}" "run: dotfiles apply raycast_sync"

# --- The switch: what Nix places reaches the machine only through it ---

# The flake's lock alone: the switch, and no step.
remote_append .config/dotfiles/nix/flake.lock '{}'
git -C "${CLONE}" push -q origin main
nm pull
assert_eq "the lock: exit 0" 0 "${RC}"
assert_contains "the lock: names what Nix places" "${OUT}" "the pull changed 1 file Nix places: .config/dotfiles/nix/flake.lock"
assert_contains "the lock: the switch" "${OUT}" "run: dotfiles switch"
assert_not_contains "the lock: no apply" "${OUT}" "apply"
assert_not_contains "the lock: no step named" "${OUT}" "check this machine still matches"
assert_contains "the lock: logged" "${ERR}" "pulled changes need a switch | switch='path' fix='dotfiles switch'"

# The CLI itself: the clone's entrypoint, since the dotfiles on PATH is the old build. The world's
# cmd/ is a link to the code under test; a real copy takes the pulled file instead.
rm -f "${HOME}/.config/dotfiles/cmd"
cp -R "${ORIG_CONFIG_DIR}/dotfiles/cmd" "${HOME}/.config/dotfiles/cmd"
remote_append .config/dotfiles/cmd/zz_pulled.zsh '# a pulled verb'
remote_append .config/raycast-snippets/snippets.json ''
git -C "${CLONE}" push -q origin main
nm pull
assert_eq "the CLI: exit 0" 0 "${RC}"
assert_contains "the CLI: says why the clone's" "${OUT}" "the CLI changed: switch with the clone's, not the dotfiles on PATH"
assert_contains "the CLI: the work tree's entrypoint (HOME, in this bare layout)" "${OUT}" "run: ~/.config/bin/dotfiles switch"
assert_contains "the CLI: the step after it" "${OUT}" "run: dotfiles apply raycast_sync"
assert_eq "the CLI: switch first, then apply" "run: ~/.config/bin/dotfiles switch|run: dotfiles apply raycast_sync" \
  "$(grep '^run: ' <<< "${OUT}" | tr '\n' '|' | sed 's/|$//')"
assert_contains "the CLI: the record carries both" "${ERR}" "steps='raycast_sync' switch='clone' fix='~/.config/bin/dotfiles switch, then dotfiles apply raycast_sync'"

# pull::store_placed: a path no glob names, judged by where its $HOME copy resolves.
SP="${FIX}/store-placed"
mkdir -p "${SP}/home/.config/linked" "${SP}/store/zz"
printf 'x\n' > "${SP}/store/zz/x"; printf 'x\n' > "${SP}/home/.config/linked/y"
ln -s "${SP}/store/zz" "${SP}/home/.config/zz_placed"
ln -s "${SP}/store/zz/x" "${SP}/home/.config/stale_link"
store_placed_rc() {  # ARGS: STATUS PATH
  env -i "${HERMETIC_ENV[@]}" HOME="${SP}/home" "${FIX}/tools/zsh" -f -c '
    for f in "$1"/lib/*.zsh; do source "$f"; done
    source "$1"/cmd/pull.zsh
    pull::store_placed "$2" "$3" "$4"' rc "${ORIG_CONFIG_DIR}/dotfiles" "${SP}/home" "$@" 2>/dev/null && echo 0 || echo 1
}
hermetic_env
assert_eq "store_placed: a file under a link out of the work tree" 0 "$(store_placed_rc M .config/zz_placed/x)"
assert_eq "store_placed: a real file of the work tree is not" 1 "$(store_placed_rc M .config/linked/y)"
assert_eq "store_placed: a new file with no \$HOME copy yet" 0 "$(store_placed_rc A .config/brand/new.conf)"
assert_eq "store_placed: a new README.md is never linked" 1 "$(store_placed_rc A .config/brand/README.md)"
assert_eq "store_placed: a deleted file whose link remains" 0 "$(store_placed_rc D .config/stale_link)"
assert_eq "store_placed: a deleted file already gone" 1 "$(store_placed_rc D .config/gone)"

# pull::is_terminal, the one switch: true only when fancy and stderr is a tty.
is_terminal_rc() {
  env -i "${HERMETIC_ENV[@]}" "$@" "${FIX}/tools/zsh" -f -c '
    for f in "$1"/lib/*.zsh; do source "$f"; done
    source "$1"/cmd/pull.zsh
    pull::is_terminal' rc "${ORIG_CONFIG_DIR}/dotfiles" 2>/dev/null && echo 0 || echo 1
}
hermetic_env
assert_eq "is_terminal: plain is not" 1 "$(is_terminal_rc ARI_DOTFILES_UI=plain)"
assert_eq "is_terminal: fancy with stderr not a tty is not" 1 \
  "$(is_terminal_rc ARI_DOTFILES_UI=fancy ARI_DOTFILES_GUM="${FAKE_GUM}")"

report
