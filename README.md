# MigraTux

MigraTux migrates the Windows PCs of small Swiss businesses (KMU) to Linux, with as little manual work as possible. A technician runs it from one server in the office network. It is a prototype for the GBS St.Gallen project "Die Höhle der Löwen".

**Status: working prototype, tested only in a VMware lab with one Windows 10 VM.** The server, the network boot, the unattended install and the Windows inventory have passed their tests. On 29.11.2026 a full migration of the Windows VM was run from the server, from `collect` through the disk image, the Linux install and first boot to the rollback. The second run is proven by the server log and a video: network boot to Linux login in about 15 minutes, 8 apps installed, 86 of 86 files checked, Windows back in under 4 minutes. It also showed that the server needs enough free disk space for the disk images: nothing checks it yet. **Not tested yet:** Windows 11, real (non-VM) PCs, many files or a full server disk during the backup, and a rollback after a broken install. An install without internet does not work yet (M4). Details: [test results](docs/testing/results/README.md), [progress in plain language](docs/progress.md).

## How it works

1. **Collect**: a PowerShell script reads what is on the Windows PC (apps, user folders, printers, network drives, hardware) into a CSV.
2. **Back up**: the user data and the CSV go to a file share on the MigraTux server and are checked file by file.
3. **Install over PXE**: the PC boots from the network. It first sends an image of its whole disk to the server, then Ubuntu 24.04 installs itself without input.
4. **Reconfigure on first boot**: before the login screen, Linux reads the CSV, installs the Linux alternatives for the Windows apps, creates the users and restores their files.
5. **Rollback**: if something goes wrong, the disk image brings Windows back.

The same as commands:

```
Windows PC:   Enable-Ssh.ps1 (once, as administrator) -> the server can reach the PC over SSH
Server:       ./migratux scan                      -> find the PC in the network
              ./migratux collect <USER>@<PC-IP>    -> inventory CSV + files on the server, verified
              ./migratux start <PC-NAME>           -> job for the next network boot
PC:           boot from the network (PXE)          -> disk image to the server, Ubuntu installs,
                                                      first boot installs apps and restores files
Server:       ./migratux status                    -> follow every step
If it fails:  ./migratux rollback <PC-NAME>, boot from the network -> Windows is back
```

`<PC-NAME>` is the Windows computer name. A PC installs only when the server has a job for it. Without a job, a PC that boots from the network just starts from its own disk.

## Folders

| Folder | What | Runs on |
|---|---|---|
| `collect/` | Windows inventory and backup scripts, SSH setup for `migratux collect` (PowerShell) | Windows PC |
| `server/` | Docker Compose: Samba share, PXE (dnsmasq proxy-DHCP + TFTP), NFS, HTTP; the `migratux` command | MigraTux server |
| `install/` | Ubuntu 24.04 autoinstall files, disk image and rollback, first-boot hook | PC during install |
| `reconfigure/` | Post-install: apps, users, data, report, info screen | Linux PC after install |
| `mapping/` | `apps.csv` (Windows app → Linux alternative) and `map-apps.sh` | Linux PC after install |
| `lib/` | Shell functions shared by server and client scripts | server and Linux PC |
| `docs/` | Lab setup, data formats, test guides and results | – |
| `tests/` | Automatic tests (Pester, bats) and fixtures | dev machine |

## Requirements

**Network**
- A **DHCP server** in the network of the PCs (the router, or VMware NAT in the lab). MigraTux does not hand out IP addresses itself; it only adds the network-boot information.
- The server and the PCs in the same network (same subnet, no router in between).

**Server**
- Linux with Docker and Docker Compose, a user in the `docker` group (no root needed).
- A fixed IP address and internet.
- Disk space for the Ubuntu ISO (about 8 GB), the user data and one disk image per PC.

**PCs (clients)**
- **UEFI only.** Legacy BIOS does not work: the network boot stops with "Operating System not found".
- Windows 10. Windows 11 is not tested yet.
- At least 25 GB disk. RAM: 4 GB tested (slower than 8 GB); the server warns below 3 GB.
- Internet during the install: the desktop packages come from the Ubuntu mirrors.
- For `migratux collect`: the Windows OpenSSH server, switched on once per PC with `collect/Enable-Ssh.ps1` (as administrator, see [lab-setup.md](docs/lab-setup.md), part 3), and a Windows user with a password.

**Security:** this is a lab prototype. There is no TLS, and passwords are served over plain HTTP. Do not use it in a production network.

## Install (server)

```bash
cd server
cp .env.example .env      # set SERVER_IP and PXE_INTERFACE (ip -4 -br addr), and the passwords
./setup.sh                # builds images, downloads the Ubuntu ISO and unpacks it, renders the config
docker compose up -d
./migratux status
```

Run `./setup.sh` again after every `git pull` or change of `.env`. Details: [server/README.md](server/README.md). For a VMware test lab with three VMs: [docs/lab-setup.md](docs/lab-setup.md).

## Usage

All commands on the server run in `server/`. `HOST` is the Windows computer name of the PC; `collect` prints it at the end.

### 1. On the Windows PC: switch on SSH (once per PC)

Open **Windows PowerShell as administrator** and run this one line. It installs and starts the Windows OpenSSH server and opens port 22 in the firewall:

```powershell
iex (curl.exe -sL https://raw.githubusercontent.com/Arkaizn/MigraTux/main/collect/Enable-Ssh.ps1 | Out-String)
```

