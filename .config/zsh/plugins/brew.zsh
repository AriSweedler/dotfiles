# Homebrew is a Mac's: a Linux machine (a NixOS server) has none and needs no warning.
[[ "${OSTYPE}" == darwin* ]] || return 0

# Check if we have 'brew' installed. Log a warning if not
#
# Can't use 'brew --prefix' lol
function brew_prefix() {
  for path in "/opt/homebrew" "/usr/local"; do
    [ -x "${path}/bin/brew" ] || continue
    echo "${path}"
    return
  done

  log::warn "You do not have 'brew' installed"
  return 1
}

if prefix="$(brew_prefix)"; then
  # brew shellenv takes ~27ms; cache it until brew itself changes.
  zmodload -F zsh/stat b:zstat
  zstat -A brew_stat +mtime "${prefix}/bin/brew"
  brew_mtime="${brew_stat[1]}"
  brew_cache="${XDG_CACHE_HOME:-$HOME/.cache}/zsh/brew-shellenv.zsh"
  brew_cached=""
  [[ -r "${brew_cache}" ]] && read -r brew_cached < "${brew_cache}"
  if [[ "${brew_cached}" != "# brew=${prefix}/bin/brew:${brew_mtime}" ]]; then
    mkdir -p "${brew_cache:h}"
    brew_tmp="${brew_cache}.tmp.$$"
    { print -r -- "# brew=${prefix}/bin/brew:${brew_mtime}"; "${prefix}/bin/brew" shellenv } > "${brew_tmp}" || { rm -f "${brew_tmp}"; return 1; }
    mv -f "${brew_tmp}" "${brew_cache}"
  fi
  source "${brew_cache}"
  unset brew_stat brew_mtime brew_cache brew_cached brew_tmp
  # brew shellenv exports FPATH; keep the fpath this shell's own.
  typeset -g +x FPATH

  # Move the fpath prepending that 'brew shellenv' did - move it to the end
  local my_path="${prefix}/share/zsh/site-functions"
  fpath=(${fpath:#$my_path} ${my_path})
fi

unset prefix
unset brew_prefix

# Keep interactive brew commands fast: no self-update, no upgrading the dependents of whatever
# an install touches, no cleanup pass. Exported, or brew never sees them. Nothing refreshes
# Homebrew in the background (the Nix flakes declare what it holds): `brew update` by hand
# before declaring a formula that needs a newer index.
export HOMEBREW_NO_AUTO_UPDATE=1
export HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1
export HOMEBREW_NO_INSTALL_CLEANUP=1
