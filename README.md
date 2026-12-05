# NPersaud Support Menu Test

Standalone PowerShell test for 64-bit Intel and AMD Windows. Built by NPersaud Tech Solutions. Support on WhatsApp at +592 635 5133.

## Test on Windows

Download `support.ps1` from the [v0.1.0 test release](https://github.com/nickpgy/npersaud-support-test/releases/tag/v0.1.0). Open Windows PowerShell in the download folder and run:

```powershell
Get-Content -Raw .\support.ps1 | iex
```

The menu has three options:

1. **Set up remote support** downloads and verifies portable RustDesk, requests Windows approval, and displays its ID when available. Approve the incoming connection in RustDesk.
2. **Microsoft Activation** shows the official Chris Titus Tech WinUtil command and opens its documentation. Windows and Office activation still use a valid Microsoft license.
3. **Start a one-hour Tailcat Remote Desktop session** requires Remote Desktop to be enabled on the Windows host. Keep the host window open and share the generated Desktop `client.bat` privately. Use the local Remote Desktop address printed in the client window to connect. Remote Desktop requires an authorized Windows login.

The Tailcat session expires after one hour. A copied invitation expires with the host session and removes itself if opened after expiry.

## Status

Test build. The PowerShell menu, Linux Tailcat forwarding and three-device roster have been checked. Windows batch launch, scheduled deletion, actual RDP login and cross-network behavior still need a Windows test.
