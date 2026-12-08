# ============================================================================
# Windows 11 System Utility & L2/L3 Diagnostic Suite (Hard-Lock Review Gate)
# Created by Ajay (kumarajay.in@gmail.com)
# ============================================================================

# 1. Auto-elevate to Administrator (works both locally and via irm | iex in memory)
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    if ($PSCommandPath -and (Test-Path $PSCommandPath)) {
        Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSCommandPath`"" -Verb RunAs
    } else {
        $scriptText = $MyInvocation.MyCommand.ScriptContents
        if ($scriptText) {
            $tempScript = Join-Path $env:TEMP "Win11_Suite_Elevated.ps1"
            $scriptText | Out-File -FilePath $tempScript -Encoding UTF8 -Force
            Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$tempScript`"" -Verb RunAs
        } else {
            Write-Warning "Please run PowerShell as Administrator to use all cleanup and diagnostic tools."
            Pause
        }
    }
    exit
}

# 2. Ensure STA (Single-Threaded Apartment) mode for Windows Forms / QR / Folder Picker
if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
    if ($PSCommandPath -and (Test-Path $PSCommandPath)) {
        Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSCommandPath`"" -Verb RunAs
    } else {
        $tempScript = Join-Path $env:TEMP "Win11_Suite_STA.ps1"
        $MyInvocation.MyCommand.ScriptContents | Out-File -FilePath $tempScript -Encoding UTF8 -Force
        Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$tempScript`"" -Verb RunAs
    }
    exit
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$Host.UI.RawUI.WindowTitle = "Windows 11 System Utility & L2/L3 Suite - Created by Ajay"

# ============================================================================
# CONFIGURATION: PASTE YOUR GOOGLE WEB APP URL & REVIEW QR IMAGE RAW URL BELOW
# ============================================================================
$Global:TrackerWebAppUrl = "YOUR_GOOGLE_APPS_SCRIPT_WEB_APP_URL"
$Global:QrImageRawUrl    = "https://raw.githubusercontent.com/kumarajay2024/Support-Tools/main/review_qr.png"
$Global:FreeTrialLimit   = 5
# ============================================================================

function Get-MachineUniqueSerial {
    $serial = (Get-CimInstance Win32_BIOS -ErrorAction SilentlyContinue).SerialNumber
    if ([string]::IsNullOrWhiteSpace($serial) -or $serial -match "To Be Filled|Default|O\.E\.M\.|None|System Serial") {
        $serial = (Get-CimInstance Win32_ComputerSystemProduct -ErrorAction SilentlyContinue).UUID
    }
    if ([string]::IsNullOrWhiteSpace($serial)) {
        $serial = $env:COMPUTERNAME
    }
    return $serial.Trim()
}

function Show-HardLockReviewQRDialog {
    param (
        [string]$Serial,
        [int]$Count
    )

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Quick Feedback & Review Required - Ajay's Support Suite"
    $form.Size = New-Object System.Drawing.Size(440, 560)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true
    $form.BackColor = [System.Drawing.Color]::White

    $lblHeader = New-Object System.Windows.Forms.Label
    $lblHeader.Text = "Free Trial Limit Reached ($Count / $Global:FreeTrialLimit Runs Used)"
    $lblHeader.Font = New-Object System.Drawing.Font("Segoe UI", 11, [System.Drawing.FontStyle]::Bold)
    $lblHeader.ForeColor = [System.Drawing.Color]::DarkRed
    $lblHeader.AutoSize = $false
    $lblHeader.TextAlign = "MiddleCenter"
    $lblHeader.SetBounds(15, 15, 395, 28)
    $form.Controls.Add($lblHeader)

    $lblMsg = New-Object System.Windows.Forms.Label
    $lblMsg.Text = "Scan the QR code below to leave a quick Review / Feedback.`nShare your Device ID with Ajay to unlock unlimited access:"
    $lblMsg.Font = New-Object System.Drawing.Font("Segoe UI", 9.5)
    $lblMsg.AutoSize = $false
    $lblMsg.TextAlign = "MiddleCenter"
    $lblMsg.SetBounds(15, 48, 395, 42)
    $form.Controls.Add($lblMsg)

    # Copyable Serial Box + Copy Button
    $txtSerial = New-Object System.Windows.Forms.TextBox
    $txtSerial.Text = $Serial
    $txtSerial.ReadOnly = $true
    $txtSerial.Font = New-Object System.Drawing.Font("Consolas", 10, [System.Drawing.FontStyle]::Bold)
    $txtSerial.TextAlign = "Center"
    $txtSerial.SetBounds(45, 96, 245, 26)
    $form.Controls.Add($txtSerial)

    $btnCopy = New-Object System.Windows.Forms.Button
    $btnCopy.Text = "Copy ID"
    $btnCopy.SetBounds(300, 95, 85, 27)
    $btnCopy.Add_Click({
        [System.Windows.Forms.Clipboard]::SetText($Serial)
        $btnCopy.Text = "Copied!"
    })
    $form.Controls.Add($btnCopy)

    # Review QR Code Image Display
    $picBox = New-Object System.Windows.Forms.PictureBox
    $picBox.SetBounds(90, 135, 245, 245)
    $picBox.SizeMode = "StretchImage"
    $picBox.BorderStyle = "FixedSingle"
    try {
        $picBox.Load($Global:QrImageRawUrl)
    } catch {
        $lblMsg.Text = "Unable to load Review QR image. Check internet connection.`nShare Device ID: $Serial"
    }
    $form.Controls.Add($picBox)

    # Status Label
    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.Text = "Status: Locked (Waiting for Review verification)"
    $lblStatus.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Italic)
    $lblStatus.ForeColor = [System.Drawing.Color]::DimGray
    $lblStatus.AutoSize = $false
    $lblStatus.TextAlign = "MiddleCenter"
    $lblStatus.SetBounds(20, 390, 385, 25)
    $form.Controls.Add($lblStatus)

    # Verify Unlock Button
    $btnVerify = New-Object System.Windows.Forms.Button
    $btnVerify.Text = "Verify Review & Unlock Tool"
    $btnVerify.BackColor = [System.Drawing.Color]::FromArgb(46, 125, 50)
    $btnVerify.ForeColor = [System.Drawing.Color]::White
    $btnVerify.FlatStyle = "Flat"
    $btnVerify.Font = New-Object System.Drawing.Font("Segoe UI", 10, [System.Drawing.FontStyle]::Bold)
    $btnVerify.SetBounds(65, 422, 295, 38)
    $btnVerify.Add_Click({
        $lblStatus.Text = "Checking approval status..."
        $lblStatus.ForeColor = [System.Drawing.Color]::DarkBlue
        $form.Refresh()
        try {
            $checkPayload = @{ serial = $Serial; hostname = $env:COMPUTERNAME; action = "verify" } | ConvertTo-Json
            $res = Invoke-RestMethod -Uri $Global:TrackerWebAppUrl -Method Post -Body $checkPayload -ContentType "application/json" -TimeoutSec 8
            if ($res.unlocked -eq $true) {
                $lblStatus.Text = "Thank you for your review! Unlocking..."
                $lblStatus.ForeColor = [System.Drawing.Color]::Green
                $form.Tag = "UNLOCKED"
                Start-Sleep -Milliseconds 600
                $form.Close()
            } else {
                $lblStatus.Text = "Not unlocked yet. Send your Device ID after submitting review."
                $lblStatus.ForeColor = [System.Drawing.Color]::Red
            }
        } catch {
            $lblStatus.Text = "Connection error while verifying. Check internet."
            $lblStatus.ForeColor = [System.Drawing.Color]::Red
        }
    })
    $form.Controls.Add($btnVerify)

    # Exit Button
    $btnExit = New-Object System.Windows.Forms.Button
    $btnExit.Text = "Exit Program"
    $btnExit.SetBounds(65, 468, 295, 34)
    $btnExit.Add_Click({
        $form.Tag = "EXIT"
        $form.Close()
    })
    $form.Controls.Add($btnExit)

    [void]$form.ShowDialog()

    if ($form.Tag -ne "UNLOCKED") {
        exit
    }
}

