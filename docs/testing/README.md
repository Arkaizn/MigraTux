# Testing MigraTux

There are two kinds of tests:

- **Automatic tests** run on the dev machine. They need no VM. They use mocks and files in place of Windows, disks and network boot.
- **Manual VM tests** are the guides in this folder, one per milestone. Only these show whether the real thing works.

## Automatic tests

You need PowerShell 7 (`pwsh`) with Pester 5, and Docker (or a local `shellcheck` and `bats`).

```bash
# once: install Pester for your user
pwsh -c 'Install-Module Pester -RequiredVersion 5.7.1 -Scope CurrentUser -Force -SkipPublisherCheck'

tests/run.sh            # everything: Pester, shellcheck, bats, server check
tests/run.sh pester     # PowerShell tests only
tests/run.sh lint       # shellcheck only
tests/run.sh bats       # shell tests only
tests/run.sh server     # build the server images and check them with the rendered config
tests/run.sh --local    # use local shellcheck/bats instead of Docker
```

Docker mode builds a small Ubuntu 24.04 image (`tests/docker/Dockerfile`), so the shell code is tested with the same `awk` and `bash` as on the migrated PCs. Your user must be in the `docker` group.

## Manual VM tests

Set up the lab first: [lab-setup.md](../lab-setup.md) (three VMware VMs: `mtx-server`, `mtx-win`, `mtx-pxe`).

Do the guides in this order (same as [lab-setup.md](../lab-setup.md), part 4):

1. [M3: server and network boot](M3-server-pxe.md)
2. [M4: Linux installs by itself](M4-autoinstall.md)
3. [M1: Windows inventory](M1-inventory.md)
4. [M0: scripts on Windows PowerShell 5.1](M0-ps51-checker.md)
5. [M2: backup](M2-backup.md)
6. [M5: full chain, apps and files arrive on Linux](M5-reconfigure.md)
7. [M6: rollback to Windows](M6-rollback.md)
8. [M7: control command and info screen](M7-cli.md)

In place of 6 and 7: [M5 + M6, full migration of the Windows PC and rollback, steered from the server](M5-M6-from-server.md). It covers M5 on the real PC and the rollback of M6, but not the broken install of M6.

New guides start from [TEMPLATE.md](TEMPLATE.md).

## Results

One file per test day in [results/](results/), with an overview table and the rules for adding a result in [results/README.md](results/README.md).

Overview of all tests, findings and planned fixes, for the project documentation: [test-report.md](test-report.md).
