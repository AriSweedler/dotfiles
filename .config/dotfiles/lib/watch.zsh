# dotfiles/lib/watch.zsh — which repo paths each step reads, so a pull can name the steps its
# changes affect without running a single check.
#
#   step::watches <name> <glob>..   after step::declare in steps/<name>.zsh: zsh patterns
#                                   relative to $HOME (`*` and `**` both cross `/`); a change to
#                                   a matching path means the step may need to run
#   step::watches <name> --none "<why>"
#                                   the step reads no repo file (an installed tool, the agent),
#                                   and why; the documentation rule wants one of the two forms
#
# A step's own file is always watched (steps/<name>.zsh changed → <name>). Lives in lib/ because
# every step subprocess sources lib/ and its step file only.

typeset -gA STEP_WATCHES=() STEP_WATCH_FILE=() STEP_WATCH_NONE=()
# What reaches this machine only through `dotfiles switch`: the flake, and every clone file a
# package copies into the store (nix/pkgs/*/default.nix is the source of truth: dotfiles-cli,
# ari-zshlib, git-kit, mac-utils, notes). Their $HOME copies may be links into the clone, live for a
# script run from it, but the packaged bins read the store's copy until the switch. A file the
# switch places from the store with no package (nvim, karabiner.json, a placed bin) needs no entry:
# pull::store_placed finds it by where its $HOME path resolves.
typeset -ga WATCH_SWITCH_GLOBS=(
  '.config/dotfiles/nix/*'
  '.config/dotfiles/(cmd|lib|steps|assets)/*' '.config/bin/dotfiles'
  '.config/zsh/plugins/*' '.config/zsh/lib/cli/*' '.config/new-machine/*'
  '.config/claude/lib/tmux-pane.sh' '.config/claude/skills/ari-skill-shellscripts/lib/*.zsh'
  '.config/bash/plugins/*.bash' '.config/git/bin/git-dotfiles' '.config/bin/assets/*'
  '.config/bin/pbpastelinks-extract.swift' '.config/notif-center/ax/*' '.config/notif-center/macos/*'
)
# The CLI itself, of WATCH_SWITCH_GLOBS: the `dotfiles` on PATH is the build from before the pull,
# so its switch is the old code; the clone's entrypoint runs the new one.
typeset -ga WATCH_CLI_GLOBS=('.config/dotfiles/(cmd|lib|steps)/*' '.config/bin/dotfiles' '.config/zsh/lib/cli/*')
typeset -g WATCH_STEPS_PREFIX='.config/dotfiles/steps/'

step::watches() {
  local name="${1:?step::watches needs a step name}"; shift
  (( $# )) || { print -u2 "[ERROR] step::watches: no paths | step='${name}' want='<glob>.. or --none \"<why>\"'"; return 64; }
  STEP_WATCH_FILE[${name}]="${${funcfiletrace[1]%:*}:t:r}"
  if [[ "${1}" == --none ]]; then
    (( $# <= 2 )) || { print -u2 "[ERROR] step::watches --none takes one reason | step='${name}'"; return 64; }
    STEP_WATCH_NONE[${name}]="${2:-}"
    return 0
  fi
  STEP_WATCHES[${name}]="${STEP_WATCHES[${name}]:+${STEP_WATCHES[${name}]}"$'\n'"}${(pj:\n:)@}"
  return 0
}

# Every watch names a declared step and sits in that step's file. Exit 3 like steps::validate.
watch::validate() {
  local name rc=0
  for name in ${(k)STEP_WATCH_FILE}; do
    if (( ! ${STEPS_DECLARED[(Ie)${name}]} )); then
      print -u2 "[ERROR] watch for an undeclared step | step='${name}' file='${STEP_WATCH_FILE[${name}]}.zsh' want='step::declare ${name}'"; rc=3
    elif [[ "${STEP_WATCH_FILE[${name}]}" != "${name}" ]]; then
      print -u2 "[ERROR] watch declared in another file | step='${name}' file='${STEP_WATCH_FILE[${name}]}.zsh'"; rc=3
    fi
  done
  return "${rc}"
}

# watch::map < `git diff --name-status --no-renames` lines: what the changed paths mean, one line
# each on stdout, steps in STEPS order then any step the registry does not know (a step file
# the pull just added, when the registry was loaded from another checkout), by name:
#   step <name> <path>       <name> may need to run because <path> changed (one line per path)
#   switch <path>            <path> reaches this machine at the next `dotfiles switch`
#   removed <name> <path>    a step file was deleted; nothing to apply
# Pure: reads STEPS, STEP_WATCHES and WATCH_SWITCH_GLOBS, no git, no checks.
watch::map() {
  local line st p name glob
  local -A hits=()
  local -a switch=() removed=() extra=()
  while IFS= read -r line; do
    [[ -n "${line}" ]] || continue
    st="${line%%$'\t'*}"; p="${line#*$'\t'}"
    [[ "${st}" != "${line}" ]] || { st=M; p="${line}"; }   # a bare path is a modification
    for glob in "${WATCH_SWITCH_GLOBS[@]}"; do
      if [[ "${p}" == ${~glob} ]]; then switch+=("${p}"); break; fi
    done
    name="${${p#${WATCH_STEPS_PREFIX}}%.zsh}"
    if [[ "${p}" == "${WATCH_STEPS_PREFIX}"*.zsh && "${name}" != */* ]]; then
      if [[ "${st}" == D* ]]; then removed+=("${name} ${p}"); continue; fi
      hits[${name}]+="${p}"$'\n'
    fi
    for name in ${(k)STEP_WATCHES}; do
      for glob in "${(@f)STEP_WATCHES[${name}]}"; do
        if [[ "${p}" == ${~glob} ]]; then hits[${name}]+="${p}"$'\n'; break; fi
      done
    done
  done
  for name in ${(ok)hits}; do (( ${STEPS[(Ie)${name}]} )) || extra+=("${name}"); done
  for name in "${STEPS[@]}" "${extra[@]}"; do
    [[ -n "${hits[${name}]:-}" ]] || continue
    for p in ${(u)${(f)hits[${name}]}}; do print -r -- "step ${name} ${p}"; done
  done
  for p in "${switch[@]}"; do print -r -- "switch ${p}"; done
  for p in "${removed[@]}"; do print -r -- "removed ${p}"; done
  return 0
}
