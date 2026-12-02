## CodeArtifact

Keeps CodeArtifact tokens fresh for uv, npm and docker builds. Needs an AWS CLI SSO profile.

    mkdir -p ~/.local/bin ~/.cache/codeartifact ~/.config/codeartifact
    cp ensure-codeartifact.sh ~/.local/bin/
    cp config.example ~/.config/codeartifact/config && chmod 600 ~/.config/codeartifact/config   # fill in
    cat zshrc-snippet.zsh >> ~/.zshrc                   # after the zsh step
    cat CLAUDE.md >> ~/.claude/CLAUDE.md                # after the Claude Code step

The periodic refresh is a macOS LaunchAgent:

    sed "s#__HOME__#$HOME#g" local.ensure-codeartifact.plist > ~/Library/LaunchAgents/local.ensure-codeartifact.plist
    launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/local.ensure-codeartifact.plist

The script also calls macOS's `open` and `osascript` and puts `/opt/homebrew/bin` on its PATH: on Linux it needs `xdg-open`, `notify-send`, the Linuxbrew path and a systemd user timer instead.
