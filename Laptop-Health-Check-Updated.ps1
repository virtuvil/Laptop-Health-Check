<#
.SYNOPSIS
    Second-Hand Lenovo Laptop Health Check
.DESCRIPTION
    Runs a battery of diagnostic checks (battery health, disk health, TPM,
    Windows activation, specs, suspicious software, updates, etc.) and
    generates a readable report on the Desktop.
.NOTES
    Run this in an ELEVATED (Administrator) PowerShell window for full results.
    Right-click PowerShell -> "Run as Administrator", then run:
        Set-ExecutionPolicy -Scope Process Bypass -Force
        .\Laptop-Health-Check.ps1
#>

$ErrorActionPreference = "SilentlyContinue"
# Use the actual Desktop path (handles OneDrive-redirected Desktops, which
# $env:USERPROFILE\Desktop does NOT account for on many modern Windows setups).
$DesktopPath = [Environment]::GetFolderPath("Desktop")
$ReportPath = Join-Path $DesktopPath "LaptopHealthReport_$(Get-Date -Format 'yyyyMMdd_HHmmss').txt"
$sb = New-Object System.Text.StringBuilder

function Add-Section($title) {
    [void]$sb.AppendLine("")
    [void]$sb.AppendLine("=" * 70)
    [void]$sb.AppendLine(" $title")
    [void]$sb.AppendLine("=" * 70)
}

function Add-Line($text) {
    [void]$sb.AppendLine($text)
}

Write-Host "Running Laptop Health Check... this may take a minute." -ForegroundColor Cyan

# Check if running as admin
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "WARNING: Not running as Administrator. Some checks (battery report, disk health) may fail or be incomplete." -ForegroundColor Yellow
}

# -----------------------------------------------------------------------
Add-Section "SYSTEM OVERVIEW"
$cs = Get-CimInstance Win32_ComputerSystem
$bios = Get-CimInstance Win32_BIOS
$os = Get-CimInstance Win32_OperatingSystem
Add-Line "Manufacturer      : $($cs.Manufacturer)"
Add-Line "Model             : $($cs.Model)"
Add-Line "Serial Number     : $($bios.SerialNumber)"
Add-Line "BIOS Version      : $($bios.SMBIOSBIOSVersion)"
Add-Line "BIOS Release Date : $($bios.ReleaseDate)"
Add-Line "OS                : $($os.Caption) (Build $($os.BuildNumber))"
Add-Line "OS Install Date   : $($os.InstallDate)"
Add-Line "Last Boot Time    : $($os.LastBootUpTime)"

# -----------------------------------------------------------------------
Add-Section "CPU / RAM / STORAGE SPECS"
$cpu = Get-CimInstance Win32_Processor
Add-Line "CPU               : $($cpu.Name)"
Add-Line "Cores / Threads   : $($cpu.NumberOfCores) / $($cpu.NumberOfLogicalProcessors)"
Add-Line "Max Clock Speed   : $($cpu.MaxClockSpeed) MHz"

$ramGB = [math]::Round(($cs.TotalPhysicalMemory / 1GB), 2)
Add-Line "Total RAM         : $ramGB GB"
Get-CimInstance Win32_PhysicalMemory | ForEach-Object {
    Add-Line ("  - Stick: {0} GB, Speed: {1} MHz, Manufacturer: {2}" -f ([math]::Round($_.Capacity/1GB,2)), $_.Speed, $_.Manufacturer)
}

Add-Line ""
Add-Line "Disks:"
Get-CimInstance Win32_DiskDrive | ForEach-Object {
    Add-Line ("  - {0} | Size: {1} GB | Interface: {2} | Media Type: {3}" -f $_.Model, [math]::Round($_.Size/1GB,2), $_.InterfaceType, $_.MediaType)
}

