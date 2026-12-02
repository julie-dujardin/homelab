## CodeArtifact
- uv reads the CodeArtifact token from `~/.netrc` and npm from `~/.npmrc`; `~/.local/bin/ensure-codeartifact.sh` keeps both fresh, so nothing needs sourcing. On a 401 from the registry, run `ensure-codeartifact.sh` (executed, not sourced) and retry. Ask me to run it in my terminal only if it reports a failed AWS SSO login.
