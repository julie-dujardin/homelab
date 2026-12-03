#!/bin/bash
# Creates the Debian VM from the genericcloud image. Run as root on the Proxmox host; edit the settings first.
set -euo pipefail

VMID=200
NAME=debian13
MEMORY=2048
CORES=2
DISK_GROW=+30G
STORAGE=local
CIUSER=${SUDO_USER:-$USER}
# true: turn it into a template and boot a full clone with id CLONE_VMID instead.
TEMPLATE=true
CLONE_VMID=100

IMAGE=debian-13-genericcloud-amd64.qcow2
wget -N "https://cloud.debian.org/images/cloud/trixie/latest/$IMAGE"

qm create "$VMID" --name "$NAME" --memory "$MEMORY" --cores "$CORES" --cpu host --net0 virtio,bridge=vmbr0
qm importdisk "$VMID" "$IMAGE" "$STORAGE"
qm set "$VMID" --scsihw virtio-scsi-pci --scsi0 "$STORAGE:$VMID/vm-$VMID-disk-0.raw,discard=on,ssd=1"
qm set "$VMID" --boot order=scsi0 --ide2 "$STORAGE:cloudinit"
qm set "$VMID" --serial0 socket --vga serial0 --agent enabled=1

qm set "$VMID" --ciuser "$CIUSER" --ipconfig0 ip=dhcp \
    --sshkeys "$(getent passwd "$CIUSER" | cut -d: -f6)/.ssh/authorized_keys"

# The cloud image ships with ~3GB.
qm resize "$VMID" scsi0 "$DISK_GROW"

if $TEMPLATE; then
    qm template "$VMID"
    qm clone "$VMID" "$CLONE_VMID" --name "$NAME" --full
    qm start "$CLONE_VMID"
else
    qm start "$VMID"
fi