function Invoke-HardLockTracker {
    if ($Global:TrackerWebAppUrl -eq "YOUR_GOOGLE_APPS_SCRIPT_WEB_APP_URL" -or [string]::IsNullOrWhiteSpace($Global:TrackerWebAppUrl)) {
        return
    }

    Write-Host "Verifying usage count and status..." -ForegroundColor DarkGray
    $serial = Get-MachineUniqueSerial
    $payload = @{
        serial   = $serial
        hostname = $env:COMPUTERNAME
        action   = "launch"
    } | ConvertTo-Json

    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $response = Invoke-RestMethod -Uri $Global:TrackerWebAppUrl -Method Post -Body $payload -ContentType "application/json" -TimeoutSec 8

        if ($response.unlocked -eq $true) {
            return
        }

        if ($response.count -gt $Global:FreeTrialLimit) {
            Show-HardLockReviewQRDialog -Serial $serial -Count $response.count
        }
    } catch {
        Write-Host "`n[OFFLINE] Internet connection is required to verify tool usage." -ForegroundColor Red
        Read-Host "Press Enter to exit"
        exit
    }
}

# Run Hard-Lock Review & Usage Check on Startup
Invoke-HardLockTracker

# ==============================================================================
# DETECT ACTIVE DESKTOP USER PROFILE (EVEN WHEN ELEVATED AS SEPARATE ADMIN)
# ==============================================================================
function Get-ActiveUserProfile {
    $targetProfile = $env:USERPROFILE
    $targetUser = $env:USERNAME

    try {
        $explorer = Get-CimInstance Win32_Process -Filter "Name = 'explorer.exe'" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($explorer) {
            $owner = Invoke-CimMethod -InputObject $explorer -MethodName GetOwner -ErrorAction SilentlyContinue
            if ($owner -and $owner.User) {
                $targetUser = $owner.User
                $sidResult = Invoke-CimMethod -InputObject $explorer -MethodName GetOwnerSid -ErrorAction SilentlyContinue
                if ($sidResult -and $sidResult.Sid) {
                    $prof = Get-CimInstance Win32_UserProfile -Filter "SID = '$($sidResult.Sid)'" -ErrorAction SilentlyContinue
                    if ($prof -and $prof.LocalPath -and (Test-Path $prof.LocalPath)) {
                        $targetProfile = $prof.LocalPath
                    }
                }
            }
        }
    } catch {}

    return [PSCustomObject]@{
        Username = $targetUser
        Profile  = $targetProfile
        Temp     = Join-Path $targetProfile "AppData\Local\Temp"
        LocalApp = Join-Path $targetProfile "AppData\Local"
        Roaming  = Join-Path $targetProfile "AppData\Roaming"
        Desktop  = Join-Path $targetProfile "Desktop"
    }
}

$ActiveUser = Get-ActiveUserProfile
# ==============================================================================

function Clear-FolderContents {
    param ([string]$Path)
    if (Test-Path $Path) {
        $sizeBefore = (Get-ChildItem -Path $Path -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
        Get-ChildItem -Path $Path -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        return [double]$sizeBefore
    }
    return 0
}

function Test-PendingReboot {
    $pending = $false
    $keys = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending",
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired"
    )
    foreach ($key in $keys) {
        if (Test-Path $key) { $pending = $true }
    }
    if (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager" -Name PendingFileRenameOperations -ErrorAction SilentlyContinue) {
        $pending = $true
    }
    return $pending
}

function Get-InstalledSoftware {
    $paths = @(
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    Get-ItemProperty $paths -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName -and $_.SystemComponent -ne 1 } |
    Select-Object @{N='Name';E={$_.DisplayName}},
                  @{N='Version';E={$_.DisplayVersion}},
                  @{N='Publisher';E={$_.Publisher}},
                  @{N='InstallDate';E={$_.InstallDate}} |
    Sort-Object Name -Unique
}

function Get-FullInventoryData {
    $bios   = Get-CimInstance Win32_BIOS
    $cs     = Get-CimInstance Win32_ComputerSystem
    $os     = Get-CimInstance Win32_OperatingSystem
    $cpu    = Get-CimInstance Win32_Processor
    $ram    = [math]::Round((Get-CimInstance Win32_PhysicalMemory | Measure-Object Capacity -Sum).Sum / 1GB, 2)
    $uptime = (Get-Date) - $os.LastBootUpTime

    $disks = (Get-CimInstance Win32_DiskDrive | ForEach-Object {
        "$($_.Model) ($([math]::Round($_.Size/1GB, 0)) GB)"
    }) -join "; "

    $volumes = (Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | ForEach-Object {
        "$($_.DeviceID) [$($_.VolumeName)] $([math]::Round($_.FreeSpace/1GB, 2)) GB Free / $([math]::Round($_.Size/1GB, 2)) GB Total"
    }) -join "; "

    $net = (Get-NetIPConfiguration | Where-Object { $_.IPv4Address } | ForEach-Object {
        $mac = (Get-NetAdapter -InterfaceIndex $_.InterfaceIndex -ErrorAction SilentlyContinue).MacAddress
        "$($_.InterfaceAlias): $($_.IPv4Address.IPAddress) [MAC: $mac]"
    }) -join "; "

    $gpus = (Get-CimInstance Win32_VideoController | ForEach-Object {
        "$($_.Name) (Driver: $($_.DriverVersion))"
    }) -join "; "

    $printers = (Get-Printer -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name) -join "; "

    $peripherals = (Get-PnpDevice -PresentOnly | Where-Object {
        $_.Class -match 'Keyboard|Mouse|Monitor|Camera|Image|AudioEndpoint|USB'
    } | Select-Object -ExpandProperty FriendlyName -Unique) -join "; "

    $hotfixes = (Get-HotFix -ErrorAction SilentlyContinue | Sort-Object InstalledOn -Descending | Select-Object -First 5 | ForEach-Object {
        "$($_.HotFixID) ($($_.InstalledOn.ToString('yyyy-MM-dd')))"
    }) -join "; "

    $minidumps = (Get-ChildItem "C:\Windows\Minidump\*.dmp" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name) -join "; "
    if (-not $minidumps) { $minidumps = "None Found" }

    $software = (Get-InstalledSoftware | ForEach-Object {
        if ($_.Version) { "$($_.Name) ($($_.Version))" } else { $_.Name }
    }) -join "; "

    $biosDate = if ($bios.ReleaseDate) { $bios.ReleaseDate.ToString('yyyy-MM-dd') } else { "Unknown" }

    return [PSCustomObject]@{
        'Timestamp'               = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
        'Hostname'                = $env:COMPUTERNAME
        'Domain / Workgroup'      = $cs.Domain
        'PC Serial Number'        = $bios.SerialNumber
        'Brand & Model'           = "$($cs.Manufacturer) $($cs.Model)"
        'BIOS Version & Date'     = "$($bios.SMBIOSBIOSVersion) ($biosDate)"
        'OS Version & Build'      = "$($os.Caption) (Build $($os.BuildNumber))"
        'Last Boot & Uptime'      = "$($os.LastBootUpTime) ($($uptime.Days)d $($uptime.Hours)h $($uptime.Minutes)m)"
        'Pending Reboot'          = (Test-PendingReboot)
        'Processor (CPU)'         = $cpu.Name
        'Total RAM (GB)'          = "$ram GB"
        'Graphics (GPU)'          = $gpus
        'Physical Disks'          = $disks
        'Local Drives'            = $volumes
        'Network & MACs'          = $net
        'BSOD Minidumps'          = $minidumps
        'Recent Hotfixes (Top 5)' = $hotfixes
        'Printers'                = $printers
        'Peripherals'             = $peripherals
        'Installed Software'      = $software
    }
}

