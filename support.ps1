# NPersaud Tech Solutions | Windows x64 support menu
& {
    $ErrorActionPreference = 'Stop'

    function Write-SupportBatch {
        param([string]$Path, [ValidateSet('Host','Client')][string]$Role, [long]$Expires,
              [string]$Address = '', [int]$RosterPort = 0)

        $names = @('Write-SupportBatch', 'Start-SupportFileExpiry', 'Get-SupportIdentity',
            'Remove-StaleSupportPeers', 'Read-SupportMessage', 'Write-SupportMessage',
            'Get-SupportRoster', 'Get-PortableTailcat', 'Wait-TailcatOutput',
            'Invoke-SupportHost', 'Invoke-SupportClient', 'Invoke-TailcatSupport')
        $definitions = foreach ($name in $names) {
            "function $name {`r`n$((Get-Item "Function:\$name").Definition)`r`n}"
        }
        # The host address is parsed from Tailcat's logs. Reject shell metacharacters.
        if ($Address -and $Address -notmatch '^tc[A-Za-z0-9_-]+$') { throw 'Invalid Tailcat invitation address.' }
        $header = @'
@echo off
setlocal
set "NPERSAUD_SUPPORT_BATCH=%~f0"
powershell.exe -NoLogo -NoProfile -Command "$p=[regex]::new('(?m)^:NPERSAUD_PAYLOAD\r?\n').Split([IO.File]::ReadAllText($env:NPERSAUD_SUPPORT_BATCH),2); & ([scriptblock]::Create($p[1]))"
exit /b %errorlevel%
:NPERSAUD_PAYLOAD
'@
        $call = "Invoke-TailcatSupport -Role '$Role' -Expires $Expires -Address '$Address' -RosterPort $RosterPort"
        $body = (($header + "`r`n" + ($definitions -join "`r`n") + "`r`n" + $call + "`r`n") -replace '\r?\n', "`r`n")

        $stream = [IO.File]::Open($Path, [IO.FileMode]::CreateNew)
        try {
            $data = [Text.Encoding]::ASCII.GetBytes($body)
            $stream.Write($data, 0, $data.Length)
        } finally {
            $stream.Dispose()
        }
    }

    function Start-SupportFileExpiry {
        param([string]$Path, [long]$Expires)
        $escapedPath = $Path.Replace("'", "''")
        $hash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
        $taskName = 'NPersaudSupportExpiry-' + [guid]::NewGuid()
        # Check the hash before deleting so a later file with the same name is preserved.
        $cleanup = @"
`$path = '$escapedPath'
while (([DateTimeOffset]::UtcNow.ToUnixTimeSeconds()) -lt $Expires) { Start-Sleep -Seconds 1 }
for (`$i = 0; `$i -lt 15; `$i++) {
    if ((Get-FileHash -LiteralPath `$path -Algorithm SHA256 -ErrorAction SilentlyContinue).Hash -ne '$hash') { break }
    Remove-Item -LiteralPath `$path -Force -ErrorAction SilentlyContinue
    if (!(Test-Path -LiteralPath `$path)) { break }
    Start-Sleep -Seconds 1
}
Unregister-ScheduledTask -TaskName '$taskName' -Confirm:`$false -ErrorAction SilentlyContinue
"@
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($cleanup))
        try {
            $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoLogo -NoProfile -NonInteractive -WindowStyle Hidden -EncodedCommand $encoded"
            $trigger = New-ScheduledTaskTrigger -Once -At ([DateTimeOffset]::FromUnixTimeSeconds($Expires).LocalDateTime)
            $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
            $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
            $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
            $null = Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Principal $principal
        } catch {
            Start-Process powershell.exe -WindowStyle Hidden -ArgumentList '-NoLogo','-NoProfile','-NonInteractive','-EncodedCommand',$encoded
        }
    }

    function Get-SupportIdentity {
        $address = Get-NetIPConfiguration |
            Where-Object { $_.IPv4DefaultGateway -and $_.IPv4Address } |
            ForEach-Object { $_.IPv4Address.IPAddress } | Select-Object -First 1
        @{ Id = [guid]::NewGuid().ToString('N'); Device = [Environment]::MachineName; IP = [string]$address }
    }

    function Remove-StaleSupportPeers {
        param([hashtable]$Peers, [DateTimeOffset]$Now)
        foreach ($key in @($Peers.Keys)) {
            if (($Now - $Peers[$key].Seen).TotalSeconds -gt 15) { $Peers.Remove($key) }
        }
    }

    function Read-SupportMessage {
        param([IO.Stream]$Stream, [int]$Limit)
        $bytes = New-Object 'System.Collections.Generic.List[byte]'
        for ($i = 0; $i -lt $Limit; $i++) {
            $next = $Stream.ReadByte()
            if ($next -eq 10) { return [Text.Encoding]::UTF8.GetString($bytes.ToArray()) | ConvertFrom-Json }
            if ($next -eq -1) { throw 'The other device closed the connection.' }
            $bytes.Add([byte]$next)
        }
        throw 'Invalid device roster message.'
    }

    function Write-SupportMessage {
        param([IO.Stream]$Stream, $Message)
        $bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Message -Compress -Depth 4) + "`n")
        $Stream.Write($bytes, 0, $bytes.Length)
    }

    function Get-SupportRoster {
        param($Identity, [hashtable]$Peers)
        $rows = @([pscustomobject]@{ Device = $Identity.Device; IP = $Identity.IP; Role = 'Host' })
        foreach ($peer in ($Peers.Values | Sort-Object Device)) {
            $rows += [pscustomobject]@{ Device = $peer.Device; IP = $peer.IP; Role = 'Client' }
        }
        $rows
    }

    function Get-PortableTailcat {
        param([string]$Directory)
        $url = 'https://github.com/tailscale/tailcat/releases/download/v0.8.0/tailcat_0.8.0_windows_amd64.zip'
        $hash = '55d8c33f474fb2ecac31bc433ab9d713844e2bf80605737b1de9448ada747243'
        $archive = Join-Path $Directory 'tailcat.zip'
        Write-Host 'Downloading portable Tailcat...'
        Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $archive -TimeoutSec 90
        if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $hash) { throw 'Tailcat checksum mismatch.' }
        Expand-Archive -LiteralPath $archive -DestinationPath $Directory
        $binary = Get-ChildItem -LiteralPath $Directory -Filter 'tailcat.exe' -File -Recurse | Select-Object -First 1
        if (!$binary) { throw 'Tailcat was unavailable after extraction. Check Windows Security > Protection history for a blocked or quarantined file.' }
        $binary.FullName
    }

    function Wait-TailcatOutput {
        param($Child, [string]$Log, [string]$Pattern, [int]$Count = 1)
        $until = [DateTimeOffset]::UtcNow.AddSeconds(30)
        do {
            $logText = Get-Content -LiteralPath $Log -Raw -ErrorAction SilentlyContinue
            if ($logText) {
                $matchList = [regex]::Matches($logText, $Pattern)
                if ($matchList.Count -ge $Count) { return $matchList }
            }
            if ($Child.HasExited) { throw 'Tailcat stopped before its connection was ready.' }
            Start-Sleep -Milliseconds 250
        } while ([DateTimeOffset]::UtcNow -lt $until)
        throw 'Tailcat did not become ready within 30 seconds.'
    }

    function Invoke-SupportHost {
        param([string]$Binary, [string]$Directory, [long]$Expires, $Identity,
              [string]$Desktop = [Environment]::GetFolderPath([Environment+SpecialFolder]::DesktopDirectory))
        $invitation = Join-Path $desktop 'client.bat'
        if (Test-Path -LiteralPath $invitation) { throw "A client.bat file already exists on the Desktop. Move it and try again." }

        # The user must already have Windows Remote Desktop enabled.
        $probe = New-Object Net.Sockets.TcpClient
        try { $probe.Connect([Net.IPAddress]::Loopback, 3389) }
        catch { throw 'Windows Remote Desktop must be enabled before starting this session.' }
        finally { $probe.Dispose() }

        $listener = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback),0
        $child = $null
        $invitationHash = $null
        try {
            $listener.Start()
            $port = $listener.LocalEndpoint.Port
            $log = Join-Path $Directory 'host.log'
            $child = Start-Process -FilePath $Binary -ArgumentList 'serve','--key=new',"3389,$port" -NoNewWindow -PassThru -RedirectStandardError $log
            $connection = @(Wait-TailcatOutput $child $log 'address:\s*(tc[A-Za-z0-9_-]{25,})')[0].Groups[1].Value
            Write-SupportBatch $invitation 'Client' $Expires $connection $port
            $invitationHash = (Get-FileHash -LiteralPath $invitation -Algorithm SHA256).Hash
            Start-SupportFileExpiry $invitation $Expires
            Write-Host "Invitation saved to $invitation"
            Write-Host 'Send client.bat privately to the people joining. Press Ctrl+C here to stop sharing.'
            $peers = @{}
            $lastRoster = ''
            while (!$child.HasExited -and [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() -lt $Expires) {
                Remove-StaleSupportPeers $peers ([DateTimeOffset]::UtcNow)
                if ($listener.Pending()) {
                    $socket = $listener.AcceptTcpClient()
                    try {
                        $socket.ReceiveTimeout = 1500
                        $socket.SendTimeout = 1500
                        $stream = $socket.GetStream()
                        $peer = Read-SupportMessage $stream 1024
                        $ip = $null
                        if ($peer.Id -cmatch '^[a-f0-9]{32}$' -and $peer.Device -match '^[a-zA-Z0-9_.-]{1,63}$') {
                            $reportedIP = if ([Net.IPAddress]::TryParse([string]$peer.IP, [ref]$ip)) { $ip.ToString() } else { '' }
                            $peers[[string]$peer.Id] = @{ Device = [string]$peer.Device; IP = $reportedIP; Seen = [DateTimeOffset]::UtcNow }
                            Write-SupportMessage $stream @(Get-SupportRoster $Identity $peers)
                        }
                    } catch {
                        # A failed heartbeat expires naturally from the roster.
                    } finally { $socket.Dispose() }
                }
                $view = Get-SupportRoster $Identity $peers | Format-Table Device, IP, Role -AutoSize | Out-String
                if ($view -ne $lastRoster) {
                    Write-Host $view
                    $lastRoster = $view
                }
                Start-Sleep -Milliseconds 250
            }
        } finally {
            $listener.Stop()
            if ($child -and !$child.HasExited) { Stop-Process -Id $child.Id -ErrorAction SilentlyContinue }
            if ($invitationHash -and (Get-FileHash -LiteralPath $invitation -ErrorAction SilentlyContinue).Hash -eq $invitationHash) {
                Remove-Item -LiteralPath $invitation -Force -ErrorAction SilentlyContinue
            }
        }
    }

    function Invoke-SupportClient {
        param([string]$Binary, [string]$Directory, [long]$Expires, $Identity, [string]$Address, [int]$RosterPort)
        $log = Join-Path $Directory 'client.log'
        $child = Start-Process -FilePath $Binary -ArgumentList 'forward',$Address,'0:3389',"0:${RosterPort}" -NoNewWindow -PassThru -RedirectStandardError $log
        try {
            $mappings = @(Wait-TailcatOutput $child $log 'forwarding 127\.0\.0\.1:(\d+) -> remote localhost:(\d+)' 2)
            $portMap = @{}
            foreach ($mapping in $mappings) { $portMap[$mapping.Groups[2].Value] = [int]$mapping.Groups[1].Value }
            Write-Host "Remote Desktop address: 127.0.0.1:$($portMap['3389'])"
            Write-Host 'Keep this window open while using Remote Desktop. Waiting for the host...'
            $lastRoster = ''
            $lastContact = [DateTimeOffset]::UtcNow
            while (!$child.HasExited -and [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() -lt $Expires) {
                $socket = New-Object Net.Sockets.TcpClient
                try {
                    $socket.Connect([Net.IPAddress]::Loopback, $portMap[[string]$RosterPort])
                    $socket.ReceiveTimeout = 3500
                    $socket.SendTimeout = 1500
                    $stream = $socket.GetStream()
                    Write-SupportMessage $stream $Identity
                    $roster = Read-SupportMessage $stream 16384
                    $lastContact = [DateTimeOffset]::UtcNow
                    $view = $roster | Format-Table Device, IP, Role -AutoSize | Out-String
                    if ($view -ne $lastRoster) {
                        Write-Host $view
                        $lastRoster = $view
                    }
                } catch {
                    if (([DateTimeOffset]::UtcNow - $lastContact).TotalSeconds -ge 30) {
                        throw 'The host is unavailable. Make sure the host window is still open.'
                    }
                } finally { $socket.Dispose() }
                Start-Sleep -Seconds 3
            }
        } finally {
            if (!$child.HasExited) { Stop-Process -Id $child.Id -ErrorAction SilentlyContinue }
        }
    }

    function Invoke-TailcatSupport {
        param([string]$Role, [long]$Expires, [string]$Address, [int]$RosterPort)
        $ErrorActionPreference = 'Stop'
        $batchPath = $env:NPERSAUD_SUPPORT_BATCH
        if ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() -ge $Expires) {
            Write-Host 'This support invitation has expired.'
            if ($batchPath) { Remove-Item -LiteralPath $batchPath -Force -ErrorAction SilentlyContinue }
            return
        }
        $directory = Join-Path ([IO.Path]::GetTempPath()) ('NPersaud-Tailcat-' + [guid]::NewGuid())
        try {
            if ($Role -eq 'Client' -and $batchPath) { Start-SupportFileExpiry $batchPath $Expires }
            [void][IO.Directory]::CreateDirectory($directory)
            $binary = Get-PortableTailcat $directory
            if ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() -ge $Expires) { throw 'This support invitation has expired.' }
            $identity = Get-SupportIdentity
            if ($Role -eq 'Host') {
                Invoke-SupportHost $binary $directory $Expires $identity
            } else {
                Invoke-SupportClient $binary $directory $Expires $identity $Address $RosterPort
            }
            Write-Host 'Support session ended.'
        } catch {
            Write-Host $_.Exception.Message
            [void](Read-Host 'Press Enter to close')
        } finally {
            Remove-Item -LiteralPath $directory -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    function Get-RustDeskAsset {
        $fallback = @{
            Version = '1.5.3'
            Url = 'https://github.com/rustdesk/rustdesk/releases/download/1.5.3/rustdesk-1.5.3-x86_64.exe'
            Sha256 = '523ba0efbf62a21739961b62c7daaffb44d3da86139c546b364fd4e1333ed249'
        }
        try {
            $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/rustdesk/rustdesk/releases/latest' -UseBasicParsing -TimeoutSec 15 -Headers @{
                'User-Agent' = 'NPersaud-Tech-Solutions-Support'
                'Accept' = 'application/vnd.github+json'
            }
            $version = [string]$release.tag_name
            if ($release.prerelease -or $version -notmatch '^v?[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Expected a stable release.' }
            $fileName = "rustdesk-$($version.TrimStart('v'))-x86_64.exe"
            $url = "https://github.com/rustdesk/rustdesk/releases/download/$version/$fileName"
            $asset = $release.assets | Where-Object { $_.name -ceq $fileName -and $_.browser_download_url -ceq $url } | Select-Object -First 1
            if ($asset.digest -notmatch '^sha256:([0-9a-f]{64})$') { throw 'No official checksum for the release.' }
            @{ Version = $version; Url = $url; Sha256 = $Matches[1] }
        } catch {
            Write-Host "Live version check unavailable. Using verified RustDesk $($fallback.Version)."
            $fallback
        }
    }

    function Open-SupportedApp {
        param([ValidateSet('RustDesk','AnyDesk','QuickAssist','TeamViewer')][string]$Name)

        if ($Name -eq 'QuickAssist') {
            $quickAssist = Get-StartApps | Where-Object { $_.AppID -like 'MicrosoftCorporationII.QuickAssist_*!*' } | Select-Object -First 1
            if ($quickAssist) {
                Start-Process -FilePath 'explorer.exe' -ArgumentList ('shell:AppsFolder\' + $quickAssist.AppID)
            } else {
                Write-Host 'Opening the Microsoft Store page for Quick Assist.'
                Start-Process 'https://apps.microsoft.com/detail/9p7bp5vnwkx5'
            }
            return
        }

        $publisher = $null
        $asset = $null
        switch ($Name) {
            'RustDesk' {
                $asset = Get-RustDeskAsset
                $url = $asset.Url
                $fileName = 'RustDesk.exe'
                Write-Host "Downloading RustDesk $($asset.Version)..."
            }
            'AnyDesk' {
                $url = 'https://download.anydesk.com/AnyDesk.exe'
                $publisher = 'AnyDesk Software GmbH'
                $fileName = 'AnyDesk.exe'
                Write-Host 'Downloading portable AnyDesk...'
            }
            'TeamViewer' {
                $url = 'https://download.teamviewer.com/download/TeamViewerQS_x64.exe'
                $publisher = 'TeamViewer Germany GmbH'
                $fileName = 'TeamViewerQS.exe'
                Write-Host 'Downloading TeamViewer QuickSupport...'
            }
        }

        $directory = Join-Path ([IO.Path]::GetTempPath()) ("NPersaud-Support-$([guid]::NewGuid())")
        [void][IO.Directory]::CreateDirectory($directory)
        $file = Join-Path $directory $fileName
        try {
            Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $file -TimeoutSec 180
            if ($asset) {
                if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $asset.Sha256) {
                    throw 'The RustDesk download did not match its official SHA-256 checksum.'
                }
            } else {
                $signature = Get-AuthenticodeSignature -LiteralPath $file
                if ($signature.Status -ne 'Valid' -or !$signature.SignerCertificate -or
                    $signature.SignerCertificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false) -ne $publisher) {
                    throw "Windows could not verify the download signature for $publisher."
                }
            }
            Start-Process -FilePath $file
        } catch {
            Remove-Item -LiteralPath $directory -Recurse -Force -ErrorAction SilentlyContinue
            throw
        }
    }

    function Open-WinUtil {
        # A separate elevated window keeps the support menu in its original console.
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList '-NoLogo -NoProfile -NoExit -Command "irm ''https://christitus.com/win'' | iex"'
    }

    function Open-RustDeskServiceRecovery {
        $service = Get-Service -Name 'RustDesk' -ErrorAction SilentlyContinue
        if (!$service) { throw 'No installed RustDesk service was found. Open RustDesk from the main menu.' }
        $command = "Restart-Service -Name 'RustDesk' -ErrorAction Stop; Get-Service -Name 'RustDesk'"
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList "-NoLogo -NoProfile -NoExit -Command `"$command`""
    }

    function Start-TailcatDesktopSession {
        if ($env:OS -ne 'Windows_NT') { throw 'Run this option from Windows PowerShell.' }
        $desktop = [Environment]::GetFolderPath([Environment+SpecialFolder]::DesktopDirectory)
        if (!$desktop -or !(Test-Path -LiteralPath $desktop -PathType Container)) {
            throw 'Windows could not find your Desktop folder.'
        }
        $hostBatch = Join-Path $desktop 'host.bat'
        if ((Test-Path -LiteralPath $hostBatch) -or (Test-Path -LiteralPath (Join-Path $desktop 'client.bat'))) {
            throw 'host.bat or client.bat already exists on your Desktop. Move it before starting another session.'
        }
        $deadline = [DateTimeOffset]::UtcNow.AddHours(1).ToUnixTimeSeconds()
        Write-SupportBatch $hostBatch 'Host' $deadline
        Start-SupportFileExpiry $hostBatch $deadline
        Write-Host 'If Windows Security blocks Tailcat, check Protection History.'
        Start-Process -FilePath $hostBatch
    }

    function Read-SupportKey {
        try {
            return $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown').Character
        } catch {
            return [Console]::ReadKey($true).KeyChar
        }
    }

    function Invoke-SupportMenu {
        param([scriptblock]$ReadKey = { Read-SupportKey })
        $page = 'Main'
        $message = ''
        do {
            Clear-Host
            Write-Host 'NPersaud Tech Solutions | Support'
            Write-Host 'WhatsApp +592 635 5133'
            Write-Host ''
            switch ($page) {
                'Main' {
                    Write-Host '  1. Open RustDesk'
                    Write-Host '  0. Exit'
                }
                'Beta' {
                    Write-Host '  1. Remote support tools'
                    Write-Host '  2. Microsoft Activation (Chris Titus Tech WinUtil)'
                    Write-Host '  3. Tailcat Remote Desktop (beta)'
                    Write-Host '  4. Restart installed RustDesk service'
                    Write-Host '  0. Back'
                }
                'Tools' {
                    Write-Host '  1. RustDesk'
                    Write-Host '  2. AnyDesk'
                    Write-Host '  3. Microsoft Quick Assist'
                    Write-Host '  4. TeamViewer QuickSupport'
                    Write-Host '  0. Back'
                }
            }
            if ($message) { Write-Host "`n$message" }
            Write-Host "`nPress a number to select."
            $key = [string](& $ReadKey)
            $message = ''
            try {
                switch ("$page/$key") {
                    'Main/0' { return }
                    'Main/1' { Open-SupportedApp 'RustDesk'; $message = 'Opened RustDesk.' }
                    'Main/9' { $page = 'Beta' }
                    'Beta/0' { $page = 'Main' }
                    'Beta/1' { $page = 'Tools' }
                    'Beta/2' { Open-WinUtil; $message = 'Opened WinUtil in a separate window.' }
                    'Beta/3' { Start-TailcatDesktopSession; $message = 'Check the Tailcat host window.' }
                    'Beta/4' { Open-RustDeskServiceRecovery; $message = 'Check the RustDesk recovery window.' }
                    'Tools/0' { $page = 'Beta' }
                    'Tools/1' { Open-SupportedApp 'RustDesk'; $message = 'Opened RustDesk.' }
                    'Tools/2' { Open-SupportedApp 'AnyDesk'; $message = 'Opened AnyDesk.' }
                    'Tools/3' { Open-SupportedApp 'QuickAssist'; $message = 'Check the Quick Assist window or Microsoft Store page.' }
                    'Tools/4' { Open-SupportedApp 'TeamViewer'; $message = 'Opened TeamViewer QuickSupport.' }
                }
            } catch {
                $message = $_.Exception.Message
            }
        } while ($true)
    }

    Invoke-SupportMenu
}
