# 1) Load the 'compinit' function into the shell
autoload -U compinit

# 2) Use 'zstyle' to set some nice config options

# When there's not enough space to list all the completion options on one
# screen, we print a prompt telling the user that there's a long list.
#
# * %p is how far along we are. TOP, 40%, 80%, etc.
# * '%S' and '%s' start and end 'Standout' styling respectively
zstyle ':completion:*' list-prompt '%SHi Ari :), lots of options! At %p.%s'

# Allow for case-insensitive matches
zstyle ':completion:*' matcher-list 'm:{[:lower:]}={[:upper:]} r:|[._-]=** r:|=**'

# Treat multiple consecutive slashes as a single slash
zstyle ':completion:*' squeeze-slashes true

# Highlight the background of the selected item in the menu light blue
zstyle ':completion:*' menu select
zstyle ':completion:*' list-colors 'ma=30;46'  # Black text on cyan background

# 3) Tell the completion subsystem to use the following files
ZCACHE="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
[[ -d "${ZCACHE}" ]] || mkdir -p "${ZCACHE}"
zstyle ':completion:*' cache-path "${ZCACHE}/zcompcache"
# -C skips compaudit's scan of every file in fpath; delete the dump to rebuild it after adding
# completion files.
zcompdump="${ZCACHE}/zcompdump-$ZSH_VERSION"
if [[ -r "${zcompdump}" ]]; then
  compinit -C -d "${zcompdump}"
else
  compinit -d "${zcompdump}"
fi
unset ZCACHE zcompdump

# 4) Register my autoloadable functions and completions (ZDOTDIR)
fpath=("$ZDOTDIR/functions" $fpath)
for fxn in "${ZDOTDIR}/functions"/*(N-.:t); do
  autoload -z "$fxn"
done

fpath=("$ZDOTDIR/completions" $fpath)
for comp_fxn in "${ZDOTDIR}/completions"/*(N-.:t); do
  autoload -z "$comp_fxn"
  if [ -x "$comp_fxn" ]; then
    log::warn "Completion function is not executable | comp_fxn='$comp_fxn'"
    continue
  fi
  compdef "$comp_fxn" "${comp_fxn#_}"
done

# 5) Register my autoloadable functions and completions (local)
local_functions="$XDG_DATA_HOME/zsh/functions"
if [ -d "${local_functions}" ]; then
  fpath=("${local_functions}" $fpath)
  for fxn in "${local_functions}"/*(N-.:t); do
    autoload -z "$fxn"
  done
fi

local_completions="$XDG_DATA_HOME/zsh/completions"
if [ -d "${local_completions}" ]; then
  fpath=("${local_completions}" $fpath)
  for comp_fxn in "${local_completions}"/*(N-.:t); do
    autoload -z "$comp_fxn"
    compdef "$comp_fxn" "${comp_fxn#_}"
  done
fi

typeset -gU fpath

# 7) Complete ~/.ssh/config hosts for ssh, scp, sftp and rsync
#
# Stock _ssh_hosts offers ~/.ssh/config hosts only when known_hosts and
# /etc/hosts have no match, so co2.local hid co2.43diamond. The hosts style
# replaces _hosts' list, so this one rebuilds it with the config hosts first.
_ari_ssh_completion_hosts() {
  setopt local_options extended_glob
  local -aU hosts
  local -a queue=(~/.ssh/config(N)) match mbegin mend
  local f key rest p

  while (( $#queue )); do
    f=$queue[1]; shift queue
    [[ -r $f ]] || continue
    while IFS=$'=\t ' read -r key rest; do
      case $key in
        ((#i)include)
          for p in ${(z)rest}; do
            p=${p/#\~/$HOME}
            [[ $p == /* ]] || p=$HOME/.ssh/$p
            queue+=( ${~p}(N) )
          done ;;
        ((#i)host)
          hosts+=( ${${(z)rest}:#*[*?!%]*} ) ;;
      esac
    done < $f
  done

  for f in /etc/ssh/ssh_known_hosts ~/.ssh/known_hosts; do
    [[ -r $f ]] || continue
    for p in ${(s:,:)${(j:,:)${${(f)"$(<$f)"}%%[ |#]*}}}; do
      [[ $p == (#b)\[(*)\]:<-> ]] && p=$match[1]
      # A .local or bare (tailnet) name is offered only when ~/.ssh/config names it.
      [[ $p == *.local || $p != *.* ]] && continue
      [[ -z $p || $p == *[*?]* || $p == <->.<->.<->.<-> || $p == [0-9a-f:]## ]] && continue
      hosts+=( $p )
    done
  done

  [[ -r /etc/hosts ]] && hosts+=( ${=${${${(f)"$(</etc/hosts)"}%%\#*}##[[:blank:]]#[^[:blank:]]##}} )
  reply=( $hosts )
}
zstyle -e ':completion:*:(ssh|scp|sftp|rsync):*' hosts '_ari_ssh_completion_hosts'
# In the config's order, not the alphabet's.
zstyle ':completion:*:(ssh|scp|sftp|rsync):*:hosts' sort false

# Configure tab completions
setopt MENU_COMPLETE   # Immediately insert first match, TAB cycles
setopt AUTO_MENU        # Show menu on second TAB
unsetopt BEEP           # No bell

# Load menu selection module (creates menuselect keymap)
zmodload zsh/complist

# Cancel
bindkey -M menuselect '^E' send-break  # Cancel (like Vim)
bindkey -M menuselect '^[' send-break  # ESC also cancels
