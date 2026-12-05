# NPersaud Support Menu Test

Standalone PowerShell test for 64-bit Intel and AMD Windows. Built by NPersaud Tech Solutions. WhatsApp +592 635 5133.

## Test on Windows

Paste this in Windows PowerShell to run the v0.2.0 test build:

```powershell
irm 'https://raw.githubusercontent.com/nickpgy/npersaud-support-test/v0.2.0/support.ps1' | iex
```

Press a menu number to select it immediately. On the main screen, **1** opens portable RustDesk and **0** exits. On a submenu, **0** returns to the previous screen.

For testing, press **9** on the main screen to open the unlisted beta menu. It contains alternate support tools, WinUtil, Tailcat, and installed RustDesk service recovery. The key is a menu shortcut, so anyone with the script can use it.

- **RustDesk** checks the official latest stable release and verifies its SHA-256. It opens in portable mode without requesting startup elevation. Use RustDesk's own controls if a session needs elevation.
- **AnyDesk** and **TeamViewer QuickSupport** open official portable downloads after verifying their Windows publisher signatures.
- **Microsoft Quick Assist** opens the installed Windows app or its Microsoft Store page.
- **WinUtil** opens in a separate administrator PowerShell after Windows approval.
- **Tailcat** requires Remote Desktop to be enabled on the Windows host. Keep the host window open and share the generated Desktop `client.bat` privately. The invitation and tunnel expire after an hour. If Defender blocks the file, check Windows Security's Protection History and submit the exact detection and file for [Microsoft review](https://www.microsoft.com/en-us/wdsi/filesubmission).

## Status

Test build. Menu navigation without Enter and the RustDesk download and hash have been checked. Windows application launch, RustDesk’s Ready status, WinUtil elevation, scheduled deletion, and RDP login need a local Windows test.
