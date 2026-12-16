# kubectl is a machine's own package (the local flake); without it there is nothing to set up.
command -v kubectl >/dev/null || return 0

kubectl_bin="${$(whence -p kubectl):A}"
kubectl_completion="${XDG_CACHE_HOME:-$HOME/.cache}/zsh/kubectl-completion.zsh"
kubectl_cached=""
[[ -r "${kubectl_completion}" ]] && read -r kubectl_cached < "${kubectl_completion}"
if [[ "${kubectl_cached}" != "# kubectl=${kubectl_bin}" ]]; then
  mkdir -p "${kubectl_completion:h}"
  { print -r -- "# kubectl=${kubectl_bin}"; kubectl completion zsh } > "${kubectl_completion}" || return 0
fi
source "${kubectl_completion}"
unset kubectl_bin kubectl_completion kubectl_cached

# brew install kubectx
alias kns="kubens"
alias kctx="kubectx"
alias k="kubectl"

function kwhoami() {
  local context
  context=$(kubectl config view --minify --output 'jsonpath={.current-context}')

  local namespace
  namespace=$(kubectl config view --minify --output 'jsonpath={.contexts[0].context.namespace}')
  : "${namespace:=default}"

  log::info "Inspected active context | context='${c_cyan}${context}${c_rst}' namespace='${c_cyan}${namespace}${c_rst}'"
  echo -n "kubectl --context '${context}' --namespace '${namespace}'" | pbcopy
  pbpaste
}