# -----------------------------------------------------------------------
Add-Section "DISK HEALTH (SMART STATUS)"
Get-CimInstance -Namespace root\wmi -ClassName MSStorageDriver_FailurePredictStatus | ForEach-Object {
    $status = if ($_.PredictFailure) { "WARNING: Failure Predicted!" } else { "OK" }
    Add-Line "Disk Instance: $($_.InstanceName) -> Status: $status"
}
try {
    Get-PhysicalDisk | ForEach-Object {
        Add-Line ("Disk: {0} | HealthStatus: {1} | OperationalStatus: {2} | MediaType: {3}" -f $_.FriendlyName, $_.HealthStatus, $_.OperationalStatus, $_.MediaType)
    }
} catch {
    Add-Line "Get-PhysicalDisk not available on this system."
}

# -----------------------------------------------------------------------
Add-Section "BATTERY HEALTH"
try {
    $battReportPath = "$env:TEMP\battery-report.html"
    powercfg /batteryreport /output $battReportPath | Out-Null
    if (Test-Path $battReportPath) {
        $html = Get-Content $battReportPath -Raw
        # Battery report HTML layout varies slightly by Windows build, so match loosely
        # (label text, then the first mWh figure that follows it, regardless of exact tags).
        if ($html -match '(?is)DESIGN CAPACITY.*?([\d,]+)\s*mWh') { $designCap = $matches[1] -replace ',','' }
        if ($html -match '(?is)FULL CHARGE CAPACITY.*?([\d,]+)\s*mWh') { $fullCap = $matches[1] -replace ',','' }
        if ($designCap -and $fullCap) {
            $healthPct = [math]::Round(([double]$fullCap / [double]$designCap) * 100, 1)
            Add-Line "Design Capacity    : $designCap mWh"
            Add-Line "Full Charge Cap.   : $fullCap mWh"
            Add-Line "Battery Health     : $healthPct % of original capacity"
            if ($healthPct -lt 70) {
                Add-Line "  -> WARNING: Battery is significantly degraded. Consider negotiating price or planning a replacement."
            } elseif ($healthPct -lt 85) {
                Add-Line "  -> NOTE: Battery shows moderate wear, still usable but factor into your offer."
            } else {
                Add-Line "  -> Battery health looks good."
            }
        } else {
            Add-Line "Could not parse capacity values. Full report saved at: $battReportPath"
        }
        Add-Line "Full HTML report saved to: $battReportPath (open in browser for charge cycle history)"
    } else {
        Add-Line "Battery report could not be generated (may not apply to desktops)."
    }
} catch {
    Add-Line "Error generating battery report: $_"
}

# -----------------------------------------------------------------------
Add-Section "TPM STATUS (Windows 11 readiness)"
try {
    $tpm = Get-Tpm
    Add-Line "TPM Present        : $($tpm.TpmPresent)"
    Add-Line "TPM Ready          : $($tpm.TpmReady)"
    Add-Line "TPM Enabled        : $($tpm.TpmEnabled)"
    Add-Line "TPM Activated      : $($tpm.TpmActivated)"
} catch {
    Add-Line "Could not retrieve TPM info (Get-Tpm may require Admin rights)."
}

# -----------------------------------------------------------------------
Add-Section "SECURE BOOT STATUS"
try {
    $sb_status = Confirm-SecureBootUEFI
    Add-Line "Secure Boot Enabled: $sb_status"
} catch {
    Add-Line "Secure Boot check failed (likely Legacy BIOS mode or requires Admin)."
}

# -----------------------------------------------------------------------
Add-Section "WINDOWS ACTIVATION STATUS"
try {
    $license = Get-CimInstance SoftwareLicensingProduct -Filter "Name like 'Windows%'" | Where-Object { $_.PartialProductKey }
    foreach ($lic in $license) {
        $statusMap = @{0="Unlicensed";1="Licensed";2="OOB Grace";3="OOT Grace";4="Non-Genuine Grace";5="Notification";6="Extended Grace"}
        Add-Line "Product            : $($lic.Name)"
        Add-Line "License Status     : $($statusMap[[int]$lic.LicenseStatus])"
    }
} catch {
    Add-Line "Could not retrieve activation status."
}