The Windows user needs a password; SSH does not log in without one. The same by hand: [lab-setup.md](docs/lab-setup.md), part 3.

### 2. On the server: find the PC

```bash
./migratux scan                      # devices in the network of SERVER_IP: IP, MAC, Windows or not, SSH yes/no
./migratux scan 192.168.80.0/24      # or another network
```

The PC is ready when its line says `Windows` and SSH `ja`.

### 3. On the server: inventory and backup

```bash
./migratux collect <USER>@<PC-IP>    # asks for the Windows password of USER
./migratux status                    # the PC is listed with "Backup: ja"
```

`collect` runs the inventory and the backup on the Windows PC over SSH. The PC needs no copy of the repo. The files and the inventory CSV land in the share on the server, in a folder with the name of the PC.

### 4. On the server: start the migration

Pick one:

```bash
./migratux start HOST                # save a disk image for the rollback, then install Linux.
                                     # An image that already exists is kept
./migratux start HOST --new-image    # the same, but replace an existing disk image
./migratux start HOST --no-image     # install without a disk image: faster, but NO rollback
```

`start` only writes a job for the next network boot; nothing happens to the PC yet. It refuses when the backup is not finished or the disk is smaller than 25 GB (`--force` ignores both).

### 5. On the PC: boot from the network

Restart the PC and choose network boot (PXE) in its boot menu. The entry `MigraTux: migrate HOST (startet automatisch)` starts by itself after 5 seconds. The PC then saves the disk image, installs Ubuntu, restarts, installs the replacement apps and restores the files. No input is needed.

Follow it on the server:

```bash
./migratux status HOST               # last step of the PC
```

When the PC is done, it removes its job itself. On the new Linux PC, the report is in `MigraTux-Bericht.txt` on each user's Desktop. Printers, network drives and app settings must still be set up by hand.

**The boot menu shows only "Von der Festplatte starten"?** Then the server has no job for the MAC address the PC boots with. This happens when the firmware uses another MAC than Windows, e.g. a laptop with a USB Ethernet adapter ([#1](https://github.com/Arkaizn/MigraTux/issues/1)). Find the MAC in the boot log and tell the server that it is this PC:

```bash
docker compose logs pxe | grep 'hosts/'    # "grub/hosts/<MAC>.cfg not found" shows the MAC that asked
./migratux assign HOST <MAC>
./migratux start HOST                      # again, so the job is written for this MAC
```

### 6. If something went wrong: rollback

```bash
./migratux rollback HOST             # checks the disk image, then writes a job
```

Boot the PC from the network again. It writes the disk image back and Windows starts as before. This needs a disk image, so it does not work after `start --no-image`.

### Without SSH

Steps 1 to 3 can also be done by hand on the Windows PC, with a copy of the repo:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\collect\Get-Inventory.ps1 -OutDir C:\migratux\out
.\collect\Backup-ToServer.ps1 -InventoryPath C:\migratux\out\inventory-$env:COMPUTERNAME.csv `
    -Destination \\<SERVER_IP>\migratux -User migratux -Password <SMB_PASSWORD from server/.env>
```

Then continue with step 4.

### All commands

```
./migratux scan [NETWORK]                devices in the client network, which are Windows
./migratux collect USER@WINDOWS-IP       inventory + backup on a Windows PC, started from here (SSH)
./migratux status [HOST]                 clients, backup, disk image, PXE job, last step
./migratux start HOST [--no-image|--new-image] [--force]
                                         next network boot: disk image, then install Linux
./migratux start MAC                     install only, for a PC without inventory (test VMs)
./migratux rollback HOST [--no-verify]   next network boot: write the disk image back (Windows)
./migratux stop HOST|MAC                 remove the PXE job
./migratux assign HOST MAC               treat MAC as HOST, instead of the MACs of its inventory
./migratux unassign HOST                 back to the MACs of the inventory
```

A PC installs **only** when it has a job. Without a job, a PC that boots from the network just starts from its disk.

Logs on the server: `server/data/log/migratux.log` and `docker compose logs`.

## Documentation

- Architecture: **TODO** (no architecture document in `docs/` yet).
- Data formats shared between the steps: [inventory CSV](docs/contracts/inventory-csv.md), [server layout](docs/contracts/server-layout.md).
- Parts: [server](server/README.md), [collect](collect/README.md), [install](install/README.md), [reconfigure](reconfigure/README.md), [mapping](mapping/README.md).
- Test lab: [docs/lab-setup.md](docs/lab-setup.md).
- Testing: [docs/testing/README.md](docs/testing/README.md) (automatic tests, order of the manual VM tests, one guide per milestone M0–M7).
- Test results: [docs/testing/results/](docs/testing/results/README.md). Overview with findings and planned fixes: [docs/testing/test-report.md](docs/testing/test-report.md).
- Progress in plain language: [docs/progress.md](docs/progress.md).

## For the inventory script author

Match [docs/contracts/inventory-csv.md](docs/contracts/inventory-csv.md). In short: 8 columns `Hostname,Category,Name,Version,Publisher,Path,SizeMB,Extra`, comma, UTF-8 with BOM, `Export-Csv -NoTypeInformation -Encoding UTF8`. Check your output with `collect\Test-InventoryCsv.ps1 -Path <file>`.

## License

GPLv3, see [LICENSE](LICENSE).
