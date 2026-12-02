## zsh

[Oh My Zsh](https://ohmyzsh.sh), then set the shared plugins and append this and the machine's own snippet:

    perl -pi -e 's/^plugins=\(git\)$/plugins=(git docker docker-compose python brew)/' ~/.zshrc
    cat zshrc.zsh ../../<machine>/zsh/zshrc.zsh >> ~/.zshrc

The machine's README lists any extra plugins.