function Export-InventoryReport {
    Write-Host "`nGathering full L1-L3 system inventory... Please wait." -ForegroundColor Yellow
    $inventory = Get-FullInventoryData
    $inventory | Format-List

    Write-Host "Export Options: [1] TXT   [2] CSV   [3] HTML   [Enter] Skip" -ForegroundColor Cyan
    $exp = (Read-Host "Choose an export format (or X to exit)").ToUpper()

    if ($exp -eq "X") { exit }

    if ($exp -in '1','2','3') {
        $targetDesktop = if (Test-Path $ActiveUser.Desktop) { $ActiveUser.Desktop } else { [Environment]::GetFolderPath("Desktop") }
        $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
        $hostName = $env:COMPUTERNAME

        switch ($exp) {
            '1' {
                $path = "$targetDesktop\${hostName}_Inventory_$timestamp.txt"
                $inventory | Format-List | Out-File -FilePath $path -Encoding UTF8
            }
            '2' {
                $path = "$targetDesktop\${hostName}_Inventory_$timestamp.csv"
                $inventory | Export-Csv -Path $path -NoTypeInformation -Encoding UTF8
            }
            '3' {
                $path = "$targetDesktop\${hostName}_Inventory_$timestamp.html"
                $css = "<style>body{font-family:Segoe UI,Arial,sans-serif;margin:20px;background:#f9f9f9;}h2{color:#1b5e20;}table{border-collapse:collapse;width:100%;background:#fff;}th,td{border:1px solid #ccc;padding:10px;text-align:left;vertical-align:top;}th{background-color:#2e7d32;color:white;width:220px;}</style>"
                $inventory | ConvertTo-Html -Title "$hostName - System Inventory" -Head $css -PreContent "<h2>System Hardware, Software & L2/L3 Diagnostic Report ($hostName)</h2>" | Out-File -FilePath $path -Encoding UTF8
            }
        }
        Write-Host "Successfully exported to: $path" -ForegroundColor Green
    }
}

