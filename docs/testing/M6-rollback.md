# M6: Rollback, Windows comes back after a failed migration (manual VM test)

| | |
|---|---|
| Milestone | M6 |
| Test doc version | 2026-11-11 |
| Time estimate | ~2 h, mostly waiting (image 20–40 min, broken install 10, restore 20–40, checks 10) |
| Destructive? | **yes: wipes the disk of `mtx-win`** and writes it back. Take a snapshot first. |

## Goal
Pitch scenario **failure → rollback**: before the disk is wiped, a full copy of it goes to the server. The install is then broken on purpose. One command on the server and one network boot bring Windows back, with all data.

This test uses the Windows VM itself as the PC that is migrated (the real path, same MAC address).

## VMs needed

| VM | Needed | Snapshot to restore first | Notes |
|---|---|---|---|
| `mtx-server` | ☑ | `server-clean` | free disk space: at least the **used** size of the Windows disk (check with `df -h ~/MigraTux/server/data`) |
| `mtx-win` | ☑ | `win-clean`, then see below | UEFI, set RAM to **8 GB** for this test (4 GB also works since the installer is read over NFS: tested in M4 on 2026-11-17, slower) |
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
  If `git clone` says "already exists and is not an empty directory", `~/MigraTux` is not the repo: see [lab-setup.md](../lab-setup.md), part 2.
- On `mtx-win`, in **Windows PowerShell** (blue icon, not `pwsh`), get the code into `C:\Migratux`:
  ```powershell
  New-Item -ItemType Directory C:\Migratux -Force | Out-Null; cd C:\Migratux
  if (Test-Path .git) { git pull } else { git clone https://github.com/Arkaizn/MigraTux.git . }
  ```
  The `.` at the end puts the code straight into `C:\Migratux` (no `Migratux\MigraTux`); this only works in an empty folder. If `git clone` says "already exists and is not an empty directory", the folder is not the repo: see [lab-setup.md](../lab-setup.md), part 3.
- On `mtx-win`: put a file `ROLLBACK-TEST.txt` with today's date on the Desktop. Then run inventory + backup in Windows PowerShell (replace `<SERVER_IP>` with the `SERVER_IP` from `server/.env`; the Windows scripts do not read it):
  ```powershell
  Set-ExecutionPolicy -Scope Process Bypass
  cd C:\Migratux
  .\collect\Get-Inventory.ps1 -OutDir C:\Migratux\out
  .\collect\Backup-ToServer.ps1 -InventoryPath C:\Migratux\out\inventory-$env:COMPUTERNAME.csv `
      -Destination \\<SERVER_IP>\migratux -User migratux -Password ChangeMe-Lab1
  echo "exit code: $LASTEXITCODE"
  ```
- Shut Windows down **completely**: `shutdown /s /t 0` in PowerShell.
- VM settings of `mtx-win`: 8 GB RAM. Take a VMware snapshot `win-before-m6` (safety net if the rollback itself fails).

## Steps
1. On `mtx-server`:
   ```bash
   cd ~/MigraTux/server
   ./migratux start <HOST>          # disk image + install
   ./migratux status <HOST>         # PXE-Job: migrate
   watch -n 10 ./migratux status <HOST>
   ```
2. Start `mtx-win` **from the network**. Windows is on the disk, so this VM does not do it by itself: VM > Power > Power On to Firmware > "EFI Network".
3. Wait while the status shows `image: Disk-Abbild von … wird gesichert`. Note how long it takes. Then the status changes to `image-done` and `install`.
4. **Break it on purpose:** about 3 minutes after `install` appeared (the installer is now writing to the disk), power the VM off hard: VM > Power > Power Off.
5. Prove that it is broken: power the VM on normally (from disk). Windows does not start. Take a screenshot. Power off.
6. On `mtx-server`:
   ```bash
   ./migratux status <HOST>         # Disk-Abbild: ja (… GB, date)
   ls -lh data/images/<HOST>/
   ./migratux rollback <HOST>       # checks the image, then: PXE-Job restore
   ```
7. Start `mtx-win` from the network again (as in step 2). Do not touch it. The status shows `restore`, later `restored`. The VM reboots by itself.
8. Windows starts. Log in. Check that `ROLLBACK-TEST.txt` is on the Desktop, open a few documents, start one app.
9. On `mtx-server`: `./migratux status <HOST> > ~/m6-status.txt; docker compose logs http > ~/m6-http.log; cp data/log/migratux.log ~/m6-migratux.log`

### Extra check: a second try keeps the good image
10. Optional, 5 minutes: after step 5 (broken disk), instead of the rollback run `./migratux start <HOST>` and network-boot once more. The status must show `image-kept: Vorhandenes Disk-Abbild … bleibt erhalten`, **not** a new `image`. Power off, then continue with step 6.

## Expected result
- [ ] Step 3: the image is uploaded before anything is installed. Duration ____ min, size on the server ____ GB (`ls -lh`).
- [ ] Step 5: Windows no longer boots (the failure is real).
- [ ] Step 6: `rollback` prints no `ERROR` and sets the job `restore`.
- [ ] Step 7: restore runs with no input and the VM reboots by itself. Duration ____ min.
- [ ] Step 8: Windows boots, login works, `ROLLBACK-TEST.txt` and the documents are there, apps start.
- [ ] After the rollback `migratux status` shows `PXE-Job: keiner` and `restored: Rollback fertig …`; a normal reboot of the VM starts Windows, not the installer.
- [ ] Step 10 (if done): `image-kept` appeared and `data/images/<HOST>/disk.info` kept its old date.

## If it fails
- Step 3 fails with "disk image upload failed … Nothing was wiped": the server disk is full (`df -h data`). Windows is untouched: boot it from disk, free space, `./migratux start <HOST> --new-image`.
- Windows does not boot after the restore, firmware says no boot device or starts "ubuntu": open the firmware boot menu (Power On to Firmware) and choose "Windows Boot Manager". Note that this was needed.
- Windows asks for a **BitLocker recovery key**: note it. Device encryption reacts to the changed boot path. Lab VMs normally have BitLocker off.
- `rollback` says the image is damaged: do not continue; send `m6-http.log`. Go back to the snapshot `win-before-m6`.
- Restore stops with "disk … is smaller than the image": the VM disk was changed between image and restore.
- Windows starts a disk check after the restore: the VM was not shut down cleanly before the image (fast startup). Let it finish and note it.
- Anything else: go back to `win-before-m6`, nothing is lost.

## What to send back
```
M6 test: OK | FAILED
Date / tester:
Repo commit:
VMs + OS builds, size of the Windows disk (total / used):
Image: minutes, size on the server
Restore: minutes
Result per expected-result box: …
Problem (if any): what you saw, at which step
```

Attach:
- the log files: `~/m6-status.txt`, `~/m6-http.log`, `~/m6-migratux.log`
- a screenshot of: the broken boot (step 5), the restore running, Windows with `ROLLBACK-TEST.txt` (step 8)

## Results
Result files are in [results/](results/).

| Date | Result | File |
|---|---|---|
| 2026-11-29 | not run with this guide. Rollback after a working install with the combined guide (run 2: restore 1:50 min, Windows back without boot menu; failed first on a full server disk); broken install (steps 4-5) not done | [results/M5-M6-2026-11-29.md](results/M5-M6-2026-11-29.md) |
