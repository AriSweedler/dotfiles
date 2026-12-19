# step tunnel — the tunnel dev repo checkout (dotfiles_repo clones it): hooks and the
# personal identity are plain local config a fresh checkout lacks. The binary on PATH is Nix's
# (pkgs/tunnel, built by `dotfiles switch`); bin/tunnel-dev keeps the edit-and-run loop.
step::declare tunnel --group tools --needs dotfiles_repo \
  --desc "the tunnel checkout has its hooks wired (core.hooksPath=.githooks), and Nix's tunnel is on PATH" \
  --apply "sets the checkout's commit identity and core.hooksPath=.githooks"
step::watches tunnel --none "reads the checkout's git config and the tunnel on PATH; the lock that moves its input is dotfiles switch's, which pull names"

step::tunnel::dir() {
  print -r -- "${HOME}/.config/tunnel"
}

# Where home-manager installs the tunnel that pkgs/tunnel builds.
step::tunnel::binary() {
  print -r -- "/etc/profiles/per-user/${USER}/bin/tunnel"
}

check::tunnel() {
  local dir
  dir="$(step::tunnel::dir)"
  if [[ ! -x "${dir}/bin/tunnel" ]]; then
    verdict skip no_submodule -d "tunnel not checked out | path='${dir}'" -f "${CLI_NAME} apply dotfiles_repo"
    return 0
  fi
  if ! tier::is_submodule_identity_ok "${dir}"; then
    verdict fail identity_drift -d "local user.name/user.email are not the personal identity" -f "${CLI_NAME} apply tunnel"
    return 0
  fi
  local hooks
  hooks="$(git -C "${dir}" config core.hooksPath 2>/dev/null || true)"
  if [[ "${hooks}" != ".githooks" ]]; then
    verdict fail hooks_unwired -d "hooksPath='${hooks:-unset}'" -f "${CLI_NAME} apply tunnel"
    return 0
  fi
  local binary
  binary="$(step::tunnel::binary)"
  if [[ ! -x "${binary}" ]]; then
    verdict fail not_built -d "Nix's tunnel is not installed | path='${binary}'" -f "${CLI_NAME} switch"
    return 0
  fi
  verdict ok built -d "hooks='${hooks}' binary='${binary}'"
}

apply::tunnel() {
  local dir
  dir="$(step::tunnel::dir)"
  if [[ ! -x "${dir}/bin/tunnel" ]]; then
    log::err "tunnel not checked out | path='${dir}' fix='${CLI_NAME} apply dotfiles_repo'"
    return 1
  fi
  tier::submodule_identity_apply "${dir}" || return 1
  if [[ "$(git -C "${dir}" config core.hooksPath 2>/dev/null)" != ".githooks" ]]; then
    run_mut git -C "${dir}" config core.hooksPath .githooks || return 1
  fi
}