# -----------------------------------------------------------------------
Add-Section "USER ACCOUNTS ON THIS DEVICE"
Get-LocalUser | ForEach-Object {
    Add-Line ("  - {0} | Enabled: {1} | LastLogon: {2}" -f $_.Name, $_.Enabled, $_.LastLogon)
}

# -----------------------------------------------------------------------
Add-Section "WINDOWS UPDATE HISTORY (Last 10)"
try {
    Get-CimInstance -ClassName Win32_QuickFixEngineering | Sort-Object InstalledOn -Descending | Select-Object -First 10 | ForEach-Object {
        Add-Line "  - $($_.HotFixID) | Installed: $($_.InstalledOn) | $($_.Description)"
    }
} catch {
    Add-Line "Could not retrieve update history."
}

# -----------------------------------------------------------------------
Add-Section "POTENTIALLY UNWANTED / REMOTE ACCESS SOFTWARE CHECK"
$watchList = @("teamviewer","anydesk","vnc","logmein","supremo","ammyy","chrome remote desktop","gotomypc")
# NOTE: Deliberately NOT using Get-CimInstance Win32_Product here - it is known to be
# very slow and can trigger MSI self-repair/reconfiguration as a side effect.
# Registry read is fast and read-only.
$installedApps = Get-ItemProperty "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*", "HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*", "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*" |
    Where-Object { $_.DisplayName } | Select-Object @{n='Name';e={$_.DisplayName}}, @{n='Version';e={$_.DisplayVersion}}
$flagged = $installedApps | Where-Object { $n = $_.Name; $watchList | Where-Object { $n -match $_ } }
if ($flagged) {
    Add-Line "FLAGGED software found (verify these are yours / remove if unexpected):"
    $flagged | ForEach-Object { Add-Line "  - $($_.Name) $($_.Version)" }
} else {
    Add-Line "No known remote-access tools detected in installed programs list."
}
Add-Line ""
Add-Line "Full installed program count: $($installedApps.Count) (see Settings > Apps for full review)"

# -----------------------------------------------------------------------
Add-Section "NETWORK ADAPTERS (Wi-Fi / Ethernet / Bluetooth)"
Get-NetAdapter | ForEach-Object {
    Add-Line ("  - {0} | Status: {1} | Link Speed: {2}" -f $_.Name, $_.Status, $_.LinkSpeed)
}

# -----------------------------------------------------------------------
Add-Section "CAMERA / AUDIO DEVICES DETECTED"
Get-CimInstance Win32_PnPEntity | Where-Object { $_.PNPClass -eq "Camera" -or $_.PNPClass -eq "Image" } | ForEach-Object {
    Add-Line "Camera Device      : $($_.Name)"
}
Get-CimInstance Win32_SoundDevice | ForEach-Object {
    Add-Line "Audio Device       : $($_.Name)"
}

# -----------------------------------------------------------------------
Add-Section "DEVICE MANAGER - HARDWARE ERRORS"
$badDevices = Get-CimInstance Win32_PnPEntity | Where-Object { $_.ConfigManagerErrorCode -ne 0 }
if ($badDevices) {
    Add-Line "WARNING: Devices reporting errors (yellow-bang equivalents):"
    $badDevices | ForEach-Object { Add-Line "  - $($_.Name) | Error Code: $($_.ConfigManagerErrorCode)" }
    Add-Line "  -> Missing/faulty drivers can mean Wi-Fi, camera, fingerprint reader, etc. don't work."
} else {
    Add-Line "No devices reporting errors - all recognized hardware has working drivers."
}

