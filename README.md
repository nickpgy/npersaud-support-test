# NPersaud Support Menu Test

Standalone PowerShell test for 64-bit Intel and AMD Windows. Built by NPersaud Tech Solutions. WhatsApp +592 635 5133.

## Test on Windows

Paste this in Windows PowerShell to run the v0.2.0 test build:

```powershell
irm 'https://raw.githubusercontent.com/nickpgy/npersaud-support-test/v0.2.0/support.ps1' | iex
```

Press a menu number to select it immediately. On the main screen, **1** opens portable RustDesk and **0** exits. On a submenu, **0** returns to the previous screen.

RustDesk checks the official latest stable release and verifies its SHA-256 before opening in portable mode. Use RustDesk's own controls if a session needs elevation.

## Status

Test build. Menu navigation without Enter and the RustDesk download and hash have been checked. Windows launch and RustDesk's Ready status still need a local Windows test.
