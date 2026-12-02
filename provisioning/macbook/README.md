## MacBook provisioning

1. [Homebrew](https://brew.sh), then `brew bundle --file=../workstation/Brewfile && brew bundle`
2. [git](../workstation/git)
3. [zsh](../workstation/zsh), plus these plugins:

       perl -pi -e 's/^plugins=\((.*)\)$/plugins=($1 aws kubectl)/' ~/.zshrc

4. [iTerm2](iterm2), plus iTerm2 > Install Shell Integration
5. [VS Code](../workstation/vscode)
6. [LinearMouse](linearmouse)
7. [Claude Code](../workstation/claude), as a work machine. Hooks come from iTerm2's Claude Code integration.
8. [CodeArtifact](../workstation/codeartifact)
9. Logins: `aws sso login`, `gh auth login`, `gt auth`, Docker Desktop, `claude`, `codex`
10. [Migrate repos from the old laptop](../workstation/migration)
