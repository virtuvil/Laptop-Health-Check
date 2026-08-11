# Laptop Health Check (Windows / Lenovo)

A PowerShell script for auditing a **second-hand Windows laptop** (built with Lenovo/ThinkPad in mind, but works on any Windows 10/11 machine) before you buy it. Run it on the seller's machine and get a single readable report covering hardware health, battery wear, security posture, and signs of prior misuse.

## What it checks

- **System overview** — manufacturer, model, serial number, BIOS version/date, OS build
- **CPU / RAM / storage specs** — verify against what the listing claims
- **Disk health** — SMART status via `Get-PhysicalDisk`
- **Battery health** — design capacity vs. full charge capacity (`powercfg /batteryreport`)
- **TPM status** — Windows 11 readiness
- **Secure Boot status**
- **Windows activation/license status**
- **Local user accounts** — check for leftover accounts from a previous owner
- **Windows Update history** — spot an abandoned/unpatched machine
- **Remote-access software scan** — flags TeamViewer, AnyDesk, VNC, etc. if still installed
- **Network adapters** — Wi-Fi / Ethernet / Bluetooth status
- **Camera & audio devices**
- **Device Manager errors** — missing/faulty driver detection
- **Disk free space**
- **BitLocker status** — warns if encryption is on without a recovery key in hand
- **Windows Defender / AV status**
- **Pending reboot check** — signals a poorly maintained machine
- **Windows edition / region** — grey-market import indicator
- **Lenovo Vantage detection** — nudges you to run Lenovo's own diagnostics if installed

The script writes a timestamped `.txt` report to your Desktop and opens it automatically.

## Requirements

- Windows 10 or 11
- PowerShell (built in — no install needed)
- Run as **Administrator** for full results (battery report, disk health, TPM, and BitLocker checks need elevation)

## Usage

1. Copy `Laptop-Health-Check.ps1` onto the laptop you're inspecting (USB drive works fine).
2. Right-click Start → **Windows PowerShell (Admin)** or **Terminal (Admin)**.
3. Allow the script to run for this session only:
   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass -Force
   ```
4. Navigate to the script and run it:
   ```powershell
   cd C:\Path\To\Folder
   .\Laptop-Health-Check.ps1
   ```
5. A report opens automatically in Notepad and is saved to your Desktop as `LaptopHealthReport_<timestamp>.txt`.

## What it can't check

Some things still need eyes and hands on the device — this script can't replace physically testing:

- Hinge tightness / chassis flex / screen wobble
- Dead pixels or screen bleed (use a full-screen color test)
- Physical port function (plug something into each one)
- Fan noise / rattling
- Keyboard key feel and TrackPoint responsiveness
- BIOS lock status (check manually in BIOS setup — F1/F2 on most ThinkPads)

## Disclaimer

This script only reads system information — it makes no changes to the machine. Always review a script before running it on hardware you don't yet own, and only run it with the seller's knowledge/permission.

## License

MIT — use, modify, and share freely.
