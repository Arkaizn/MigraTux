<#
.SYNOPSIS
    MigraTux: switches on the OpenSSH server of this Windows PC, so the
    MigraTux server can start inventory and backup here (migratux collect).
.DESCRIPTION
    One-time step per PC. Needs an administrator PowerShell and internet
    (Windows downloads the OpenSSH server). Safe to run again.

    One line, nothing has to be copied first (loaded from GitHub over HTTPS):
        iex (curl.exe -sL https://raw.githubusercontent.com/Arkaizn/MigraTux/main/collect/Enable-Ssh.ps1 | Out-String)

    Runs on Windows PowerShell 5.1. No "exit" in this file: with "| iex" it
    would close the window. Keep this file ASCII-only.
#>

function Invoke-MtxEnableSsh {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal $identity
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Host 'MigraTux: NOT DONE. Open Windows PowerShell with "Run as administrator" and start this again.' -ForegroundColor Red
        return
    }
    try {
        if (-not (Get-Service -Name sshd -ErrorAction SilentlyContinue)) {
            Write-Host 'MigraTux: installing the OpenSSH server (needs internet, can take a few minutes) ...'
            $capability = Get-WindowsCapability -Online -Name 'OpenSSH.Server*' | Select-Object -First 1
            if (-not $capability) { throw 'this Windows has no OpenSSH.Server capability' }
            Add-WindowsCapability -Online -Name $capability.Name -ErrorAction Stop | Out-Null
        }
        Set-Service -Name sshd -StartupType Automatic -ErrorAction Stop
        Start-Service -Name sshd -ErrorAction Stop
        if (-not (Get-NetFirewallRule -Name 'mtx-sshd' -ErrorAction SilentlyContinue)) {
            New-NetFirewallRule -Name 'mtx-sshd' -DisplayName 'MigraTux SSH' -Direction Inbound `
                -Protocol TCP -LocalPort 22 -Action Allow -ErrorAction Stop | Out-Null
        }
    } catch {
        Write-Host "MigraTux: NOT DONE. $($_.Exception.Message)" -ForegroundColor Red
        return
    }

    $user = $env:USERNAME
    $addresses = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } |
        ForEach-Object { $_.IPAddress })
    Write-Host "MigraTux: the SSH server is running (service sshd: $((Get-Service -Name sshd).Status))." -ForegroundColor Green
    foreach ($address in $addresses) {
        Write-Host "On the MigraTux server:  ./migratux collect $user@$address"
    }
    Write-Host "The server asks for the Windows password of $user. An account without a password cannot log in over SSH."
}

Invoke-MtxEnableSsh
