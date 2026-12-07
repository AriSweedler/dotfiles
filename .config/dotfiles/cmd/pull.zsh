# dotfiles/cmd/pull.zsh — `dotfiles pull`: bring the shared tier up to origin (fast-forward, or
# replay local commits on top), then name the `dotfiles switch` when the pull touched what Nix
# places, and the steps the pulled paths affect (step::watches) with the one `dotfiles apply` that
# brings the machine along. No check runs and nothing switches: that is the user's next command.
zmodload zsh/datetime   # EPOCHREALTIME / EPOCHSECONDS

# What pull::report found: the affected steps in run order, each one's paths (one per line), and
# whether a switch is due: empty, path (the dotfiles on PATH), or clone (the clone's entrypoint).
typeset -ga PULL_ORDER=()
typeset -gA PULL_WHY=()
typeset -g PULL_SWITCH="" PULL_SWITCH_CMD=""
typeset -gi PULL_LDF_LINK=0   # 1 when the local tier's move added or removed a file: ldf-link is due

verb::define pull 'update the shared tier from origin; name the switch and the steps the pulled changes need'
verb::usage pull 'pull [--dry-run]'
verb::about pull <<'EOF'
'git df fetch', then 'git df rebase --no-fork-point --autostash @{u}': a
fast-forward when nothing is local, otherwise the local commits since the
merge-base are replayed onto origin, with uncommitted edits stashed around it.
Not 'git pull --rebase': it replays from the fork-point, and a clone's reflog
can still hold the bare repo's commits, which that replay would drop. A replay
that conflicts is aborted, the tier is left as it was, and the conflicting
files are named: resolve by hand ('git df rebase --no-fork-point @{u}'), then
pull again. Then the pulled paths are read, and nothing runs:
a path Nix places (the flake, a file a package copies into the store, a
file whose \$HOME copy is the store's, a new or deleted linked file) names
'run: dotfiles switch'; when the CLI itself changed (cmd/, lib/, steps/,
bin/dotfiles), the clone's entrypoint instead, since the dotfiles on PATH is
the build from before the pull. Then each step that watches a pulled path
is named with its paths, and one 'dotfiles apply STEP..' after the switch
brings the machine along. Each dev repo
checkout (dev-repos manifest) is fetched and fast-forwarded to its origin/main, never
merged or rebased: one that is off main, edited, ahead or diverged is left alone with a
warning naming why. So is the local tier's clone (~/local-dotfiles) against its
upstream, and when that adds or removes a file, 'run: ldf-link --execute'
names the step that links it into ~/.local (nothing runs it). An ahead clone
holds a commit 'git ldf push' has not sent, and is warned about, never
replayed. A machine on the old bare local repo is not pulled.

With --edit (a terminal only), the affected steps then open in \$EDITOR as a
plan, $(help::tilde "${ARI_DOTFILES_STATE_DIR}")/pull-plan.dfpull, one
'apply|skip STEP  # paths' line each, every one apply. On save the plan is
checked line by line; an unchanged plan runs as written, one with no step
line aborts, and the 'apply' steps run in a fresh 'dotfiles apply'. A plan
with bad lines is kept: edit it again, or resume it with --edit FILE.
EOF
verb::arg pull --for edit '[PLAN]'
verb::edit pull pull::edit_cmd '[PLAN] [--dry-run]' 'after the pull, choose the steps to apply in \$EDITOR; PLAN resumes a plan that did not pass, without pulling again'
verb::flag pull '--dry-run' 'fetch, then name what the pull would bring and the steps it affects; merge nothing (edit: the apply is a dry run too)' --for 'pull, edit'
verb::env pull ARI_DOTFILES_REMOTE 'the shared repo' '${ARI_DOTFILES_REMOTE}'

plan::define pull --actions 'apply|skip' --item step

# True (0) while a rebase is stopped in the shared tier.
is_rebase_in_progress() {
  local dir
  for dir in rebase-merge rebase-apply; do
    [[ -d "$(repo_git shared rev-parse --git-path "${dir}")" ]] && return 0
  done
  return 1
}

# The pull, and on a stopped replay: name the conflicts, abort (the autostash comes back with it).
# A fetch and a rebase from the merge-base, not `git pull --rebase`: pull hands rebase the fork-point
# from origin's reflog, which in a clone nix_port made from the bare repo still holds that repo's
# commits, and the replay silently drops every local commit up to it.
pull_rebase() {
  if run_mut repo_git shared fetch --quiet && run_mut repo_git shared rebase --no-fork-point --autostash '@{u}'; then
    return 0
  fi
  if ! is_rebase_in_progress; then
    log::err "pull failed before replaying anything | fix='git df fetch && git df rebase --no-fork-point @{u}' see='the git output above'"
    return 1
  fi
  local -a conflicts=("${(@f)$(repo_git shared diff --name-only --diff-filter=U 2>/dev/null)}")
  repo_git shared rebase --abort
  log::err "local commits conflict with origin; pull aborted, nothing changed | conflicts='${(j:, :)conflicts:#}' fix='git df rebase --no-fork-point @{u}, resolve, git df rebase --continue, then dotfiles pull'"
  return 1
}

# Why a checkout is not fast-forwarded, or nothing (0) when it may be: on main, no tracked edits,
# and HEAD strictly behind TARGET. Prints the reason on stdout.
# Arguments:
#   $1 - dev repo path, or a tier name (local)
#   $2 - the ref to fast-forward to (default origin/main)
pull::dev_repo_skip_reason() {
  local repo="${1}" target="${2:-origin/main}" branch
  branch="$(repo_git "${repo}" branch --show-current 2>/dev/null)"
  [[ "${branch}" == main ]] || { print -r -- "not on main (${branch:-detached HEAD})"; return 1; }
  [[ -z "$(repo_git "${repo}" status --porcelain --untracked-files=no 2>/dev/null)" ]] || { print -r -- "uncommitted changes"; return 1; }
  repo_git "${repo}" merge-base --is-ancestor HEAD "${target}" 2>/dev/null || { print -r -- "has commits ${target/main@\{u\}/origin} lacks"; return 1; }
  return 0
}

# The local tier's clone (~/local-dotfiles, one private repo every machine clones) brought up to its
# upstream, fast-forward only, like a dev repo; never rebased: a clone ahead holds a commit
# `git ldf push` has not sent, which this pull must not replay. One off main, edited, ahead or
# diverged is left as it is with a warning naming why. A machine on the old bare layout, or a clone
# with no upstream, is not pulled (one info line). ldf-link links only tracked files, and a switch
# that changes nothing runs no activation, so when the move adds or removes a file the next command
# is `ldf-link --execute`: printed, never run (it refuses real files and tag conflicts, which a human
# settles). A dry run fetches and reports what it would move.
pull::ldf() {
  local before after reason verb n
  local -a moved
  PULL_LDF_LINK=0
  if [[ "${TIER_GIT_DIR[local]:t}" != .git ]] || ! is_repo_present local; then
    log::info "local tier not pulled: not a clone | git_dir='${TIER_GIT_DIR[local]}'"
    return 0
  fi
  # main's upstream, whatever is checked out: a clone on another branch still gets its warning.
  repo_git local rev-parse --verify --quiet 'main@{u}' > /dev/null 2>&1 || { log::info "local tier not pulled: no upstream | fix='git ldf push --set-upstream origin main'"; return 0; }
  if ! repo_git local fetch --quiet 2>/dev/null; then
    log::warn "local tier not updated: fetch failed | fix='git ldf fetch'"
    return 0
  fi
  before="$(repo_git local rev-parse HEAD 2>/dev/null)" || return 0
  after="$(repo_git local rev-parse 'main@{u}' 2>/dev/null)" || return 0
  [[ "${before}" != "${after}" ]] || return 0
  if ! reason="$(pull::dev_repo_skip_reason local 'main@{u}')"; then
    log::warn "local tier not fast-forwarded: ${reason} | fix='git ldf status -sb; git ldf pull --rebase && git ldf push'"
    return 0
  fi
  verb="local tier"; is_dry_run && verb="local tier (would move)"
  run_mut repo_git local merge --ff-only --quiet 'main@{u}' || {
    log::warn "local tier not fast-forwarded: merge refused | fix='git ldf pull --ff-only'"
    return 0
  }
  moved=(${(f)"$(repo_git local diff --name-status --no-renames --diff-filter=AD "${before}" "${after}" 2>/dev/null)"})
  n=${#moved}
  if (( n == 0 )); then print -r -- "${verb}: ${before[1,7]}..${after[1,7]}"; return 0; fi
  print -r -- "${verb}: ${before[1,7]}..${after[1,7]}, $(plural "${n}" "file" "files") in or out"
  print -r -- "run: $(ui::paint bold "ldf-link --execute")"
  PULL_LDF_LINK=1
}

# Every dev repo checkout brought up to its origin/main, fast-forward only. The pull moves the
# shared tier; each dev repo is its own clone, so it is fetched and fast-forwarded here too. One
# that is detached, off main, edited, ahead or diverged is left as it is with a warning naming why,
# never an error. A dry run fetches (that moves only origin/*) and reports what it would move.
# A fast-forward is printed to stdout as `dev repo PATH: OLD..NEW`.
pull::dev_repos() {
  local repo before after reason verb
  for repo in "${SUBMODULES[@]}"; do
    is_repo_present "${repo}" || continue
    if ! repo_git "${repo}" fetch --quiet origin 2>/dev/null; then
      log::warn "dev repo not updated: fetch failed | repo='${repo}' fix='git -C ~/${repo} fetch origin'"
      continue
    fi
    before="$(repo_git "${repo}" rev-parse HEAD 2>/dev/null)" || continue
    after="$(repo_git "${repo}" rev-parse origin/main 2>/dev/null)" || continue
    [[ "${before}" != "${after}" ]] || continue
    # Ahead of origin/main only: nothing to pull in, and nothing to warn about either.
    repo_git "${repo}" merge-base --is-ancestor "${after}" "${before}" 2>/dev/null && continue
    if ! reason="$(pull::dev_repo_skip_reason "${repo}")"; then
      log::warn "dev repo not fast-forwarded: ${reason} | repo='${repo}' fix='git -C ~/${repo} status -sb'"
      continue
    fi
    verb="dev repo"; is_dry_run && verb="dev repo (would move)"
    run_mut repo_git "${repo}" merge --ff-only --quiet origin/main || {
      log::warn "dev repo not fast-forwarded: merge refused | repo='${repo}' fix='git -C ~/${repo} pull --ff-only origin main'"
      continue
    }
    print -r -- "${verb} ${repo}: ${before[1,7]}..${after[1,7]}"
  done
}

# The changed paths between two commits, as `git diff --name-status` lines (one git call).
pull::changes() {
  repo_git shared diff --name-status --no-renames "${1}" "${2}" -- 2>/dev/null
}

# Paths, as `a, b, c` or the first three and how many more.
pull::paths() {
  local -a ps=("$@")
  if (( ${#ps} > 3 )); then print -r -- "${(j:, :)ps[1,3]}, +$(( ${#ps} - 3 )) more"
  else print -r -- "${(j:, :)ps}"
  fi
}

# pull::store_placed TOP STATUS PATH: true (0) when PATH, changed with git STATUS (A, M, D), reaches
# this machine only at the next switch though no glob names it: its $HOME copy resolves outside the
# work tree TOP (the store placed it: nvim, karabiner.json, a packaged bin), a new file has no $HOME
# copy yet (the bridge links what the switch's commit tracks), or a deleted one's link is still
# there. A README.md or .gitignore is never linked. In the bare layout TOP is HOME and every file is
# real, so only a store link counts.
pull::store_placed() {
  local top="${1}" st="${2}" p="${3}" home="${HOME}/${3}"
  [[ "${p:t}" != (README.md|.gitignore) ]] || return 1
  case "${st}" in
    A*) [[ ! -e "${home}" && ! -L "${home}" ]] && return 0 ;;
    D*) [[ -L "${home}" ]]; return ;;
  esac
  [[ -e "${home}" ]] || return 1
  [[ "${home:A}" != "${top:A}/"* ]]
}

# True (0) when a path is the CLI itself (WATCH_CLI_GLOBS): the switch must run from the clone.
pull::is_cli() {
  local glob
  for glob in "${WATCH_CLI_GLOBS[@]}"; do [[ "${1}" == ${~glob} ]] && return 0; done
  return 1
}

# What the pull brought, from `watch::map` lines and pull::store_placed: the switch when the pull
# touched what Nix places, then a warning per affected step with the paths behind it and the one
# apply. One line when nothing changed. Never runs a check.
pull::report() {
  local before="${1}" after="${2}" kind name p st line top
  local -a lines switch removed changed
  PULL_ORDER=() PULL_WHY=() PULL_SWITCH="" PULL_SWITCH_CMD=""
  ui::is_fancy || true   # decided here, before any $(…) below
  if [[ "${before}" == "${after}" ]]; then print -r -- "up to date: nothing to pull"; return 0; fi
  local changes; changes="$(pull::changes "${before}" "${after}")"
  lines=("${(@f)$(watch::map <<< "${changes}")}")
  changed=(${(f)changes})
  for p in "${lines[@]}"; do
    kind="${p%% *}"; p="${p#* }"
    case "${kind}" in
      step)    name="${p%% *}"; (( ${PULL_ORDER[(Ie)${name}]} )) || PULL_ORDER+=("${name}"); PULL_WHY[${name}]+="${p#* }"$'\n' ;;
      switch)  switch+=("${p}") ;;
      removed) removed+=("${p%% *}") ;;
    esac
  done
  top="$(repo_git shared rev-parse --show-toplevel 2>/dev/null)" || top="${HOME}"
  for line in "${changed[@]}"; do
    st="${line%%$'\t'*}"; p="${line#*$'\t'}"
    (( ${switch[(Ie)${p}]} )) && continue
    pull::store_placed "${top}" "${st}" "${p}" && switch+=("${p}")
  done
  local verb=pulled; is_dry_run && verb="would pull"
  print -r -- "${verb} $(plural "${#changed}" "changed path" "changed paths") (${before[1,7]}..${after[1,7]})"
  local switch_cmd="${CLI_NAME} switch"
  if (( ${#switch} )); then
    PULL_SWITCH=path
    for p in "${switch[@]}"; do
      pull::is_cli "${p}" || continue
      PULL_SWITCH=clone; switch_cmd="${${top:A}/#${HOME:A}/~}/.config/bin/${CLI_NAME} switch"; break
    done
    print -r -- "the pull changed $(plural "${#switch}" "file" "files") Nix places: $(pull::paths "${switch[@]}")"
    [[ "${PULL_SWITCH}" != clone ]] || print -r -- "the CLI changed: switch with the clone's, not the ${CLI_NAME} on PATH"
    print -r -- "run: $(ui::paint bold "${switch_cmd}")"
    PULL_SWITCH_CMD="${switch_cmd}"
  fi
  (( ${#removed} )) && print -r -- "step removed, nothing to apply: ${(j:, :)removed}"
  if (( ! ${#PULL_ORDER} )); then
    (( ${#switch} )) || print -r -- "nothing to switch or apply"
    pull::is_terminal || [[ -z "${PULL_SWITCH}" ]] || log::warn "pulled changes need a switch | switch='${PULL_SWITCH}' fix='${switch_cmd}'"
    return 0
  fi
  ui::paint warn "$(ui::glyph warn) the pull changed files $(plural "${#PULL_ORDER}" "step reads" "steps read"); check this machine still matches:"
  local width=0
  for name in "${PULL_ORDER[@]}"; do (( ${#name} > width )) && width=${#name}; done
  for name in "${PULL_ORDER[@]}"; do
    printf '  %-*s  %s\n' "${width}" "${name}" "$(pull::paths "${(@f)${PULL_WHY[${name}]%$'\n'}}")"
  done
  print -r -- "run: $(ui::paint bold "${CLI_NAME} apply ${PULL_ORDER[*]}")"
  # On a terminal the block above is the warning; the record goes only where a log is kept.
  pull::is_terminal && return 0
  log::warn "pulled changes affect steps | steps='${(j:,:)PULL_ORDER}'${PULL_SWITCH:+ switch='${PULL_SWITCH}'} fix='${PULL_SWITCH:+${switch_cmd}, then }${CLI_NAME} apply ${PULL_ORDER[*]}'"
}

# True (0) when the output is fancy and stderr is a terminal: no log is kept there, so the
# stdout block is the one warning.
pull::is_terminal() { ui::is_fancy && [[ -t 2 ]]; }

# The registry, for its watches; sourcing the step files runs no check. A registry that does not
# load still leaves the step-file mapping, which needs none.
pull::load_registry() {
  (( ${#STEPS} )) && return 0
  steps::load && watch::validate && return 0
  log::warn "step registry did not load; mapping step files only | fix='${CLI_NAME} steps'"
  return 0
}

cmd_pull() { pull::main 0 "$@"; }
pull::edit_cmd() { pull::main 1 "$@"; }

# pull::main EDIT ARGS..: the pull, then (EDIT 1, or --edit anywhere in ARGS) the plan.
pull::main() {
  local -i edit="${1}"; shift
  local -A opts; local -a args
  verb::parse pull "$@"
  (( ${+opts[--edit]} )) && edit=1
  (( ! ${+opts[--dry-run]} )) || export ARI_DOTFILES_DRY_RUN=1
  (( ${#args} <= edit )) || usage_error "pull: unknown argument | args='${args[*]}'"
  local start="${EPOCHREALTIME}" before after resume="${args[1]:-}"
  if (( edit )); then
    [[ -t 0 && -t 1 ]] || usage_error "pull --edit opens \$EDITOR: it needs a terminal | fix='${CLI_NAME} pull, then ${CLI_NAME} apply STEP..'"
    if [[ -n "${resume}" ]]; then
      [[ -f "${resume}" ]] || usage_error "pull --edit: no such plan file | file='${resume}'"
      pull::load_registry
      pull::edit "${resume}"
      return
    fi
  fi
  check_prerequisites git || return 1
  before="$(repo_git shared rev-parse HEAD)" || { log::err "shared tier has no HEAD | fix='${CLI_NAME} apply dotfiles_repo'"; return 1; }
  if is_dry_run; then
    # A fetch moves only origin/*, so it runs; what the pull would bring is the upstream's side.
    slow=5 step fetch repo_git shared fetch --quiet || return 1
    after="$(repo_git shared rev-parse '@{u}')" || { log::err "no upstream to pull from | fix='git df branch --set-upstream-to=origin/main'"; return 1; }
    before="$(repo_git shared merge-base HEAD "${after}")" || before="$(repo_git shared rev-parse HEAD)"
    run_mut repo_git shared rebase --no-fork-point --autostash '@{u}'
  else
    slow=5 step pull pull_rebase || return 1   # a fetch takes seconds; that is not slow
    after="$(repo_git shared rev-parse HEAD)"
  fi
  slow=5 step dev_repos pull::dev_repos
  slow=5 step local_tier pull::ldf
  log::info "pulled | took='$(elapsed "${start}")s'"
  slow=0.5 timed pull_changes pull::analyze "${before}" "${after}"
  (( edit )) || return 0
  if (( ! ${#PULL_ORDER} )); then print -r -- "pull: no step to plan"; return 0; fi
  local plan="${ARI_DOTFILES_STATE_DIR}/pull-plan.dfpull"
  mkdir -p -- "${plan:h}" || return 1
  pull::edit_file > "${plan}" || return 1
  pull::edit "${plan}"
}

# Everything after the pull: the registry, the mapping, the report. Budget 0.5 s.
pull::analyze() {
  pull::load_registry
  pull::report "${1}" "${2}"
}

# --- pull --edit: the affected steps as a plan in $EDITOR ---

# The plan for PULL_ORDER: plan::header, then `apply  <step>  # <paths>` per step. A step the
# registry does not know (a dry run of a pull that adds one) is a comment: there is nothing here
# to apply yet.
pull::edit_file() {
  local name paths
  plan::header pull \
    "${CLI_NAME} pull --edit: the steps the pulled changes affect; the note is the paths behind each." \
    "  apply   run the step: its check, then its apply when the check asks for it" \
    "  skip    leave it ('${CLI_NAME} apply STEP' later)" \
    "Save and quit to run one '${CLI_NAME} apply' of every 'apply' step; an unchanged plan runs as" \
    "written. Any step '${CLI_NAME} steps' lists may be added; a plan with no step line aborts" \
    "and applies nothing."
  [[ -z "${PULL_SWITCH}" ]] || plan::comment "run '${PULL_SWITCH_CMD}' first: the pull changed files Nix places, and this plan only applies steps"
  for name in "${PULL_ORDER[@]}"; do
    paths="$(pull::paths "${(@f)${PULL_WHY[${name}]%$'\n'}}")"
    if step::is_known "${name}"; then plan::line apply "${name}" "${paths}"
    else plan::comment "${name}: not in this checkout yet  # ${paths}"; fi
  done
}

# pull::edit_step <step>: plan::parse's item check, a step the registry knows.
pull::edit_step() { step::is_known "${1}" || { print -r -- "not a step here (${CLI_NAME} steps)"; return 1; }; }

# `pull --edit`: <plan> in one plan::edit, checked on every save, an unchanged one included
# (it runs as written). A plan with no step line aborts; one that skips every step applies
# nothing; otherwise this process becomes a fresh `dotfiles apply` of the chosen steps (the pull
# may have replaced lib/ under this one).
pull::edit() {
  local plan="${1}" bin r
  local -a reply f chosen=() planned=()
  plan::edit pull "${plan}" pull::edit_step --changed --resume "${CLI_NAME} pull --edit ${plan}" || return 1
  rm -f -- "${plan}"
  for r in "${reply[@]}"; do
    f=("${(@ps:\t:)r}")
    planned+=("${f[2]}")
    [[ "${f[1]}" != apply ]] || chosen+=("${f[2]}")
  done
  if (( ! ${#planned} )); then
    print -r -- "pull: the plan has no step line; aborted, nothing applied"
    return 0
  fi
  if (( ! ${#chosen} )); then
    print -r -- "pull: every step skipped; nothing applied"
    print -r -- "next: ${CLI_NAME} apply ${planned[*]}"
    return 0
  fi
  bin="${ARI_DOTFILES_ROOT:h}/bin/${CLI_NAME}"
  print -r -- "running: ${CLI_NAME} apply ${chosen[*]}"
  exec "${bin}" apply "${chosen[@]}"
}
