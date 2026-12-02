# M5 + M6: full migration of the Windows PC and rollback, steered from the server (manual VM test)

| | |
|---|---|
| Milestone | M5 and M6 on the same PC, plus `migratux collect` |
| Test doc version | 2026-11-25 |
| Time estimate | ~2.5 h, mostly waiting (backup 5, image 20–40, install 20, first boot 15–30, restore 20–40, checks 15) |
| Destructive? | **yes: wipes the disk of `mtx-win`**, installs Linux on it and writes Windows back. Take a snapshot first. |

## Goal
Everything is typed on `mtx-server`. The server starts inventory and backup on the Windows PC, the PC saves its disk and becomes that user's Linux PC, and one more command brings Windows back. On the PC itself you only choose the network boot.

Difference to the other guides: [M5](M5-reconfigure.md) installs on the spare VM `mtx-pxe`, [M6](M6-rollback.md) breaks the install on purpose. Here the install on `mtx-win` runs to the end and is rolled back afterwards.

## VMs needed

| VM | Needed | Snapshot to restore first | Notes |
|---|---|---|---|
| `mtx-server` | ☑ | `server-clean` | needs internet; free disk space: at least the **used** size of the Windows disk (`df -h ~/MigraTux/server/data`) |
| `mtx-win` | ☑ | `win-clean` **with the OpenSSH server** ([lab-setup.md](../lab-setup.md), part 3, step 3) | UEFI, 4 GB RAM is enough (8 GB is faster), needs internet |
| `mtx-pxe` | ☐ | – | |

## Before you start
- Lab set up as in [lab-setup.md](../lab-setup.md). Go back to the snapshots in the table above (**VM → Snapshot → Revert**).
- Start `mtx-server`, get the code into `~/MigraTux` and start the server (the ISO is not downloaded again):
  ```bash
  mkdir -p ~/MigraTux && cd ~/MigraTux
  if [ -d .git ]; then git pull; else git clone https://github.com/Arkaizn/MigraTux.git .; fi &&
  cd server && ./setup.sh && docker compose up -d
  docker compose ps          # samba, pxe, nfs, http: all "running"
  ```
- Start `mtx-win` and log in once. Put a file `ROLLBACK-TEST.txt` with today's date on the Desktop. Note the user name (`whoami`). Leave Windows running.
- Find the IP of `mtx-win` from the server: `cd ~/MigraTux/server && ./migratux scan`. It is the line with System `Windows` and SSH `ja`. (Or `ipconfig` on Windows.)
- Replace `<WIN_IP>` in the commands below with the `SERVER_IP` from `server/.env` (`ip -4 -br addr` on the server). The Windows scripts do not read `server/.env`; you must type the IP yourself.
- Safety net: you take the VMware snapshot `win-before-migration` in step 3, when Windows is shut down.

## Steps
1. On `mtx-server`: inventory + backup of the Windows PC. It asks once whether to trust the PC (`yes`) and for the Windows password.
   ```bash
   cd ~/MigraTux/server
   ./migratux collect vmadmin@<WIN_IP>
   ./migratux status                                  # <HOST>: Backup ja (N Dateien)
   wc -l data/share/<HOST>/manifest.sha256            # N, needed for the check later
   ```
   The last lines must be `collect: <HOST> is ready` and `Weiter mit: …`.
2. Set the job and shut Windows down completely, both from the server:
   ```bash
   ./migratux start <HOST>                            # disk image + install
   ssh vmadmin@<WIN_IP> shutdown /s /t 0
   ```
3. When the VM is off: take the VMware snapshot `win-before-migration`. Then start it **from the network**: VM > Power > Power On to Firmware > "EFI Network". Start a stopwatch. Do not touch the VM again.
4. Watch on the server:
   ```bash
   watch -n 10 ./migratux status <HOST>
   ```
   Order: `image` (disk is saved, note the minutes) → `image-done` → `install` → `installed` → `firstboot` → `connect` → `apps` → `data` → `verify` → `report` → `finished`. The VM shows the info screen "MigraTux - dieser PC wird auf Linux umgestellt" during the first boot.
5. At the login screen: log in with the **Windows user name in lower case** and `USER_PASSWORD` from `server/.env` (default `Willkommen1`); Ubuntu asks for a new password. Check the Desktop (`MigraTux-Bericht.txt`, `ROLLBACK-TEST.txt`), Documents and the app menu as in [M5](M5-reconfigure.md), steps 6 and 7.
6. On `mtx-server`: keep the results of the migration, then order the rollback and restart the PC. `<LINUX-IP>` is the IP of the PC now (`ip -4 -br addr` on it; usually the same as before).
   ```bash
   ./migratux status <HOST> > ~/m56-status-linux.txt; cp data/share/<HOST>/report.txt data/share/<HOST>/reconfigure.log ~/
   ./migratux rollback <HOST>                         # checks the image, then: PXE-Job restore
   ssh -t mtxadmin@<LINUX-IP> sudo poweroff           # password: ADMIN_PASSWORD from server/.env
   ```