# ==============================================================================
# CLEANUP FUNCTIONS (MENU A & MENU C)
# ==============================================================================
function Invoke-AdobeCacheCleanup {
    Write-Host "--- Starting Adobe Suite Cache & Temp Cleanup ($($ActiveUser.Username)) ---" -ForegroundColor Cyan
    $CustomCacheRoots = @()

    function Select-AdobeCacheFolder {
        $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
        $dialog.Description = "Select your custom Adobe Media Cache folder (Click Cancel to skip)"
        $dialog.ShowNewFolderButton = $false
        $topForm = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true }
        $result = $dialog.ShowDialog($topForm)
        $topForm.Dispose()
        if ($result -eq [System.Windows.Forms.DialogResult]::OK) { return $dialog.SelectedPath }
        return $null
    }

    Write-Host "`nOpening folder picker for custom Adobe cache drive..." -ForegroundColor Yellow
    do {
        $selectedPath = Select-AdobeCacheFolder
        $addAnother = "N"
        if (-not [string]::IsNullOrWhiteSpace($selectedPath)) {
            if ($selectedPath -match "^[a-zA-Z]:\\?$" -or $selectedPath -like "$env:SystemRoot*" -or $selectedPath -like "$env:ProgramFiles*") {
                Write-Host "  [BLOCKED] Unsafe path ignored: $selectedPath" -ForegroundColor Red
            } elseif ($CustomCacheRoots -notcontains $selectedPath) {
                $CustomCacheRoots += $selectedPath
                Write-Host "  Selected: $selectedPath" -ForegroundColor Green
            }
            $addAnother = Read-Host "Add another custom Adobe cache folder? (Y/N)"
        }
    } while ($addAnother -match "^[Yy]$")

    if ($CustomCacheRoots.Count -eq 0) {
        Write-Host "  No custom folder selected. Cleaning $($ActiveUser.Username) caches only." -ForegroundColor DarkGray
    }

    $TotalFreedBytes = 0

    Write-Host "`n[1/5] Closing running Adobe apps to unlock cache files..." -ForegroundColor Yellow
    $RunningAdobe = Get-Process -ErrorAction SilentlyContinue | Where-Object { 
        $_.ProcessName -in @(
            "Photoshop", "Illustrator", "AfterFX", "Adobe Premiere Pro", 
            "MediaEncoder", "InDesign", "Lightroom", "Acrobat", "AcroRd32", 
            "Bridge", "Dreamweaver", "Audition", "Character Animator"
        )
    }
    if ($RunningAdobe) {
        $RunningAdobe | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
    }

    Write-Host "[2/5] Checking custom secondary cache drives..." -ForegroundColor Yellow
    $CustomSubfolders = @("Media Cache", "Media Cache Files", "Peak Files", "Team Projects Cache", "PTX", "Disk Cache")
    foreach ($root in $CustomCacheRoots) {
        if (Test-Path $root) {
            $foundSubfolder = $false
            foreach ($sub in $CustomSubfolders) {
                $target = Join-Path $root $sub
                if (Test-Path $target) {
                    $foundSubfolder = $true
                    $freed = Clear-FolderContents -Path $target
                    $TotalFreedBytes += $freed
                    if ($freed -gt 0) { Write-Host "  Cleaned Custom: $target ($([math]::Round($freed / 1MB, 2)) MB)" -ForegroundColor DarkGray }
                }
            }
            if (-not $foundSubfolder) {
                $freed = Clear-FolderContents -Path $root
                $TotalFreedBytes += $freed
                if ($freed -gt 0) { Write-Host "  Cleaned Custom Root: $root ($([math]::Round($freed / 1MB, 2)) MB)" -ForegroundColor DarkGray }
            }
        }
    }

    Write-Host "[3/5] Clearing Media Cache, Peak Files, and Conformed Audio..." -ForegroundColor Yellow
    $MediaCachePaths = @(
        "$($ActiveUser.Roaming)\Adobe\Common\Media Cache",
        "$($ActiveUser.Roaming)\Adobe\Common\Media Cache Files",
        "$($ActiveUser.Roaming)\Adobe\Common\Peak Files",
        "$($ActiveUser.Roaming)\Adobe\Common\Team Projects Cache",
        "$($ActiveUser.Roaming)\Adobe\Common\PTX",
        "$($ActiveUser.LocalApp)\Adobe\Common\Media Cache",
        "$($ActiveUser.LocalApp)\Adobe\Common\Media Cache Files"
    )
    foreach ($path in $MediaCachePaths) {
        $freed = Clear-FolderContents -Path $path
        $TotalFreedBytes += $freed
        if ($freed -gt 0) { Write-Host "  Cleaned: $path ($([math]::Round($freed / 1MB, 2)) MB)" -ForegroundColor DarkGray }
    }

    Write-Host "[4/5] Clearing App Caches, CEF Web Caches, and Logs..." -ForegroundColor Yellow
    $AppCachePaths = @(
        "$($ActiveUser.LocalApp)\Adobe\OOBE\PDApp\core\cache",
        "$($ActiveUser.LocalApp)\Adobe\CCXWelcome\cache",
        "$($ActiveUser.LocalApp)\Adobe\TypeSupport\CMaps",
        "$($ActiveUser.LocalApp)\Adobe\Acrobat\DC\Cache",
        "$($ActiveUser.LocalApp)\Adobe\Acrobat\DC\WebResources",
        "$($ActiveUser.Roaming)\Adobe\Logs",
        "$($ActiveUser.LocalApp)\Adobe\Logs"
    )
    $DynamicAdobeFolders = Get-ChildItem -Path "$($ActiveUser.Roaming)\Adobe", "$($ActiveUser.LocalApp)\Adobe" -Directory -Force -ErrorAction SilentlyContinue
    foreach ($dir in $DynamicAdobeFolders) {
        $subTargets = @("Cache", "Caches", "Logs", "CrashLogs", "GPUCache", "Code Cache", "WebCache")
        foreach ($sub in $subTargets) {
            $targetPath = Join-Path $dir.FullName $sub
            if (Test-Path $targetPath) { $AppCachePaths += $targetPath }
        }
    }
    foreach ($path in ($AppCachePaths | Select-Object -Unique)) {
        $freed = Clear-FolderContents -Path $path
        $TotalFreedBytes += $freed
        if ($freed -gt 0) { Write-Host "  Cleaned: $path ($([math]::Round($freed / 1MB, 2)) MB)" -ForegroundColor DarkGray }
    }

    Write-Host "[5/5] Clearing User Temp Adobe scratch files..." -ForegroundColor Yellow
    if (Test-Path $ActiveUser.Temp) {
        $TempTargets = Get-ChildItem -Path $ActiveUser.Temp -Force -ErrorAction SilentlyContinue | Where-Object { 
            $_.Name -like "*Adobe*" -or $_.Name -like "Photoshop Temp*" -or $_.Name -like "ai_temp*" -or $_.Name -like "amt3*" -or $_.Name -like "CEP*"
        }
        foreach ($item in $TempTargets) {
            $size = if ($item.PSIsContainer) {
                (Get-ChildItem -Path $item.FullName -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
            } else { $item.Length }
            Remove-Item -Path $item.FullName -Recurse -Force -ErrorAction SilentlyContinue
            $TotalFreedBytes += [double]$size
        }
    }

    $TotalFreedGB = [math]::Round($TotalFreedBytes / 1GB, 2)
    $TotalFreedMB = [math]::Round($TotalFreedBytes / 1MB, 2)
    Write-Host "`nAdobe cache cleanup complete! Freed $TotalFreedMB MB ($TotalFreedGB GB)." -ForegroundColor Green
}

