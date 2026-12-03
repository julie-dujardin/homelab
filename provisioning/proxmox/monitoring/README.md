# Proxmox Monitoring

Prometheus exporters on the Proxmox host, scraped by the VM's monitoring stack (`compose/monitoring`).

## Exporters

| Exporter | Port | Source |
|---|---|---|
| node_exporter | 9100 | `prometheus-node-exporter` package |
| smartctl_exporter | 9633 | https://github.com/prometheus-community/smartctl_exporter/releases |
| zfs_exporter | 9134 | https://github.com/pdf/zfs_exporter/releases |

The NUT exporter runs in the VM's monitoring stack and reads `upsd` over the network.

## Installation

node_exporter: set its flags in `/etc/default/prometheus-node-exporter`:

    ARGS="--collector.cpu.info"

The others run as a shared system user, binary in `/usr/local/bin/`:

```bash
useradd --system --no-create-home --shell /usr/sbin/nologin node_exporter
cp <exporter>.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable --now <exporter>
```
