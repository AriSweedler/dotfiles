# Read by every zsh that starts with ZDOTDIR already exported (children of a configured
# shell, `zsh -c`, scripts, the shells Claude spawns); ~/.zshenv sources it too, so the
# root login shell gets the same lines. Keep it to what every shell needs before .zshrc.

# macOS /etc/zshrc disables zsh's `log` builtin, but only for interactive shells. Without
# this, `log show` in a script or a `zsh -c` hits the builtin and dies with
# "too many arguments" instead of reaching /usr/bin/log.
disable log

# /etc/zshenv prepends the Nix profiles' fpath on every interactive shell, and brew shellenv
# exports FPATH, so without this each child shell inherits the previous copy and adds another.
typeset -gU fpath
typeset -g +x FPATH
