# MigraTux test report

Status: 2026-11-29. An overview of all manual VM tests so far: what was tested, how each test turned out, and what we plan to do about the problems. The details of every run are in the [result files](results/README.md); this report only summarises them.

## What was tested

We tested MigraTux in a VMware Workstation lab with three VMs. `mtx-server` is the MigraTux server: Ubuntu Server with Docker. The result files of 16 and 17 November note 24.04; the login banner on 29 November shows Ubuntu 26.04.1 LTS. `mtx-win` is the Windows PC that gets migrated: VM `WP1-22H2`, Windows 10 Education build 19045, 40 GB disk, users `vmadmin` and `vmuser`. `mtx-pxe` is an empty PC used for the install tests. The PCs get Ubuntu 24.04 over the network. The project group ran the tests between 16 and 29 November 2026, one milestone (M0 to M7) at a time, each with its own step-by-step guide in this folder. On 29 November the whole migration of the Windows PC and the rollback ran twice. The second run was recorded on video and checked against the server's logs.

Next to these manual tests there are automatic tests (`tests/run.sh`). They run without VMs and check the logic, see [README.md](README.md).

## Test cases and results

| ID | What it checks | Result | Evidence | File |
|---|---|---|---|---|
| M0 | The Windows scripts and their tests run on the old Windows PowerShell 5.1 | passed | 17.11.: Pester `Failed: 0, Skipped: 3`, umlaut round trip OK | [M0](results/M0-2026-11-17.md) |
| M1 | The inventory script lists apps, user folders, printers, network and hardware | passed | 17.11.: 33 rows in 5 categories, valid CSV. Store apps are not listed (known limit) | [M1](results/M1-2026-11-17.md) |
| M3 | The server starts, an empty PC boots from the network, Windows reaches the file share | passed | 16.11.: boot menu over the network, `net use` and file copy OK | [M3](results/M3-2026-11-16.md) |
| M4 | An empty PC installs Ubuntu over the network with no input | failed, then passed | 16.11.: failed (the ISO did not fit into RAM). 17.11. after the switch to NFS: passed, GRUB menu → login screen 11:23 min, also works with 4 GB RAM | [M4 16.11.](results/M4-2026-11-16.md), [M4 17.11.](results/M4-2026-11-17.md) |
| M4 offline | The install works without internet | failed | 17.11. run 2: the desktop packages come from the internet (`apt` exit code 100). Offline install is not built yet | [M4 17.11.](results/M4-2026-11-17.md) |
| M2 run A | A normal backup copies the user files to the server and checks each one | passed | 29.11. run 2: `OK: 86 files (73 MB) copied and verified in 6 s`, `ALL-FILES-OK` on the server | [M2](results/M2-2026-11-29.md) |
| M2 run B | Many files (2000, with umlauts, one of 300 MB) all arrive | not tested | | [M2](results/M2-2026-11-29.md) |
| M2 run C | A full server disk stops the backup cleanly | not tested | the disk filled up on 29.11., but later, see findings | [M2](results/M2-2026-11-29.md) |
| M5 | The real Windows PC becomes Linux: apps installed, files restored and checked | passed (small PC) | 29.11. run 2: 8 apps installed, 0 failed, `Prüfung: OK, 86 von 86 Dateien`. Password change forced at the first login, `hostname` `wp1`, Firefox and VS Code start (reported by the tester) | [M5+M6](results/M5-M6-2026-11-29.md) |
| M5 guide | The same on the empty PC with 2000 files | not tested | | [M5+M6](results/M5-M6-2026-11-29.md) |
| M6 rollback | After a good install, one command brings Windows back | partly | 29.11. run 2: restore 1:50 min, Windows starts with no boot menu, documents open (reported). The first two attempts failed because the server disk was full | [M5+M6](results/M5-M6-2026-11-29.md) |
| M6 failure | A broken install, then the rollback | not tested | | [M5+M6](results/M5-M6-2026-11-29.md) |
| M5+M6 run 1 | The same full chain, first run of 29.11. | partly | Windows came back (reported by the tester). The server evidence is lost: the server was reset to a snapshot before run 2 | [M5+M6](results/M5-M6-2026-11-29.md) |
| M7 part 1 | The control command `migratux`: help, status, refusals, start/stop, log | passed | 18.11.: all refusals with `ERROR:` and exit code 1, every action in the log | [M7 18.11.](results/M7-2026-11-18.md) |
| M7 part 2 | Status and info screen follow the PC; reboot of the finished Linux PC | partly | 29.11.: info screen readable with `[x]`/`[>]` and the next steps. Status ended at `report` instead of `finished`. Reboot after the login not tested | [M7 29.11.](results/M7-2026-11-29.md) |
| M7 part 3 | Status texts for image, install, restore, restored | passed | 29.11.: all four texts in the events, the status ends at `restored` | [M7 29.11.](results/M7-2026-11-29.md) |

## How long a migration takes

Run 2 of 29 November: Windows 10 VM with a 40 GB disk, 73 MB of user files, 8 apps. Times come from the server log and the video.

| Step | Duration |
|---|---|
| `collect` (inventory and backup over SSH) | 19 s |
| Disk image (40 GB disk → 22 GB on the server) | 2 min 25 s |
| Ubuntu install | 6 min 18 s |
| First boot (apps, files, check, report) | 2 min 26 s |
| Network boot → Linux login screen | about 15 min (14 min 53 s) |
| Rollback command → Windows lock screen | about 3.5 min (restore alone: 1 min 50 s) |

For the user this means that a small PC is gone for about a quarter of an hour and then has Linux with its apps and files. If something is wrong, Windows is back about 4 minutes after the rollback command. Bigger disks and more data take longer; we have not measured that yet.

