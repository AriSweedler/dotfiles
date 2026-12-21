# step claude_skills — every skill a dotfiles tier holds is symlinked into ~/.claude/skills
# and no link dangles. The registry skill owns the classification; it is addressed by its
# shared-tier path, because on a fresh machine the symlink is exactly what does not exist yet,
# and by its clone path when that is missing too (a Nix machine before its first switch).
step::declare claude_skills --group repo --needs dotfiles_repo \
  --desc "every skill a dotfiles tier holds is symlinked into ~/.claude/skills and no link dangles" \
  --apply "links every tier-held skill into ~/.claude/skills and prunes the dangling links (the skill registry's link --prune)"
step::watches claude_skills '.config/claude/skills/**'

step::claude_skills::registry_bin() {
  local rel=.config/claude/skills/ari-dotfiles-skill-registry/bin
  if [[ ! -r "${HOME}/${rel}/status" && -r "${ARI_DOTFILES_DF_WORK_TREE}/${rel}/status" ]]; then
    print -r -- "${ARI_DOTFILES_DF_WORK_TREE}/${rel}"
    return 0
  fi
  print -r -- "${HOME}/${rel}"
}
# Machine inputs: what the registry's `status` classifies. reply: the registry's code and its
# logging lib, ~/.claude/skills and every entry (a link is fingerprinted through to its target,
# so a retarget or a dangling link changes it), each tier root and its entries, and each
# dev repo's skills/ root with the dev-repos manifest that names it. On a clone machine the
# local tier's root is the clone's local/<machine>/share/claude-skills (~/.local/share/
# claude-skills only holds what ldf-link assembled from it), named by its exact path so that
# an absent root fingerprints as '-' and the first local skill, which creates it, is a miss;
# the machine name follows the registry's ldf_machine_reply, and its file is an input too.
step::claude_skills::inputs() {
  local bin="${1}" skills="${HOME}/.claude/skills" wt root line sub
  local -a roots=("${HOME}/.config/claude/skills" "${HOME}/.local/share/claude-skills")
  reply=("${bin}/status" "${bin:h}/lib" "${bin:h}/lib/"*(N.) "${skills}/ari-skill-shellscripts/lib/logging.zsh"
         "${bin:h:h}/ari-skill-shellscripts/lib/logging.zsh" "${skills}" "${skills}/"*(N) "${skills}/.gitignore")
  if [[ "${ARI_DOTFILES_LDF_GIT_DIR:t}" == .git ]]; then
    local name_file="${ARI_DOTFILES_MACHINE_NAME_FILE:-${HOME}/.local/share/dotfiles/machine-name}" machine
    local -a words=()
    [[ -r "${name_file}" ]] && words=(${=$(<"${name_file}")})
    machine="${ARI_DOTFILES_MACHINE:-${words[1]:-${HOST%%.*}}}"
    reply+=("${name_file}")
    roots+=("${ARI_DOTFILES_LDF_WORK_TREE}/local/${machine}/share/claude-skills")
  fi
  for root in "${roots[@]}"; do reply+=("${root}" "${root}/"*(N)); done
  # Each dev repo's skills/ root, and the manifest that names them.
  reply+=("${DEV_REPOS}")
  for sub in "${SUBMODULES[@]}"; do
    wt="${ARI_DOTFILES_DF_WORK_TREE}"
    reply+=("${wt}/${sub}" "${wt}/${sub}/skills" "${wt}/${sub}/skills/"*(N))
  done
}

check::claude_skills() {
  local bin
  bin="$(step::claude_skills::registry_bin)"
  if [[ ! -r "${bin}/status" ]]; then
    verdict skip no_registry -d "skill registry not checked out | path='${bin}/status'"
    return 0
  fi
  local -a reply
  step::claude_skills::inputs "${bin}"
  cache::check step::claude_skills::live "${reply[@]}"
}

step::claude_skills::live() {
  local bin rows err rc=0
  bin="$(step::claude_skills::registry_bin)"
  err="$(mktemp)"
  rows="$(zsh "${bin}/status" --all 2>"${err}")" || rc=$?
  if (( rc != 0 )); then
    local msg="${$(<"${err}")##*$'\n'}"
    rm -f "${err}"
    verdict error status_failed -d "the registry's status exited ${rc} | bin='${bin}' stderr='${msg}'" \
      -f "zsh ${bin}/status --all"
    return 0
  fi
  rm -f "${err}"
  local -a missing dangling manual
  local line state name linked=0
  for line in "${(f)rows}"; do
    [[ "${line}" == state=* ]] || continue
    state="${${line#state=}%% *}"
    name="${line##*name=}"
    case "${state}" in
      linked) linked=$(( linked + 1 )) ;;
      missing) missing+=("${name}") ;;
      dangling) dangling+=("${name}") ;;
      shadowed|foreign|conflict) manual+=("${name}:${state}") ;;
    esac
  done
  if (( ${#missing} + ${#dangling} > 0 )); then
    verdict fail links_missing -d "missing='${(j:,:)missing}' dangling='${(j:,:)dangling}'" -f "${CLI_NAME} apply claude_skills"
    return 0
  fi
  if (( ${#manual} > 0 )); then
    verdict warn needs_hand -d "${(j:,:)manual}" -f 'zsh $HOME/.claude/skills/ari-dotfiles-skill-registry/bin/status' -m
    return 0
  fi
  verdict ok linked -d "$(plural "${linked}" 'skill linked' 'skills linked')"
}

apply::claude_skills() {
  run_mut zsh "$(step::claude_skills::registry_bin)/link" --prune --execute
}
