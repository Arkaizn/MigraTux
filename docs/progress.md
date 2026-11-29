# MigraTux: where are we? (simple version)

Last update: 2026-11-29

## In one sentence

All parts are **written** and pass the automatic tests. Server, network boot, install, inventory and the control command are **tested on VMs**. On 2026-11-29 the **whole migration of the Windows VM and the rollback ran twice**. The second run is proven by the server log and a video: Windows became Linux in about 15 minutes with all 86 files checked, and the rollback brought Windows back in under 4 minutes. The pitch tests "many files", "low disk space" and "failure, then rollback" are **still open**.

## What MigraTux does, in 5 steps

1. **Collect**: a script looks at the Windows PC and writes a list (CSV): apps, folders, printers, hardware.
2. **Back up**: the user's files are copied to the server and checked.
3. **Install**: the PC starts from the network and installs Ubuntu by itself.
4. **Reconfigure**: Linux installs replacement apps and copies the files back.
5. **Rollback**: if something goes wrong, a saved copy of the whole disk brings Windows back.

## What is written

| Part | Where | Written | Automatic tests | Tested on a VM |
|---|---|---|---|---|
| Server (file share, network boot, web server) | `server/` | yes | yes | **yes** (2026-11-16) |
| Unattended Ubuntu install | `install/` | yes | yes | **yes** (2026-11-17), needs internet |
| Windows list script (baseline) | `collect/Get-Inventory.ps1` | yes | yes | **yes** (2026-11-17, Windows 10) |
| Windows backup script | `collect/Backup-ToServer.ps1` | yes | yes | **partly** (2026-11-29: normal backup, 86 files, all checked OK) |
| Apps + files on Linux | `reconfigure/` | yes | yes | **yes** for a small PC (2026-11-29: 8 apps installed, Firefox and VS Code start, 86/86 files OK); many files not tested |
| Rollback (disk copy and restore) | `install/mtx-early.sh` | yes | yes | **partly** (2026-11-29: Windows came back in 3.5 min; not after a broken install) |
| Control command `migratux` | `server/migratux` | yes | yes | **yes** for the commands (2026-11-18); status shows a wrong last step (`report` instead of `finished`) |
| Info screen on the PC | `reconfigure/screen.sh` | yes | yes | **yes** (2026-11-29, readable; remaining time far too high) |

"Automatic tests" run on the dev machine with fake Windows, fake disks and a fake server
(`tests/run.sh`). They catch logic mistakes. They **cannot** prove that network boot,
the install or Windows really work. Only the VM tests can.

## What you can test now

First set up the three test VMs: [lab-setup.md](lab-setup.md).

Every part has a step-by-step guide in `docs/testing/`. Each guide starts from the
clean snapshots of the lab. Do them in this order, so a problem shows up in the simplest test first:

| # | Guide | What you check | VMs | Time | Done? |
|---|---|---|---|---|---|
| 1 | `M3-server-pxe.md` | server starts, empty VM shows the boot menu, Windows opens the share | server, pxe, win | 45 min | OK 2026-11-16 |
| 2 | `M4-autoinstall.md` | empty VM installs Ubuntu with no input | server, pxe | 50 min | OK 2026-11-17 (needs internet) |
| 3 | `M1-inventory.md` | Windows list script | win | 20 min | OK 2026-11-17 |
| 4 | `M2-backup.md` | backup; also many files; also server disk full | server, win | 45 min | partly 2026-11-29: normal backup OK; many files and disk full **open** |
| 5 | `M5-reconfigure.md` | full chain: apps and files arrive on Linux | all three | 90 min | not run as written; 2000 files **open** |
| 6 | `M6-rollback.md` | break it on purpose, roll back to Windows | server, win | 2 h | not run as written; broken install **open** |
| 7 | `M7-cli.md` | `migratux` command and the info screen | server | 15 min | commands OK 2026-11-18; info screen OK 2026-11-29; last step wrong |
| 5+6 | `M5-M6-from-server.md` (new 2026-11-25, can replace 5 and the rollback part of 6) | everything typed on the server: `migratux scan` finds the Windows PC, `migratux collect` runs inventory + backup on Windows over SSH, the Windows PC becomes Linux, then rollback | server, win | 2.5 h | ran twice 2026-11-29, run 2 proven by server log and video; **partly**: status text wrong, key presses and `ROLLBACK-TEST.txt` not confirmed |

Each guide ends with "What to send back". Paste that to Claude; failures become fix tasks.

Results of every test day: [testing/results/](testing/results/README.md).

## The three pitch scenarios

| Scenario | Where it is tested | Done? |
|---|---|---|
| Low disk space: stops cleanly | `M2-backup.md`, run C | **open**. On 2026-11-29 the server disk filled up during the disk image and the rollback failed with an unclear error (see below). That is a warning, not this test |
| Many user files: all arrive | `M2-backup.md` run B, `M5-reconfigure.md` | **open** (2026-11-29 had 86 files) |
| Failure, then rollback | `M6-rollback.md` | **open**: the rollback works after a good install (2026-11-29, run 2, server log and video), but the failure was not tested |

## Open after 2026-11-29

- **Server disk full (found 2026-11-29, run 2).** The lab server's root disk (39 GB, the Ubuntu default on an 80 GB VM disk) filled up with the 22 GB disk image. Nothing warned. The next `migratux rollback` failed with `printf: write error: No space left on device`. Extending the disk (`lvextend`) fixed it, and the rollback then worked. To do (suggested, not done yet): say in the requirements and the lab setup how much free space is needed (one image per PC, about half its disk, plus about 8 GB plus the user data), extend the disk in the lab setup, and let `start` and `rollback` check the free space and give a clear message.
- `migratux status` shows `report` (run 2) or `verify` (run 1) as the last step instead of `finished`. Cause confirmed: two steps in the same second are sorted by name.
- Not done in run 2: `ROLLBACK-TEST.txt` on Windows (not created), starting an app on Windows after the rollback (not reported). No key was pressed on the PC except to choose the network boot (reported by the tester).
- The install needs internet (goal: offline).
- Not tested: Windows 11, many files, a full disk during the backup, a broken install before the rollback, reboot of the finished Linux PC (M7 step 7).
- Small things: the remaining time on the info screen is far too high (13 min shown, 2.5 min real), a systemd line covers the bottom of the info screen, `collect` prints raw PowerShell XML. The remaining time stays open, no fix for now. The Windows clock was one hour behind after the rollback (probably the usual local-time/UTC difference of the hardware clock): noted, not to be fixed for now.

## Good to know

- The installer is no longer loaded into the RAM of the PC: the PC reads it from the server over NFS. The install works with 4 GB RAM (tested in M4 on 2026-11-17, about 15-17 min, slower boot than with 8 GB). The test VM `mtx-pxe` stays at 8 GB.
- Network boot works with **UEFI** only, not old BIOS mode.
- The network needs a **DHCP server** (router, or VMware NAT in the lab). MigraTux does not hand out IP addresses itself.
- A PC is only installed after `./migratux start <PC-NAME>` on the server. It never installs by itself.
- Passwords in `server/.env` are for the lab only (no encryption yet).
- Not moved over automatically: printers, network drives, app settings. The report lists them as "to do by hand".
- The Windows list script is a **baseline**. The teammate's script can replace it if its CSV has the same format (`docs/contracts/inventory-csv.md`).

## Not started

- M8: WinBoat for apps without a Linux alternative, web UI (only if time is left).
- M9: the demo on the two real laptops and the timelapse video.