# -----------------------------------------------------------------------
Add-Section "DISK FREE SPACE"
Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | ForEach-Object {
    $freeGB = [math]::Round($_.FreeSpace/1GB,1)
    $sizeGB = [math]::Round($_.Size/1GB,1)
    Add-Line "  - Drive $($_.DeviceID) : $freeGB GB free of $sizeGB GB"
}

# -----------------------------------------------------------------------
Add-Section "BITLOCKER STATUS"
try {
    Get-BitLockerVolume | ForEach-Object {
        Add-Line "  - Volume $($_.MountPoint) | Protection: $($_.ProtectionStatus) | Encryption: $($_.VolumeStatus)"
    }
    Add-Line "  -> If protection is On and you don't have the recovery key, insist the seller decrypts it before handover, or you may get locked out after a hardware/account change."
} catch {
    Add-Line "Could not retrieve BitLocker status (needs Admin, or feature not present on this edition)."
}

# -----------------------------------------------------------------------
Add-Section "WINDOWS DEFENDER / ANTIVIRUS STATUS"
try {
    $av = Get-MpComputerStatus
    Add-Line "Real-Time Protection : $($av.RealTimeProtectionEnabled)"
    Add-Line "AV Signature Age     : $($av.AntivirusSignatureAge) day(s) old"
    Add-Line "Last Quick Scan      : $($av.QuickScanEndTime)"
} catch {
    Add-Line "Could not retrieve Defender status (third-party AV may be installed instead)."
}

# -----------------------------------------------------------------------
Add-Section "PENDING REBOOT CHECK"
$pendingReboot = $false
if (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending") { $pendingReboot = $true }
if (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired") { $pendingReboot = $true }
Add-Line "Reboot Pending: $pendingReboot  (a machine stuck mid-update is a sign it hasn't been properly maintained)"

# -----------------------------------------------------------------------
Add-Section "WINDOWS EDITION / REGION (grey-market indicator)"
Add-Line "Edition            : $($os.Caption)"
Add-Line "OS Language        : $($os.OSLanguage)"
Add-Line "Country Code       : $($os.CountryCode)"
Add-Line "  -> Cross-check the country code against where the laptop is being sold; a big mismatch can indicate a grey-import unit without local warranty support."

# -----------------------------------------------------------------------
Add-Section "LENOVO VANTAGE / SUPPORT SOFTWARE"
$vantage = Get-ItemProperty "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*", "HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*" |
    Where-Object { $_.DisplayName -match "Lenovo Vantage|Lenovo System Update|Lenovo Commercial Vantage" }
if ($vantage) {
    Add-Line "Lenovo Vantage detected - you can open it to pull an official hardware scan + warranty status."
    $vantage | ForEach-Object { Add-Line "  - $($_.DisplayName) $($_.DisplayVersion)" }
} else {
    Add-Line "Lenovo Vantage not installed. Recommended: install from Microsoft Store to run Lenovo's own hardware diagnostics and check warranty status."
}

# -----------------------------------------------------------------------
Add-Section "SUMMARY / NEXT STEPS"
Add-Line "1. Review battery health % above - factor into price negotiation."
Add-Line "2. Review disk HealthStatus - should say 'Healthy'."
Add-Line "3. Confirm Windows License Status is 'Licensed'."
Add-Line "4. Manually test: keyboard, screen, ports, camera, speakers, mic, fans."
Add-Line "5. Check Lenovo warranty status at: https://pcsupport.lenovo.com/warranty-lookup"
Add-Line "6. If BitLocker protection is On, get the recovery key from the seller or have them decrypt before you pay."
Add-Line "7. Investigate any Device Manager errors - could mean missing drivers or failing hardware."
Add-Line "8. Once purchased, do a clean Windows reinstall to remove prior owner's data."

# -----------------------------------------------------------------------
$sb.ToString() | Out-File -FilePath $ReportPath -Encoding UTF8
Write-Host "`nDone! Report saved to: $ReportPath" -ForegroundColor Green
Write-Host "Opening report..." -ForegroundColor Green
notepad.exe $ReportPath
