# CodeArtifact credentials, kept fresh by ensure-codeartifact.sh (also a LaunchAgent): uv reads them from ~/.netrc,
# npm from ~/.npmrc. The precmd hook reloads AWS_CODEARTIFACT_TOKEN whenever another process refreshed it.
zmodload -F zsh/stat b:zstat
_codeartifact_env_file=$HOME/.cache/codeartifact/env.sh
_codeartifact_env_mtime=
_codeartifact_load_env() {
  local mtime
  zstat -A mtime +mtime $_codeartifact_env_file 2>/dev/null || return 0
  [[ $mtime == $_codeartifact_env_mtime ]] && return 0
  source $_codeartifact_env_file && _codeartifact_env_mtime=$mtime
}
autoload -Uz add-zsh-hook && add-zsh-hook precmd _codeartifact_load_env
# Adds --clear: hides the CodeArtifact credentials from uv in this shell until its next run without --clear.
ensure-codeartifact.sh() {
  if [[ $1 == --clear ]]; then
    export NETRC=/dev/null
    unset -m 'UV_INDEX_*_(USERNAME|PASSWORD)'
    return
  fi
  unset NETRC
  command ensure-codeartifact.sh "$@"
}
# Terminals only: IDE/agent env probes have nobody to approve an SSO login.
[[ -t 2 ]] && $HOME/.local/bin/ensure-codeartifact.sh --auto
_codeartifact_load_env
