# BootFix

BootFix finds out why a Windows PC does not start and repairs the common causes: missing or damaged
boot files, a broken boot configuration (BCD), a stuck Safe Mode setting, a half-installed update,
and storage driver settings behind stop code 0x7B.

It checks first and changes nothing by itself. Each repair shows the exact commands, makes a backup
where there is something to back up, and runs only after you type a word to approve it. It never
formats or repartitions a disk.

It was written for Windows 10 and 11.

## Where it runs

| Environment | What you get |
| --- | --- |
| Recovery command prompt (WinRE), no PowerShell | A plain command menu: rebuild boot files, remove a Safe Mode setting, undo a half-installed update |
| WinPE stick with PowerShell and .NET | All steps, in a window, or as text when the window cannot load |
| Windows or Safe Mode | All steps in a window. It works on the running Windows only; the update, storage driver and disk check repairs need the recovery environment |

`BootFix.cmd` is the only file to start. It picks the right version.

## How to run it

Copy the whole folder to a USB stick.

**From recovery**

1. Start the PC from Windows install media and press Shift+F10, or open Troubleshoot > Advanced
   options > Command Prompt.
2. Find the letter of the stick. Letters differ from the ones in Windows. Try `dir D:\`, `dir E:\`
   and so on.
3. Run it, for example `E:\BootFix\BootFix.cmd`.

If you start from a USB stick, start it in the same mode as the installed Windows: the UEFI entry for a
GPT disk, the legacy/BIOS entry for an MBR disk. BootFix refuses to rebuild boot files when they do
not match.

**In Windows or Safe Mode**

Double-click `BootFix.cmd` and accept the administrator prompt. If the window does not work, run
`BootFix.cmd --text`.

**BitLocker**

If the Windows drive is locked, unlock it first in the command prompt, then run BootFix again:

    manage-bde -unlock D: -RecoveryPassword <key>

BootFix never asks for the key. After a boot repair Windows may ask for it, so have it at hand.

## Steps

| Step | What it does | Backup |
| --- | --- | --- |
| 1 Diagnose | Checks firmware mode, disk layout, boot files, BCD, start files, pending updates, boot log, storage drivers and disk state. The hidden system partition gets a drive letter for a moment. | Nothing is changed |
| 2 Rebuild boot files | `bcdboot`, and on BIOS PCs `bootsect`, if available | BCD |
| 3 Fix boot flags | Removes a Safe Mode setting. Makes Windows the default when recovery is. | BCD |
| 4 Undo a half-installed update | `dism /RevertPendingActions`. Recovery only. | `pending.xml`, if present |
| 5 Storage drivers | Lets the Windows NVMe and AHCI drivers load at startup. Can add a driver folder. Recovery only. | SYSTEM registry file |
| 6 System files | `sfc /scannow`, and DISM RestoreHealth if you ask for it | None: the tools put back Microsoft's own files |
| 7 Disk check | `chkdsk /f`. Recovery only. | None: it cannot be undone |
| 8 Diagnose again | The same check after the repairs | Nothing is changed |

"Diagnose only" runs step 1. "Boot repair" runs 1, 2, 3 and 8. "Full repair" runs all of them. A step
that finds nothing to do says so and ends.

Reports, logs and backups go to `BootFix\<date-time>` on the Windows drive. If that drive cannot be
written to, they go to the BootFix folder or the temp folder. The command version uses
`BootFix\backup-<number>` on the Windows drive.

### Putting a backup back

- BCD from step 2 or 3: copy `BCD-file-*.bak` over `\EFI\Microsoft\Boot\BCD` (UEFI) or `\Boot\BCD`
  (BIOS) on the system partition. In a running Windows you can use
  `bcdedit /import <path>\BCD-export-*.bak` instead.
- Registry from step 5: from recovery, copy `SYSTEM.bak` over `\Windows\System32\config\SYSTEM`. Do the
  same with the `.LOG1` and `.LOG2` files.

## Limits

- `bcdboot` with a named partition does not add a "Windows Boot Manager" entry to the UEFI firmware. If
  the PC still skips the disk after a repair, choose the disk in the firmware boot menu.
- Rebuilding recreates the start entry of this Windows. Custom settings on it are lost. If automatic
  recovery is missing afterwards, run `reagentc /enable` in Windows.
- A few checks need English tool output. On other languages BootFix says it does not know, or stops.
- A damaged registry file is reported but not repaired.

## Not verified yet

The automated tests use stand-ins for the Windows tools. These have not been tried:

- a run inside real WinRE or WinPE, including whether the window works there
- any real repair, on any machine
- reading real `diskpart`, `bcdedit` or `fsutil` output, which needs administrator rights
- a real BIOS/MBR PC, a real locked BitLocker drive, non-English Windows
- the administrator prompt (UAC), and clicking through the window by hand

Try it on a spare PC or a virtual machine first.

## Tests

They need no administrator rights and change no boot settings, registry or disks. `Test-Cmd.ps1` maps
unused drive letters to temp folders while it runs.

    powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-Core.ps1
    powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test-Cmd.ps1
    powershell -NoProfile -ExecutionPolicy Bypass -File tests\gui\Test-Gui.ps1

## Credit

A rewrite, forked from [eltonaguiar/BOOTFIXPREMIUM_GITHUB](https://github.com/eltonaguiar/BOOTFIXPREMIUM_GITHUB).
The earlier code is in the git history.