## Findings and planned fixes

Severity: **blocks** = the migration or the rollback stops; **annoying** = it works, but misleads or slows down the technician or the user; **cosmetic** = only looks wrong.

| What happened | Severity | Planned fix | Status |
|---|---|---|---|
| **Server disk full, rollback failed with no warning** (29.11. run 2). The 22 GB disk image filled the server's 39 GB root disk to 100 %. Nothing warned. `migratux rollback` then stopped with `printf: write error: No space left on device`. Extending the disk fixed it | blocks | We plan a free-space check before `start` and before `rollback`, a clear error message, and the required free disk space (one image per PC plus about 8 GB) in the requirements and the lab setup, with a bigger disk there | open |
| **Wrong last step in `migratux status`**: `report` instead of `finished` (29.11.), `firstboot` instead of `failed` (M4). Steps that arrive in the same second are sorted by name | annoying | We plan to sort steps of the same second by their order in the migration, not by name | open |
| **Remaining time on the info screen far too high**: 13 to 17 min shown, about 2.5 min real; the install shows 20 to 30 min, real 6 min | annoying | We plan to base the estimates on the times measured in the lab | open |
| **The first boot waits for the network** (`systemd-networkd-wait-online`, M4) | annoying | We plan to find the cause (probably waiting for all network adapters) and to shorten the wait | open |
| **The info screen is shown too briefly**: almost not at all when the first boot fails fast (M4), about 20 s at the end of a good run (29.11.) | annoying | We plan to keep the screen until the user presses a key, or for a fixed time | open |
| **Windows shortcuts arrive as plain files**: `Visual Studio Code.lnk`, `xampp-control.exe - Verknüpfung.lnk` and `desktop.ini` lie on the Linux desktop (video, 29.11.) | annoying | We plan to keep these files in the backup, but not to copy them to the Linux desktop; the apps themselves come from the app list | open |
| **A systemd line covers the bottom of the info screen** (`Job migratux-firstboot.service/start running`) | cosmetic | We plan to keep systemd status messages off that screen during the first boot | open |
| **`collect` prints raw PowerShell XML** (`#< CLIXML`) on the server | cosmetic | We plan to pass on only plain text lines from the Windows script | open |
| **Windows clock one hour behind after the rollback**. Probably the usual difference: Windows keeps local time in the hardware clock, Linux keeps UTC | cosmetic | none for now | decided not to fix now |
| **Install needs internet** (M4): the desktop packages are downloaded during the install | blocks (without internet) | We plan to serve the packages from the MigraTux server, so the install works offline | open |
| **Server network adapter hung under load** (M4, VMware `e1000`) | blocks (in the lab) | Switched to `vmxnet3`. We plan to write this into the lab setup | fixed in the lab, docs open |
| **ISO did not fit into the RAM of the PC** (M4, 16.11.) | blocks | Netboot over NFS instead of loading the ISO into RAM | fixed (17.11.) |
| **Microsoft Store apps are not listed** in the inventory (M1) | annoying | Known limit: the script reads only the classic list of installed programs | open |

## Not tested yet

Items marked **(1 run)** can all be covered by the one further run proposed below.

| What | Why it matters | What it needs (setup, rough time) |
|---|---|---|
| Windows 11 **(1 run)** | The PCs of a customer may run Windows 11; only Windows 10 is tested | A Windows 11 VM (UEFI, TPM) as `mtx-win`, about 1 h setup, then the normal run |
| Many files **(1 run)** | Pitch scenario "many user files"; today only 86 files | The 2000 files with umlauts and the 300 MB file of the M2 guide (run B) on the client, about 15 min more |
| Lower-case login **(1 run)** | Windows names like `Anna.Muster` must become a valid Linux login; today the names were already lower case | A Windows user with capital letters and some files, about 10 min |
| `ROLLBACK-TEST.txt` **(1 run)** | Proves that Windows comes back exactly as it was before the migration | One file on the Windows desktop before `collect`, 1 min |
| Start an app on Windows after the rollback **(1 run)** | Proves that programs work again, not only files | 2 min at the end of the run |
| Reboot of the finished Linux PC **(1 run)** | The PC must start Linux from its disk and not install again (M7 step 7) | One reboot after the first login, before the rollback, 5 min |
| Full disk during the backup | Pitch scenario "low disk space": the backup must stop cleanly | A separate run of M2 run C: fill the server disk, then `collect`, about 30 min |
| Broken install, then rollback | Pitch scenario "failure, then rollback" | A separate run of the M6 guide: break the install on purpose, then roll back, about 2 h |
| Real PCs | VMs behave differently from real hardware (network cards, firmware, disk speed) | A spare PC with UEFI and network boot in the lab network, about half a day |
| Offline install | The project goal is an install without internet (M4); today it does not exist | First build it (packages from the server), then a run without internet, about 1 h |

**Proposed further run (about 3 h):** a Windows 11 client with a user that has capital letters in its name, the 2000 files of M2 run B, and `ROLLBACK-TEST.txt` on the desktop. Use a server disk with enough free space. Then `collect` and `start`. Check the login with the lower-case name and reboot the Linux PC once. Then run the rollback, check `ROLLBACK-TEST.txt` and the documents, and start an app on Windows. This covers all six items marked (1 run).

## Overall status

MigraTux is a working prototype: the full migration of one Windows 10 VM and the rollback ran end to end, with evidence, in the lab. The three pitch scenarios (low disk space, many files, failure then rollback) are not tested yet. Windows 11 and real PCs are not tested. The install still needs internet.
