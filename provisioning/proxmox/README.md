## Proxmox Host provisioning

Setup: F2/DEL
Boot menu: F11

1. [Install Debian on encrypted ZFS](https://openzfs.github.io/openzfs-docs/Getting%20Started/Debian/Debian%20Trixie%20Root%20on%20ZFS.html)

    a. Use LUKS - ZFS native encryption causes issues in proxmox

    b. ZFS pools: mirror

    c. After first reboot:

        sudo apt install openssh-server git zsh curl wget htop tree rsync \
            prometheus-node-exporter \
            nfs-kernel-server \
            nut usbutils

2. [Install Proxmox on Debian](https://pve.proxmox.com/wiki/Install_Proxmox_VE_on_Debian_13_Trixie)

3. [oh-my-zsh](https://ohmyz.sh/#install)

4. [nut](https://wiki.debian.org/nut): `upsd` listens on the LAN, the VM's `nut_exporter` reads from it.

5. Share `tank` over NFS with the LAN (mounted at `/mnt/tank`). The export is a ZFS property, so `/etc/exports` stays empty:

        sudo zfs set sharenfs="rw=@192.168.1.0/24,no_subtree_check,async" tank

6. [Monitoring exporters](monitoring)

7. [Debian VM](../debian-vm)
