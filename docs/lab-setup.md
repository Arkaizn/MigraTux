# MigraTux test lab setup

You have three zip files. Each one is a VM for VMware Workstation.

| VM | What it is | RAM |
|---|---|---|
| `mtx-server` | the MigraTux server (Ubuntu Server with Docker) | 4 GB |
| Windows Client | the Windows 10 PC that gets migrated | 4 GB |
| `mtx-client-pxe` | an empty PC; Linux gets installed on it | **8 GB** (4 GB also works, tested in M4 on 2026-11-17, but slower) |

The test guides call the Windows Client `mtx-win` and the empty PC `mtx-pxe`.

Your computer needs 16 GB RAM, 150 GB free disk space and internet.

## 1. Open the VMs

1. Unpack each zip into its own folder.
2. In VMware: **File → Open** and choose the `.vmx` file. Do this for all three.
3. If VMware asks "moved or copied?", choose **I Copied It**.
4. Open the settings of each VM and check:
   - Network Adapter is **NAT** (all three). NAT also gives the VMs their IP addresses (DHCP); MigraTux needs that and does not hand out addresses itself. Do not switch off the DHCP of the NAT network in the Virtual Network Editor.
   - `mtx-client-pxe` has **8 GB** memory
   - `mtx-client-pxe` has firmware type **UEFI** (**VM → Settings → Options → Advanced → Firmware type**). With BIOS the network boot ends with "Operating System not found". If you see that message, check this setting first.
5. Take a snapshot of `mtx-client-pxe` (**VM → Snapshot → Take Snapshot**) and name it `pxe-empty`.

## 2. Set up the server

Start `mtx-server`, log in and type these commands.
> Tip: copy and paste does not work in the VMware console of Ubuntu Server. Log in over SSH from your own PC instead (`ssh <user>@<SERVER_IP>`), there you can paste the commands (Ctrl+Shift+V or right click).

1. Get the code into `~/MigraTux` (`git pull` if the repo is already there, otherwise clone it into the empty folder; the `.` at the end avoids a nested `MigraTux/MigraTux`):
   ```bash
   mkdir -p ~/MigraTux && cd ~/MigraTux
   if [ -d .git ]; then git pull; else git clone https://github.com/Arkaizn/MigraTux.git .; fi
   ```
   If `git clone` says "already exists and is not an empty directory", `~/MigraTux` holds something that is not the repo. Move it away, run the block again, then take your settings and the downloaded files over:
   ```bash
   cd ~ && (cd MigraTux/server 2>/dev/null && docker compose down); mv ~/MigraTux ~/MigraTux-old
   # run the block above again, then:
   mv ~/MigraTux-old/server/.env ~/MigraTux-old/server/data ~/MigraTux/server/ 2>/dev/null
   ```
2. Look up the server's network name and IP address:
   ```bash
   ip -4 -br addr
   ```
   Example output: `ens33  UP  192.168.80.130/24`. Here the name is `ens33` and the IP is `192.168.80.130`. Write yours down.
> 	Tip: If the server has more than one network card, take the one in the **same network as the Windows Client and `mtx-client-pxe`**: the first three numbers of the IP must be the same as in `ipconfig` on Windows (e.g. `192.168.80.x`). If none fits, put the VMs on the same network in VMware first.
3. Create the settings file:
   ```bash
   cd server
   cp .env.example .env
   nano .env
   ```
   Skip the `cp` line if you took `.env` over in step 1. Change `SERVER_IP=` and `PXE_INTERFACE=` to your two values. Save with Ctrl+O, Enter. Close with Ctrl+X.
>     Tip: Whenever you change `.env` later, run `./setup.sh` and `docker compose up -d` again, otherwise the server keeps the old values.
4. Run the setup (downloads 3.9 GB and unpacks it, takes a while). It needs 8 GB free disk space, plus room for the backups and one compressed disk image per client; check with `df -h .`:
   ```bash
   ./setup.sh
   ```
   The last line must say `setup: done`.
5. Start the server:
   ```bash
   docker compose up -d
   docker compose ps
   ```
   `samba`, `pxe`, `nfs` and `http` must all say "running".
6. Shut the VM down (`sudo poweroff`), take a snapshot and name it `server-clean`.

## 3. Set up Windows

Start the Windows Client, log in and open **Windows PowerShell**.

1. Check that Git is installed: `git --version`. If PowerShell says `git` is not recognized, install Git for Windows from https://git-scm.com/download/win (default options), then open a new PowerShell.
2. Get the code into `C:\Migratux` (`git pull` if the repo is already there, otherwise clone it into the empty folder; the `.` at the end avoids a nested `Migratux\MigraTux`):
   ```powershell
   New-Item -ItemType Directory C:\Migratux -Force | Out-Null; cd C:\Migratux
   if (Test-Path .git) { git pull } else { git clone https://github.com/Arkaizn/MigraTux.git . }
   ```
   Run the same block again whenever you need the newest code.
   If `git clone` says "already exists and is not an empty directory", `C:\Migratux` holds something that is not the repo (for example the old copy from the zip download). Rename it and run the block again:
   ```powershell
   cd C:\; Rename-Item C:\Migratux Migratux-old
   ```
3. Switch on the OpenSSH server, so the MigraTux server can start the inventory and the backup on this PC (`./migratux collect`). Open **Windows PowerShell as administrator** (right click → Run as administrator) and run this one line (it loads the script from GitHub over HTTPS):
   ```powershell
   iex (curl.exe -sL https://raw.githubusercontent.com/Arkaizn/MigraTux/main/collect/Enable-Ssh.ps1 | Out-String)
   ```
   The last lines must be green `the SSH server is running` and the `./migratux collect …` command for the server. Needs internet and can take a few minutes. The same by hand, if GitHub is not reachable:
   ```powershell
   Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
   Set-Service sshd -StartupType Automatic; Start-Service sshd
   if (-not (Get-NetFirewallRule -Name mtx-sshd -ErrorAction SilentlyContinue)) {
       New-NetFirewallRule -Name mtx-sshd -DisplayName 'MigraTux SSH' -Direction Inbound -Protocol TCP -LocalPort 22 -Action Allow | Out-Null
   }
   Get-Service sshd; ipconfig | Select-String IPv4
   ```
   `sshd` must say `Running`. Write down the IPv4 address and the Windows user name (`whoami`, the part after `\`). The user needs a password: SSH does not log in without one.
4. Shut Windows down, take a snapshot and name it `win-clean`. If your `win-clean` still has the old zip copy, do this part once more and replace the snapshot.

## 4. Test

Yes, every guide must be tested. Do them in this order:

1. [M3: server and network boot](testing/M3-server-pxe.md)
2. [M4: Linux installs by itself](testing/M4-autoinstall.md)
3. [M1: Windows inventory](testing/M1-inventory.md)
4. [M0: scripts on Windows PowerShell 5.1](testing/M0-ps51-checker.md)
5. [M2: backup](testing/M2-backup.md)
6. [M5: full chain, apps and files arrive on Linux](testing/M5-reconfigure.md)
7. [M6: rollback to Windows](testing/M6-rollback.md)
8. [M7: control command and info screen](testing/M7-cli.md)

Instead of 6 and 7 one after the other: [full migration of the Windows PC and rollback, steered from the server](testing/M5-M6-from-server.md). It covers M5 on the real PC and the rollback of M6 (not the broken install of M6).

Every guide starts from the clean snapshots (`server-clean`, `win-clean`, `pxe-empty`) and tells you which VMs it needs.
At the end of each guide, fill in "What to send back" and send it with the log files.
