## Git

    ssh-keygen -t ed25519
    git config --global user.name "Your Name"
    git config --global user.email you@example.com
    git config --global gpg.format ssh
    git config --global user.signingkey ~/.ssh/id_ed25519.pub
    git config --global commit.gpgsign true
    git config --global tag.gpgsign true
    git config --global init.defaultBranch main
    git config --global pull.rebase true
    git config --global rerere.enabled true
    git config --global advice.addEmptyPathspec false

Add the key on GitHub as both authentication and signing key; authorize it for SSO orgs.