7. Start `mtx-win` from the network again (as in step 3). Do not touch it. The status shows `restore`, later `restored`. The VM reboots by itself.
8. Windows starts. Log in. Check that `ROLLBACK-TEST.txt` is on the Desktop, open a few documents, start one app.
9. On `mtx-server`: `./migratux status <HOST> > ~/m56-status.txt; docker compose logs http > ~/m56-http.log; cp data/log/migratux.log ~/m56-migratux.log`

## Expected result
- [ ] Before step 1: `migratux scan` lists `mtx-win` with its MAC, System `Windows`, SSH `ja`; after step 1 the last column shows `<HOST> (Backup ja)`.
- [ ] Step 1: no typing on Windows; `collect` ends with `<HOST> is ready`; `migratux status` shows `Backup: ja (N Dateien)`.
- [ ] Step 4: the image is uploaded before anything is installed. Duration ____ min, size ____ GB (`ls -lh data/images/<HOST>/`).
- [ ] Step 4: no input between the network boot and the login screen; status ends with `finished` and `PXE-Job: keiner`.
- [ ] Step 5: login with the Windows user name works and forces a password change; the report says `Prüfung: OK, N von N Dateien` with the `N` of step 1; `hostname` is the Windows name in lower case.
- [ ] Step 6: `rollback` prints no `ERROR` and sets the job `restore`.
- [ ] Step 7: restore runs with no input and the VM reboots by itself. Duration ____ min.
- [ ] Step 8: Windows boots, login works, `ROLLBACK-TEST.txt` and the documents are there, apps start.
- [ ] After the rollback `migratux status` shows `PXE-Job: keiner` and `restored: Rollback fertig …`.
- [ ] Times: network boot → login screen ____ min.

## If it fails
- `collect`: `no SSH connection`: Windows is off, the IP changed, or `sshd` is not running. On Windows: `Get-Service sshd`. From the server: `ssh vmadmin@<IP> hostname`.
- `collect`: `Permission denied`: wrong Windows password, or the user has no password. Use the name `whoami` shows (without the part before `\`).
- `collect`: `REMOTE HOST IDENTIFICATION HAS CHANGED`: the VM was reverted or the IP now belongs to another PC. `ssh-keygen -R <IP>` on the server, then again.
- `collect`: `cannot log in to \\…` or other red lines: they come from the scripts on Windows, the same messages as in [M2](M2-backup.md), "If it fails".
- Fallback if `collect` does not work at all: run the two scripts on Windows by hand ([M6](M6-rollback.md), "Before you start"), then continue with step 2 and note it.
- From step 3 on: the same help as in [M5](M5-reconfigure.md) (first boot) and [M6](M6-rollback.md) (image, restore, Windows does not boot, BitLocker).
- Step 7 boots Ubuntu instead of the restore: the VM started from the disk, not from the network. Power off and choose "EFI Network" again; the job is still there.
- Anything else: go back to `win-before-migration`, nothing is lost.

## What to send back
```
M5+M6 from the server: OK | FAILED
Date / tester:
Repo commit:
VMs + OS builds, size of the Windows disk (total / used):
collect: seconds, files
Image: minutes, size on the server
Network boot -> login screen: minutes
Apps: installed / failed / winboat / unknown (numbers from the report)
Files: N of N verified
Restore: minutes
Result per expected-result box: …
Problem (if any): what you saw, at which step
```

Attach:
- the log files: `report.txt`, `reconfigure.log`, `~/m56-status-linux.txt`, `~/m56-status.txt`, `~/m56-http.log`, `~/m56-migratux.log`
- a screenshot of: the `collect` output, the info screen, the Linux desktop with the files, the restore running, Windows with `ROLLBACK-TEST.txt`

## Results
Result files are in [results/](results/).

| Date | Result | File |
|---|---|---|
| 2026-11-29 | PARTIAL, two runs. Run 2 (demo video): full chain and rollback proven by server evidence and video; status showed `report` instead of `finished`; rollback failed on a full server disk until the LV was extended; `ROLLBACK-TEST.txt` not done | [results/M5-M6-2026-11-29.md](results/M5-M6-2026-11-29.md) |
