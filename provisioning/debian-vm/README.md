## Debian VM provisioning

Runs every Docker stack in [`compose/`](../../compose), managed by Portainer.

1. On the Proxmox host, as root: [`debian-vm-cloud-init.sh`](../proxmox/debian-vm-cloud-init.sh), after editing its settings.

2. Packages:

        sudo apt install git htop zsh tree qemu-guest-agent nfs-common rsync \
            jq iotop screen socat lsof tcpdump traceroute vim

3. [oh-my-zsh](https://ohmyz.sh/#install)

4. Mount the host's `tank` share:

        sudo mkdir -p /mnt/storage
        echo '192.168.1.174:/mnt/tank /mnt/storage nfs auto,nofail,nolock,nfsvers=4 0 0' | sudo tee -a /etc/fstab
        sudo mount /mnt/storage

5. [Docker](https://docs.docker.com/engine/install/debian/), then:

        sudo cp docker/daemon.json /etc/docker/   # log rotation, address pools
        sudo systemctl edit docker                # [Unit] RequiresMountsFor=/mnt/storage

    Without the mount dependency, containers can start before the share is mounted and write to the empty local `/mnt/storage`. `daemon.json` log limits only apply to containers created after it.

6. [Tailscale](https://tailscale.com/download/linux): `curl -fsSL https://tailscale.com/install.sh | sh && sudo tailscale up`. Prometheus reaches eu-1 over it.

7. Portainer, with all container data under `/var/lib/ilus`:

        sudo mkdir -p /var/lib/ilus && sudo chown "$USER": /var/lib/ilus
        mkdir /var/lib/ilus/docker-compose && cp portainer/docker-compose.yml /var/lib/ilus/docker-compose/
        docker compose -f /var/lib/ilus/docker-compose/docker-compose.yml up -d

8. Add each [`compose/`](../../compose) stack in Portainer (port 9000), with its variables as the stack's environment. The monitoring stack also needs its configs:

        mkdir -p /var/lib/ilus/monitoring/{prometheus,loki,promtail}
        cp ../../compose/monitoring/prometheus.yml /var/lib/ilus/monitoring/prometheus/   # fill in <tailnet>
        cp monitoring/loki-config.yaml /var/lib/ilus/monitoring/loki/local-config.yaml
        cp monitoring/promtail-config.yaml /var/lib/ilus/monitoring/promtail/config.yaml

[`monitoring/`](monitoring)'s compose file and `setup.sh` are for a remote Debian VM (eu-1) scraped over Tailscale.
