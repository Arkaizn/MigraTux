# server/ (Docker Compose on the MigraTux server)

Milestones M3 (stack), M6 (disk images) and M7 (`migratux` command). Runs on `mtx-server` (Ubuntu Server 24.04 with Docker) or the server laptop. **Lab prototype: no TLS, passwords are served over plain HTTP.**

## Requirements

- **A DHCP server in the client network** (the router, or VMware NAT in the lab). MigraTux does not hand out IP addresses: the `pxe` service only adds the boot information to the answers of the existing DHCP server (proxy-DHCP). Without a DHCP server no PC gets an address and the network boot does not start.
- The server and the PCs are in the same network (same subnet, no router in between).
- The PCs boot in **UEFI** mode, not legacy BIOS.
- The server: Linux with Docker and Docker Compose, a fixed IP address (`SERVER_IP` in `.env`), internet, and disk space for the ISO (8 GB), the user data and one disk image per PC.

## Start

```bash
cd server
cp .env.example .env      # set SERVER_IP and PXE_INTERFACE (ip -4 -br addr)
./setup.sh                # builds images, downloads the Ubuntu ISO (3.9 GB) and unpacks it, renders the config
docker compose up -d
./migratux status
```

Run `./setup.sh` again after every `git pull` or change of `.env`: it keeps the downloads and rebuilds config and client scripts.

## Services

| Service | What | Network |
|---|---|---|
| `samba` | share `\\SERVER_IP\migratux`, one folder per client | port 445 |
| `pxe` | dnsmasq: proxy-DHCP (boot info only, the router keeps handing out IPs) + TFTP. UEFI clients only. | host network |
| `nfs` | NFS server: the unpacked Ubuntu ISO (`data/nfsroot`), read-only. The network installer mounts it, so the ISO is not loaded into the client's RAM. Runs privileged: the NFS server is part of the host kernel. | host network, ports 111, 2049, 20048 |
| `http` | nginx: autoinstall files, client scripts; receives status events and disk images | `HTTP_PORT` (8080) |

## The `migratux` command

```
./migratux status [HOST]                 clients, backup, disk image, PXE job, last step
./migratux start HOST [--no-image|--new-image] [--force]
./migratux start MAC                     install only, for a PC without inventory
./migratux rollback HOST [--no-verify]   write the disk image back (Windows)
./migratux stop HOST|MAC                 remove the PXE job
./migratux assign HOST MAC               treat MAC as HOST, instead of the MACs of its inventory
./migratux unassign HOST
./migratux collect USER@WINDOWS-IP       inventory + backup on a Windows PC, started from here (SSH)
./migratux scan [NETWORK]                which devices are in the client network, which are Windows
```

`scan` tries the ports 22, 445 and 3389 on every address of the network of `SERVER_IP` (or of `NETWORK`, e.g. `192.168.80.0/24`, at most /22) and reads the MAC addresses from the server's neighbour table. No extra package, no root. "Windows" = its SSH server says so; "Windows (vermutlich)" = file sharing or remote desktop is open; "unbekannt" = the device answers but all three ports are closed (router, printer, or a Windows PC behind its firewall). A PC that was switched off a moment ago can still be listed for a minute. The last column shows the MigraTux name if the MAC is in an inventory.

`collect` copies `collect/*.ps1` into the share (`_tools/`), logs in to the Windows PC over SSH (it asks for the Windows password) and runs them there. The Windows PC needs the OpenSSH server once ([lab-setup.md](../docs/lab-setup.md), part 3) but no copy of the repo.

A PC installs **only** when it has a job (`start`/`rollback`). Without a job, a PC that boots from the network just starts from its disk. `start HOST` refuses when the backup is not finished or the disk is too small. The client removes its job itself when it is done.

## Files

| File | What |
|---|---|
| `.env.example` | all settings; copy to `.env` (not in git) |
| `setup.sh` | one-time and repeatable setup |
| `migratux` | control command |
| `lib.sh` | shared shell functions |
| `docker-compose.yml`, `samba/`, `pxe/`, `nfs/`, `http/nginx.conf` | the stack |
| `setup/` | helper image: signed UEFI boot loader, ISO download, unpacking the ISO for NFS |
| `templates/` | config templates, `@KEY@` is replaced by the value from `.env` |
| `data/` | downloads, share, images, logs (not in git). Layout: [docs/contracts/server-layout.md](../docs/contracts/server-layout.md) |

Logs: `data/log/setup.log`, `data/log/migratux.log`, `docker compose logs`.

Tests: `tests/run.sh` (bats + a container check of the rendered config). Manual: [M3](../docs/testing/M3-server-pxe.md), [M6](../docs/testing/M6-rollback.md), [M7](../docs/testing/M7-cli.md).