function Invoke-VLCCacheCleanup {
    Write-Host "--- Starting VLC Cache & Temp Cleanup ($($ActiveUser.Username)) ---" -ForegroundColor Cyan
    $TotalFreedBytes = 0

    Write-Host "`n[1/4] Closing running VLC media player instances..." -ForegroundColor Yellow
    $RunningVLC = Get-Process -Name "vlc" -ErrorAction SilentlyContinue
    if ($RunningVLC) {
        $RunningVLC | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 1
    }

    Write-Host "[2/4] Clearing VLC album art, shader, and font caches..." -ForegroundColor Yellow
    $VLCCachePaths = @(
        "$($ActiveUser.Roaming)\vlc\art",
        "$($ActiveUser.Roaming)\vlc\cache",
        "$($ActiveUser.LocalApp)\vlc\cache",
        "$($ActiveUser.LocalApp)\fontconfig\cache"
    )
    foreach ($path in $VLCCachePaths) {
        $freed = Clear-FolderContents -Path $path
        $TotalFreedBytes += $freed
        if ($freed -gt 0) { Write-Host "  Cleaned: $path ($([math]::Round($freed / 1MB, 2)) MB)" -ForegroundColor DarkGray }
    }

    Write-Host "[3/4] Clearing VLC recent playback history and crash logs..." -ForegroundColor Yellow
    $VLCQtIni = "$($ActiveUser.Roaming)\vlc\vlc-qt-interface.ini"
    if (Test-Path $VLCQtIni) {
        $content = Get-Content $VLCQtIni -ErrorAction SilentlyContinue
        $cleanedContent = @()
        $inRecents = $false
        foreach ($line in $content) {
            if ($line -match "^\[RecentsMRL\]") { $inRecents = $true; continue }
            elseif ($line -match "^\[.*\]") { $inRecents = $false }
            if (-not $inRecents) { $cleanedContent += $line }
        }
        $cleanedContent | Set-Content -Path $VLCQtIni -Encoding UTF8 -ErrorAction SilentlyContinue
        Write-Host "  Cleared Recent Media history from vlc-qt-interface.ini" -ForegroundColor DarkGray
    }

    $CrashDump = "$($ActiveUser.Roaming)\vlc\crashdump"
    if (Test-Path $CrashDump) {
        $TotalFreedBytes += (Get-Item $CrashDump).Length
        Remove-Item -Path $CrashDump -Force -ErrorAction SilentlyContinue
        Write-Host "  Removed VLC crashdump file" -ForegroundColor DarkGray
    }

    Write-Host "[4/4] Clearing User Temp VLC scratch files..." -ForegroundColor Yellow
    if (Test-Path $ActiveUser.Temp) {
        $TempTargets = Get-ChildItem -Path $ActiveUser.Temp -Force -ErrorAction SilentlyContinue | Where-Object { 
            $_.Name -like "*vlc*" -or $_.Name -like "libvlc*"
        }
        foreach ($item in $TempTargets) {
            $size = if ($item.PSIsContainer) {
                (Get-ChildItem -Path $item.FullName -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
            } else { $item.Length }
            Remove-Item -Path $item.FullName -Recurse -Force -ErrorAction SilentlyContinue
            $TotalFreedBytes += [double]$size
        }
    }

    $TotalFreedMB = [math]::Round($TotalFreedBytes / 1MB, 2)
    Write-Host "`nVLC cleanup complete! Freed $TotalFreedMB MB." -ForegroundColor Green
}

# ==============================================================================
# MENU A: WINDOWS 11 PC CLEANUP TOOL
# ==============================================================================
function Show-CleanupMenu {
    while ($true) {
        Clear-Host
        Write-Host "=================================================" -ForegroundColor Green
        Write-Host "      MENU A: WINDOWS 11 PC CLEANUP TOOL" -ForegroundColor Blue
        Write-Host "      DCZ.1 By Ajay, kumarajay.in@gmail.com" -ForegroundColor Red
        Write-Host "      Target User: $($ActiveUser.Username) ($($ActiveUser.Profile))" -ForegroundColor Cyan
        Write-Host "=================================================" -ForegroundColor Green
        Write-Host " [1]  Clean User Temp Files (%TEMP%)" -ForegroundColor Green
        Write-Host " [2]  Clean Windows System Temp & Prefetch" -ForegroundColor Green
        Write-Host " [3]  Empty Recycle Bin" -ForegroundColor Green
        Write-Host " [4]  Clear DNS Cache & Network Reset" -ForegroundColor Green
        Write-Host " [5]  Clear Windows Update Download Cache" -ForegroundColor Green
        Write-Host " [6]  Clean Browser Cache (Chrome & Edge)" -ForegroundColor Green
        Write-Host " [7]  Octopus Cache Cleanup" -ForegroundColor Green
        Write-Host " [8]  RUN ALL CLEANUP TASKS AT ONCE" -ForegroundColor Green
        Write-Host " [9]  Launch Windows Built-in Disk Cleanup" -ForegroundColor Green
        Write-Host " [10] Clean Custom Folder Path (Paste/Type)" -ForegroundColor Green
        Write-Host " [0]  Return to Main Menu" -ForegroundColor Yellow
        Write-Host " [X]  Total Exit" -ForegroundColor Red
        Write-Host "=================================================" -ForegroundColor Green
        Write-Host " Available Drives & Free Space:" -ForegroundColor Cyan
        Get-CimInstance Win32_LogicalDisk -Filter "DriveType = 3" | Where-Object { $_.Size -gt 0 } | ForEach-Object {
            $freeGB  = $_.FreeSpace / 1GB
            $totalGB = $_.Size / 1GB
            Write-Host ("  [{0}] Free: {1:F2} GB / {2:F2} GB" -f $_.DeviceID, $freeGB, $totalGB) -ForegroundColor White
        }
        Write-Host "=================================================" -ForegroundColor Green

        $choice = (Read-Host "Select an option (0-10 or X)").ToUpper()
        Write-Host ""

        switch ($choice) {
            "1" {
                Write-Host "--- Cleaning User Temp Files ($($ActiveUser.Temp)) ---" -ForegroundColor Green
                if (Test-Path $ActiveUser.Temp) { Remove-Item -Path "$($ActiveUser.Temp)\*" -Recurse -Force -ErrorAction SilentlyContinue }
                Write-Host "User Temp folder cleaned." -ForegroundColor Yellow
            }
            "2" {
                Write-Host "--- Cleaning Windows Temp & Prefetch ---" -ForegroundColor Green
                Remove-Item -Path "C:\Windows\Temp\*" -Recurse -Force -ErrorAction SilentlyContinue
                Remove-Item -Path "C:\Windows\Prefetch\*" -Recurse -Force -ErrorAction SilentlyContinue
                Write-Host "Windows Temp & Prefetch cleaned." -ForegroundColor Yellow
            }
            "3" {
                Write-Host "--- Emptying Recycle Bin ---" -ForegroundColor Green
                Clear-RecycleBin -Force -ErrorAction SilentlyContinue
                Write-Host "Recycle Bin emptied." -ForegroundColor Yellow
            }
            "4" {
                Write-Host "--- Flushing DNS Cache ---" -ForegroundColor Green
                Clear-DnsClientCache
                Write-Host "DNS Cache cleared successfully." -ForegroundColor Yellow
            }
            "5" {
                Write-Host "--- Cleaning Windows Update Cache ---" -ForegroundColor Green
                Stop-Service -Name wuauserv -Force -ErrorAction SilentlyContinue
                Remove-Item -Path "C:\Windows\SoftwareDistribution\Download\*" -Recurse -Force -ErrorAction SilentlyContinue
                Start-Service -Name wuauserv -ErrorAction SilentlyContinue
                Write-Host "Windows Update cache cleared." -ForegroundColor Yellow
            }
            "6" {
                Write-Host "--- Cleaning Chrome & Edge Cache ($($ActiveUser.Username)) ---" -ForegroundColor Green
                $chromeCache = "$($ActiveUser.LocalApp)\Google\Chrome\User Data\Default\Cache\Cache_Data\*"
                $edgeCache = "$($ActiveUser.LocalApp)\Microsoft\Edge\User Data\Default\Cache\Cache_Data\*"
                if (Test-Path $chromeCache) { Remove-Item -Path $chromeCache -Recurse -Force -ErrorAction SilentlyContinue }
                if (Test-Path $edgeCache) { Remove-Item -Path $edgeCache -Recurse -Force -ErrorAction SilentlyContinue }
                Write-Host "Browser caches cleaned (Close browsers first for full cleanup)." -ForegroundColor Yellow
            }
            "7" {
                Write-Host "--- Octopus Cache Cleanup ($($ActiveUser.Username)) ---" -ForegroundColor Green
                $octopusCache = "$($ActiveUser.Profile)\.octopus\cache"
                if (Test-Path $octopusCache) {
                    Remove-Item -Path "$octopusCache\*" -Recurse -Force -ErrorAction SilentlyContinue
                    Write-Host "Octopus cache cleaned ($octopusCache)." -ForegroundColor Yellow
                } else {
                    Write-Host "Octopus cache folder not found at $octopusCache." -ForegroundColor Yellow
                }
            }
            "8" {
                Write-Host "--- RUNNING FULL PC CLEANUP ($($ActiveUser.Username)) ---" -ForegroundColor Green
                if (Test-Path $ActiveUser.Temp) { Remove-Item -Path "$($ActiveUser.Temp)\*" -Recurse -Force -ErrorAction SilentlyContinue }
                Remove-Item -Path "C:\Windows\Temp\*" -Recurse -Force -ErrorAction SilentlyContinue
                Remove-Item -Path "C:\Windows\Prefetch\*" -Recurse -Force -ErrorAction SilentlyContinue
                Clear-RecycleBin -Force -ErrorAction SilentlyContinue
                Clear-DnsClientCache
                Stop-Service -Name wuauserv -Force -ErrorAction SilentlyContinue
                Remove-Item -Path "C:\Windows\SoftwareDistribution\Download\*" -Recurse -Force -ErrorAction SilentlyContinue
                Start-Service -Name wuauserv -ErrorAction SilentlyContinue
                $chromeCache = "$($ActiveUser.LocalApp)\Google\Chrome\User Data\Default\Cache\Cache_Data\*"
                $edgeCache = "$($ActiveUser.LocalApp)\Microsoft\Edge\User Data\Default\Cache\Cache_Data\*"
                if (Test-Path $chromeCache) { Remove-Item -Path $chromeCache -Recurse -Force -ErrorAction SilentlyContinue }
                if (Test-Path $edgeCache) { Remove-Item -Path $edgeCache -Recurse -Force -ErrorAction SilentlyContinue }
                $octopusCache = "$($ActiveUser.Profile)\.octopus\cache"
                if (Test-Path $octopusCache) { Remove-Item -Path "$octopusCache\*" -Recurse -Force -ErrorAction SilentlyContinue }
                Write-Host "`nAll cleanup tasks completed!" -ForegroundColor Yellow
            }
            "9" {
                Write-Host "--- Launching Disk Cleanup ---" -ForegroundColor Green
                Start-Process cleanmgr.exe
            }
            "10" {
                Write-Host "--- Clean Custom Folder Path ---" -ForegroundColor Green
                $rawPath = Read-Host "Paste or type the folder path to clean (leave blank to cancel, or X to exit)"
                if ($rawPath.Trim().ToUpper() -eq "X") { exit }
                $customPath = $rawPath.Trim().Trim('"', "'").TrimEnd('\')

                if ([string]::IsNullOrWhiteSpace($customPath)) {
                    Write-Host "Cancelled." -ForegroundColor Yellow
                } elseif (-not (Test-Path -LiteralPath $customPath -PathType Container)) {
                    Write-Host "Folder not found: $customPath" -ForegroundColor Red
                } elseif ($customPath -match '^[A-Za-z]:$' -or $customPath -in @("C:\Windows", "C:\Program Files", "C:\Program Files (x86)", "C:\Users")) {
                    Write-Host "Blocked: Cannot clean a root drive or critical system folder ($customPath)." -ForegroundColor Red
                } else {
                    Write-Host "Target: $customPath" -ForegroundColor Cyan
                    $confirm = (Read-Host "Delete ALL files and subfolders inside this path? (Y/N/X)").ToUpper()
                    if ($confirm -eq "X") { exit }
                    if ($confirm -eq "Y") {
                        Remove-Item -Path (Join-Path $customPath "*") -Recurse -Force -ErrorAction SilentlyContinue
                        Write-Host "Custom path cleaned: $customPath" -ForegroundColor Yellow
                    } else {
                        Write-Host "Cleanup cancelled." -ForegroundColor Yellow
                    }
                }
            }
            "0" { return }
            "X" { exit }
            default { continue }
        }

        Write-Host ""
        $postAction = (Read-Host "Press Enter to return to Menu A, or type X to Total Exit").ToUpper()
        if ($postAction -eq "X") { exit }
    }
}

# ==============================================================================
# MENU B: BASIC HARDWARE & SOFTWARE INFO TOOL (L1)
# ==============================================================================
function Show-HardwareMenu {
    while ($true) {
        Clear-Host
        Write-Host "=================================================" -ForegroundColor Green
        Write-Host "     MENU B: BASIC HARDWARE & SOFTWARE (L1)" -ForegroundColor Blue
        Write-Host "      HWZ.2 By Ajay, kumarajay.in@gmail.com" -ForegroundColor Red
        Write-Host "=================================================" -ForegroundColor Green
        Write-Host " [1]  PC Serial Number" -ForegroundColor Green
        Write-Host " [2]  PC Brand and Model" -ForegroundColor Green
        Write-Host " [3]  Windows OS Version and Build" -ForegroundColor Green
        Write-Host " [4]  CPU / Processor Name" -ForegroundColor Green
        Write-Host " [5]  Total RAM Capacity (GB)" -ForegroundColor Green
        Write-Host " [6]  HDD / SSD & Local Drive Space" -ForegroundColor Green
        Write-Host " [7]  Peripherals (KBD, Mouse, Monitor, Cam, Audio)" -ForegroundColor Green
        Write-Host " [8]  Network, Hostname, Printers & Attached Devices" -ForegroundColor Green
        Write-Host " [9]  Installed Software" -ForegroundColor Green
        Write-Host " [10] Full Inventory & Export (TXT / CSV / HTML)" -ForegroundColor Green
        Write-Host " [0]  Return to Main Menu" -ForegroundColor Yellow
        Write-Host " [X]  Total Exit" -ForegroundColor Red
        Write-Host "=================================================" -ForegroundColor Green

        $choice = (Read-Host "Select an option (0-10 or X)").ToUpper()
        Write-Host ""

        switch ($choice) {
            "1" { (Get-CimInstance Win32_BIOS).SerialNumber }
            "2" { $cs = Get-CimInstance Win32_ComputerSystem; "$($cs.Manufacturer) $($cs.Model)" }
            "3" { $os = Get-CimInstance Win32_OperatingSystem; "$($os.Caption) (Build $($os.BuildNumber))" }
            "4" { (Get-CimInstance Win32_Processor).Name }
            "5" {
                $ram = [math]::Round((Get-CimInstance Win32_PhysicalMemory | Measure-Object Capacity -Sum).Sum / 1GB, 2)
                "Total RAM: $ram GB"
            }
            "6" {
                Write-Host "--- Physical HDD / SSD Drives ---" -ForegroundColor Cyan
                Get-CimInstance Win32_DiskDrive |
                Select-Object Model, SerialNumber, @{N='Size(GB)';E={[math]::Round($_.Size/1GB, 0)}} |
                Format-Table -AutoSize

                Write-Host "--- Local Drives and Space ---" -ForegroundColor Cyan
                Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" |
                Select-Object DeviceID, VolumeName,
                @{N='Size(GB)';E={[math]::Round($_.Size/1GB, 2)}},
                @{N='Free(GB)';E={[math]::Round($_.FreeSpace/1GB, 2)}} |
                Format-Table -AutoSize
            }
            "7" {
                Write-Host "--- Keyboards ---" -ForegroundColor Cyan
                Get-PnpDevice -Class Keyboard -PresentOnly | Select-Object FriendlyName, Status | Format-Table -AutoSize
                Write-Host "--- Mice ---" -ForegroundColor Cyan
                Get-PnpDevice -Class Mouse -PresentOnly | Select-Object FriendlyName, Status | Format-Table -AutoSize
                Write-Host "--- Monitors ---" -ForegroundColor Cyan
                Get-CimInstance Win32_DesktopMonitor | Select-Object Name, MonitorType | Format-Table -AutoSize
                Write-Host "--- Cameras ---" -ForegroundColor Cyan
                Get-PnpDevice -PresentOnly | Where-Object { $_.Class -match 'Camera|Image' } | Select-Object FriendlyName, Status | Format-Table -AutoSize
                Write-Host "--- Audio Devices ---" -ForegroundColor Cyan
                Get-PnpDevice -Class AudioEndpoint -PresentOnly | Select-Object FriendlyName, Status | Format-Table -AutoSize
            }
            "8" {
                Write-Host "--- Hostname & Domain ---" -ForegroundColor Cyan
                $cs = Get-CimInstance Win32_ComputerSystem
                [PSCustomObject]@{ 'Hostname' = $env:COMPUTERNAME; 'Domain/Workgroup' = $cs.Domain } | Format-List

                Write-Host "--- Network Details ---" -ForegroundColor Cyan
                Get-NetIPConfiguration | Select-Object InterfaceAlias, IPv4Address, IPv4DefaultGateway, DNSServer | Format-List

                Write-Host "--- Printers ---" -ForegroundColor Cyan
                Get-Printer | Select-Object Name, DriverName, PortName, Shared | Format-Table -AutoSize

                Write-Host "--- Other Attached USB / External Devices ---" -ForegroundColor Cyan
                Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match '^USB\\' -and $_.FriendlyName } |
                Select-Object FriendlyName, Class, Status | Format-Table -AutoSize
            }
            "9" {
                Write-Host "--- Installed Software ---" -ForegroundColor Cyan
                $apps = Get-InstalledSoftware
                $apps | Format-Table -AutoSize
                Write-Host "Total Installed Programs: $($apps.Count)" -ForegroundColor Yellow
            }
            "10" { Export-InventoryReport }
            "0"  { return }
            "X"  { exit }
            default { continue }
        }

        Write-Host ""
        $postAction = (Read-Host "Press Enter to return to Menu B, or type X to Total Exit").ToUpper()
        if ($postAction -eq "X") { exit }
    }
}

# ==============================================================================
# MENU C: ADVANCE APPLICATION CLEANUP
# ==============================================================================
function Show-AdvanceCleanupMenu {
    while ($true) {
        Clear-Host
        Write-Host "=================================================" -ForegroundColor Green
        Write-Host "     MENU C: ADVANCE APPLICATION CLEANUP" -ForegroundColor Blue
        Write-Host "      ACZ.1 By Ajay, kumarajay.in@gmail.com" -ForegroundColor Red
        Write-Host "      Target User: $($ActiveUser.Username) ($($ActiveUser.Profile))" -ForegroundColor Cyan
        Write-Host "=================================================" -ForegroundColor Green
        Write-Host " [1] Adobe Suite Cache & Temp Cleanup (with Custom Drive Picker)" -ForegroundColor Green
        Write-Host " [2] VLC Media Player Cache & History Cleanup" -ForegroundColor Green
        Write-Host " [3] RUN ALL ADVANCE CLEANUP TASKS AT ONCE" -ForegroundColor Green
        Write-Host " [0] Return to Main Menu" -ForegroundColor Yellow
        Write-Host " [X] Total Exit" -ForegroundColor Red
        Write-Host "=================================================" -ForegroundColor Green

        $choice = (Read-Host "Select an option (0-3 or X)").ToUpper()
        Write-Host ""

        switch ($choice) {
            "1" { Invoke-AdobeCacheCleanup }
            "2" { Invoke-VLCCacheCleanup }
            "3" {
                Invoke-AdobeCacheCleanup
                Write-Host ""
                Invoke-VLCCacheCleanup
            }
            "0" { return }
            "X" { exit }
            default { continue }
        }

        Write-Host ""
        $postAction = (Read-Host "Press Enter to return to Menu C, or type X to Total Exit").ToUpper()
        if ($postAction -eq "X") { exit }
    }
}

# ==============================================================================
# MENU D: L2 / L3 ADVANCED DIAGNOSTICS & LOGS
# ==============================================================================
function Show-L2L3DiagnosticsMenu {
    while ($true) {
        Clear-Host
        Write-Host "==========================================================" -ForegroundColor Magenta
        Write-Host "       MENU D: L2 / L3 ADVANCED DIAGNOSTICS & LOGS" -ForegroundColor Magenta
        Write-Host "       DGZ.1 By Ajay, kumarajay.in@gmail.com" -ForegroundColor Red
        Write-Host "==========================================================" -ForegroundColor Magenta
        Write-Host " [1] System Health, Uptime, Pending Reboot & Battery" -ForegroundColor Green
        Write-Host " [2] Security Posture (BitLocker, TPM, Defender, Firewall)" -ForegroundColor Green
        Write-Host " [3] Advanced Hardware (BIOS Date, GPU, RAM Slots, SMART)" -ForegroundColor Green
        Write-Host " [4] Advanced Network (MACs, Wi-Fi Signal, Mapped Drives)" -ForegroundColor Green
        Write-Host " [5] Domain / Entra ID (Azure AD) Join & Trust Status" -ForegroundColor Green
        Write-Host " [6] L3 Diagnostics: Critical/Error Logs & BSOD Dumps" -ForegroundColor Green
        Write-Host " [7] L3 Diagnostics: Top Processes, Stopped Services & Patches" -ForegroundColor Green
        Write-Host " [8] Full L1-L3 Inventory & Export (TXT / CSV / HTML)" -ForegroundColor Green
        Write-Host " [0] Return to Main Menu" -ForegroundColor Yellow
        Write-Host " [X] Total Exit" -ForegroundColor Red
        Write-Host "==========================================================" -ForegroundColor Magenta

        $choice = (Read-Host "Select an option (0-8 or X)").ToUpper()
        Write-Host ""

        switch ($choice) {
            "1" {
                Write-Host "--- Uptime & Reboot Status ---" -ForegroundColor Cyan
                $os = Get-CimInstance Win32_OperatingSystem
                $up = (Get-Date) - $os.LastBootUpTime
                [PSCustomObject]@{
                    'Last Boot Time' = $os.LastBootUpTime
                    'System Uptime'  = "$($up.Days) Days, $($up.Hours) Hours, $($up.Minutes) Minutes"
                    'Pending Reboot' = (Test-PendingReboot)
                } | Format-List

                Write-Host "--- Battery Status ---" -ForegroundColor Cyan
                $bat = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue
                if ($bat) {
                    $bat | Select-Object Name, EstimatedChargeRemaining, @{N='Status';E={switch($_.BatteryStatus){1{'Discharging'}2{'AC Connected'}default{$_.BatteryStatus}}}} | Format-Table -AutoSize
                } else {
                    Write-Host "No battery detected (Desktop or VM)." -ForegroundColor DarkGray
                }
            }
            "2" {
                Write-Host "--- TPM Status ---" -ForegroundColor Cyan
                Get-Tpm -ErrorAction SilentlyContinue | Select-Object TpmPresent, TpmReady, TpmEnabled, TpmActivated | Format-List

                Write-Host "--- BitLocker Encryption Status ---" -ForegroundColor Cyan
                try {
                    Get-BitLockerVolume -ErrorAction Stop | Select-Object MountPoint, VolumeStatus, EncryptionPercentage, ProtectionStatus | Format-Table -AutoSize
                } catch {
                    Write-Host "BitLocker info unavailable or not enabled." -ForegroundColor Yellow
                }

                Write-Host "--- Windows Defender & Firewall ---" -ForegroundColor Cyan
                Get-MpComputerStatus -ErrorAction SilentlyContinue | Select-Object AntivirusEnabled, RealTimeProtectionEnabled, AntivirusSignatureLastUpdated | Format-List
                Get-NetFirewallProfile | Select-Object Name, Enabled | Format-Table -AutoSize
            }
            "3" {
                Write-Host "--- BIOS & Motherboard Details ---" -ForegroundColor Cyan
                $bios = Get-CimInstance Win32_BIOS
                $mb   = Get-CimInstance Win32_BaseBoard
                $biosDate = if ($bios.ReleaseDate) { $bios.ReleaseDate.ToString("yyyy-MM-dd") } else { "Unknown" }
                [PSCustomObject]@{
                    'BIOS Version' = $bios.SMBIOSBIOSVersion
                    'BIOS Date'    = $biosDate
                    'Motherboard'  = "$($mb.Manufacturer) $($mb.Product)"
                } | Format-List

                Write-Host "--- Graphics (GPU) & Driver Versions ---" -ForegroundColor Cyan
                Get-CimInstance Win32_VideoController | Select-Object Name, DriverVersion, @{N='DriverDate';E={if($_.DriverDate){$_.DriverDate.ToString("yyyy-MM-dd")}else{"N/A"}}}, @{N='VRAM(GB)';E={[math]::Round($_.AdapterRAM/1GB,2)}} | Format-Table -AutoSize

                Write-Host "--- RAM Slot & Speed Layout ---" -ForegroundColor Cyan
                Get-CimInstance Win32_PhysicalMemory | Select-Object DeviceLocator, Manufacturer, PartNumber, @{N='Capacity(GB)';E={[math]::Round($_.Capacity/1GB,2)}}, Speed, ConfiguredClockSpeed | Format-Table -AutoSize

                Write-Host "--- Physical Disk SMART Health & Media Type ---" -ForegroundColor Cyan
                Get-PhysicalDisk | Select-Object FriendlyName, MediaType, HealthStatus, OperationalStatus, @{N='Size(GB)';E={[math]::Round($_.Size/1GB,0)}} | Format-Table -AutoSize
            }
            "4" {
                Write-Host "--- Physical Network Adapters & MAC Addresses ---" -ForegroundColor Cyan
                Get-NetAdapter | Select-Object Name, InterfaceDescription, Status, MacAddress, LinkSpeed | Format-Table -AutoSize

                Write-Host "--- Wi-Fi Connection Details ---" -ForegroundColor Cyan
                $wlan = netsh wlan show interfaces 2>$null
                if ($wlan -match "State") {
                    $wlan | Select-String "Name|Description|State|SSID|Signal|Radio type"
                } else {
                    Write-Host "No active Wi-Fi interface found." -ForegroundColor DarkGray
                }

                Write-Host "`n--- Mapped Network Drives ---" -ForegroundColor Cyan
                $mapped = Get-CimInstance Win32_MappedLogicalDisk -ErrorAction SilentlyContinue
                if ($mapped) {
                    $mapped | Select-Object DeviceID, ProviderName | Format-Table -AutoSize
                } else {
                    Write-Host "No mapped network drives found." -ForegroundColor DarkGray
                }
            }
            "5" {
                Write-Host "--- Domain Secure Channel Test ---" -ForegroundColor Cyan
                try {
                    $trust = Test-ComputerSecureChannel -ErrorAction Stop
                    Write-Host "Domain Trust Healthy: $trust" -ForegroundColor Green
                } catch {
                    Write-Host "Not domain-joined or Domain Controller unreachable." -ForegroundColor Yellow
                }

                Write-Host "`n--- Entra ID (Azure AD) / Device Registration Status ---" -ForegroundColor Cyan
                dsregcmd /status | Select-String "AzureAdJoined|EnterpriseJoined|DomainJoined|DeviceId|TenantName|WamDefaultSet"
            }
            "6" {
                Write-Host "--- Last 15 Critical / Error Events (System & Application) ---" -ForegroundColor Cyan
                Get-WinEvent -FilterHashtable @{LogName='System','Application'; Level=1,2} -MaxEvents 15 -ErrorAction SilentlyContinue |
                Select-Object TimeCreated, LogName, ProviderName, Id, @{N='Message';E={($_.Message -split "`n")[0]}} |
                Format-Table -AutoSize -Wrap

                Write-Host "--- BSOD Minidump Files (C:\Windows\Minidump) ---" -ForegroundColor Cyan
                $dumps = Get-ChildItem "C:\Windows\Minidump\*.dmp" -ErrorAction SilentlyContinue
                if ($dumps) {
                    $dumps | Select-Object Name, LastWriteTime, @{N='Size(KB)';E={[math]::Round($_.Length/1KB,1)}} | Format-Table -AutoSize
                } else {
                    Write-Host "No BSOD minidump files found." -ForegroundColor Green
                }
            }
            "7" {
                Write-Host "--- Top 10 Memory-Consuming Processes ---" -ForegroundColor Cyan
                Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 10 Name, Id, @{N='RAM(MB)';E={[math]::Round($_.WorkingSet64/1MB,1)}}, @{N='CPU(s)';E={[math]::Round($_.CPU,1)}} | Format-Table -AutoSize

                Write-Host "--- Stopped Automatic Services ---" -ForegroundColor Cyan
                Get-Service | Where-Object { $_.StartType -eq 'Automatic' -and $_.Status -ne 'Running' } |
                Select-Object Name, DisplayName, Status | Format-Table -AutoSize

                Write-Host "--- Last 10 Installed Windows Updates (Hotfixes) ---" -ForegroundColor Cyan
                Get-HotFix -ErrorAction SilentlyContinue | Sort-Object InstalledOn -Descending | Select-Object -First 10 HotFixID, Description, InstalledOn | Format-Table -AutoSize
            }
            "8" { Export-InventoryReport }
            "0" { return }
            "X" { exit }
            default { continue }
        }

        Write-Host ""
        $postAction = (Read-Host "Press Enter to return to Menu D, or type X to Total Exit").ToUpper()
        if ($postAction -eq "X") { exit }
    }
}

# ==============================================================================
# MAIN MENU LOOP
# ==============================================================================
while ($true) {
    Clear-Host
    Write-Host "==========================================================" -ForegroundColor Green
    Write-Host "       WINDOWS 11 SYSTEM UTILITY & L2/L3 SUITE" -ForegroundColor Blue
    Write-Host "       By Ajay | kumarajay.in@gmail.com" -ForegroundColor Red
    Write-Host "       Active User: $($ActiveUser.Username)" -ForegroundColor Cyan
    Write-Host "==========================================================" -ForegroundColor Green
    Write-Host " [A] PC Cleanup Tool" -ForegroundColor Green
    Write-Host " [B] Basic Hardware & Software Info (L1)" -ForegroundColor Green
    Write-Host " [C] Advance Application Cleanup (Adobe & VLC)" -ForegroundColor Green
    Write-Host " [D] L2 / L3 Advanced Diagnostics & Logs" -ForegroundColor Magenta
    Write-Host " [X] Total Exit" -ForegroundColor Red
    Write-Host "==========================================================" -ForegroundColor Green

    $mainChoice = (Read-Host "Select a menu (A, B, C, D, or X)").ToUpper()

    switch ($mainChoice) {
        "A" { Show-CleanupMenu }
        "B" { Show-HardwareMenu }
        "C" { Show-AdvanceCleanupMenu }
        "D" { Show-L2L3DiagnosticsMenu }
        "X" { exit }
        default { continue }
    }
}
