# ============================================================================
# Windows 11 System Utility Suite (irm | iex Ready)
# Created by Ajay (kumarajay.in@gmail.com)
# ============================================================================

# Auto-elevate to Administrator (works both locally and via irm | iex in memory)
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    if ($PSCommandPath -and (Test-Path $PSCommandPath)) {
        Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSCommandPath`"" -Verb RunAs
    } else {
        $scriptText = $MyInvocation.MyCommand.ScriptContents
        if ($scriptText) {
            $tempScript = Join-Path $env:TEMP "Win11_Utility_Elevated.ps1"
            $scriptText | Out-File -FilePath $tempScript -Encoding UTF8 -Force
            Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$tempScript`"" -Verb RunAs
        } else {
            Write-Warning "Please run PowerShell as Administrator to use all cleanup and system tools."
            Pause
        }
    }
    exit
}

# Ensure STA (Single-Threaded Apartment) mode for FolderBrowserDialog when run via irm | iex
if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
    if ($PSCommandPath -and (Test-Path $PSCommandPath)) {
        Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSCommandPath`"" -Verb RunAs
    } else {
        $tempScript = Join-Path $env:TEMP "Win11_Utility_STA.ps1"
        $MyInvocation.MyCommand.ScriptContents | Out-File -FilePath $tempScript -Encoding UTF8 -Force
        Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$tempScript`"" -Verb RunAs
    }
    exit
}

Add-Type -AssemblyName System.Windows.Forms
$Host.UI.RawUI.WindowTitle = "Windows 11 System Utility - Created by Ajay"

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

        if ($result -eq [System.Windows.Forms.DialogResult]::OK) {
            return $dialog.SelectedPath
        }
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
                    if ($freed -gt 0) {
                        Write-Host "  Cleaned Custom: $target ($([math]::Round($freed / 1MB, 2)) MB)" -ForegroundColor DarkGray
                    }
                }
            }

            if (-not $foundSubfolder) {
                $freed = Clear-FolderContents -Path $root
                $TotalFreedBytes += $freed
                if ($freed -gt 0) {
                    Write-Host "  Cleaned Custom Root: $root ($([math]::Round($freed / 1MB, 2)) MB)" -ForegroundColor DarkGray
                }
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
        if ($freed -gt 0) {
            Write-Host "  Cleaned: $path ($([math]::Round($freed / 1MB, 2)) MB)" -ForegroundColor DarkGray
        }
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
            if (Test-Path $targetPath) {
                $AppCachePaths += $targetPath
            }
        }
    }

    foreach ($path in ($AppCachePaths | Select-Object -Unique)) {
        $freed = Clear-FolderContents -Path $path
        $TotalFreedBytes += $freed
        if ($freed -gt 0) {
            Write-Host "  Cleaned: $path ($([math]::Round($freed / 1MB, 2)) MB)" -ForegroundColor DarkGray
        }
    }

    Write-Host "[5/5] Clearing User Temp Adobe scratch files..." -ForegroundColor Yellow
    if (Test-Path $ActiveUser.Temp) {
        $TempTargets = Get-ChildItem -Path $ActiveUser.Temp -Force -ErrorAction SilentlyContinue | Where-Object { 
            $_.Name -like "*Adobe*" -or 
            $_.Name -like "Photoshop Temp*" -or 
            $_.Name -like "ai_temp*" -or 
            $_.Name -like "amt3*" -or
            $_.Name -like "CEP*"
        }

        foreach ($item in $TempTargets) {
            $size = if ($item.PSIsContainer) {
                (Get-ChildItem -Path $item.FullName -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
            } else {
                $item.Length
            }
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
        if ($freed -gt 0) {
            Write-Host "  Cleaned: $path ($([math]::Round($freed / 1MB, 2)) MB)" -ForegroundColor DarkGray
        }
    }

    Write-Host "[3/4] Clearing VLC recent playback history and crash logs..." -ForegroundColor Yellow
    $VLCQtIni = "$($ActiveUser.Roaming)\vlc\vlc-qt-interface.ini"
    if (Test-Path $VLCQtIni) {
        $content = Get-Content $VLCQtIni -ErrorAction SilentlyContinue
        $cleanedContent = @()
        $inRecents = $false
        foreach ($line in $content) {
            if ($line -match "^\[RecentsMRL\]") {
                $inRecents = $true
                continue
            } elseif ($line -match "^\[.*\]") {
                $inRecents = $false
            }
            if (-not $inRecents) {
                $cleanedContent += $line
            }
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
            $_.Name -like "*vlc*" -or 
            $_.Name -like "libvlc*"
        }

        foreach ($item in $TempTargets) {
            $size = if ($item.PSIsContainer) {
                (Get-ChildItem -Path $item.FullName -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
            } else {
                $item.Length
            }
            Remove-Item -Path $item.FullName -Recurse -Force -ErrorAction SilentlyContinue
            $TotalFreedBytes += [double]$size
        }
    }

    $TotalFreedMB = [math]::Round($TotalFreedBytes / 1MB, 2)
    Write-Host "`nVLC cleanup complete! Freed $TotalFreedMB MB." -ForegroundColor Green
}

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
                if (Test-Path $ActiveUser.Temp) {
                    Remove-Item -Path "$($ActiveUser.Temp)\*" -Recurse -Force -ErrorAction SilentlyContinue
                }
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

                Write-Host "[1/7] Cleaning User Temp..." -ForegroundColor Green
                if (Test-Path $ActiveUser.Temp) {
                    Remove-Item -Path "$($ActiveUser.Temp)\*" -Recurse -Force -ErrorAction SilentlyContinue
                }

                Write-Host "[2/7] Cleaning Windows Temp & Prefetch..." -ForegroundColor Green
                Remove-Item -Path "C:\Windows\Temp\*" -Recurse -Force -ErrorAction SilentlyContinue
                Remove-Item -Path "C:\Windows\Prefetch\*" -Recurse -Force -ErrorAction SilentlyContinue

                Write-Host "[3/7] Emptying Recycle Bin..." -ForegroundColor Green
                Clear-RecycleBin -Force -ErrorAction SilentlyContinue

                Write-Host "[4/7] Flushing DNS Cache..." -ForegroundColor Green
                Clear-DnsClientCache

                Write-Host "[5/7] Cleaning Windows Update Cache..." -ForegroundColor Green
                Stop-Service -Name wuauserv -Force -ErrorAction SilentlyContinue
                Remove-Item -Path "C:\Windows\SoftwareDistribution\Download\*" -Recurse -Force -ErrorAction SilentlyContinue
                Start-Service -Name wuauserv -ErrorAction SilentlyContinue

                Write-Host "[6/7] Cleaning Chrome & Edge Cache..." -ForegroundColor Green
                $chromeCache = "$($ActiveUser.LocalApp)\Google\Chrome\User Data\Default\Cache\Cache_Data\*"
                $edgeCache = "$($ActiveUser.LocalApp)\Microsoft\Edge\User Data\Default\Cache\Cache_Data\*"
                if (Test-Path $chromeCache) { Remove-Item -Path $chromeCache -Recurse -Force -ErrorAction SilentlyContinue }
                if (Test-Path $edgeCache) { Remove-Item -Path $edgeCache -Recurse -Force -ErrorAction SilentlyContinue }

                Write-Host "[7/7] Octopus Cache Cleanup..." -ForegroundColor Green
                $octopusCache = "$($ActiveUser.Profile)\.octopus\cache"
                if (Test-Path $octopusCache) {
                    Remove-Item -Path "$octopusCache\*" -Recurse -Force -ErrorAction SilentlyContinue
                }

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
            "0" {
                return
            }
            "X" {
                exit
            }
            default {
                continue
            }
        }

        Write-Host ""
        $postAction = (Read-Host "Press Enter to return to Menu A, or type X to Total Exit").ToUpper()
        if ($postAction -eq "X") { exit }
    }
}

function Show-HardwareMenu {
    while ($true) {
        Clear-Host
        Write-Host "=================================================" -ForegroundColor Green
        Write-Host "     MENU B: WINDOWS 11 HARDWARE INFO TOOL" -ForegroundColor Blue
        Write-Host "      HWZ.1 By Ajay, kumarajay.in@gmail.com" -ForegroundColor Red
        Write-Host "=================================================" -ForegroundColor Green
        Write-Host " [1] PC Serial Number" -ForegroundColor Green
        Write-Host " [2] PC Brand and Model" -ForegroundColor Green
        Write-Host " [3] Windows OS Version and Build" -ForegroundColor Green
        Write-Host " [4] CPU / Processor Name" -ForegroundColor Green
        Write-Host " [5] Total RAM Capacity (GB)" -ForegroundColor Green
        Write-Host " [6] Hard Drive / SSD Serial Numbers" -ForegroundColor Green
        Write-Host " [7] SHOW ALL DETAILS AT ONCE" -ForegroundColor Green
        Write-Host " [0] Return to Main Menu" -ForegroundColor Yellow
        Write-Host " [X] Total Exit" -ForegroundColor Red
        Write-Host "=================================================" -ForegroundColor Green

        $choice = (Read-Host "Select an option (0-7 or X)").ToUpper()
        Write-Host ""

        switch ($choice) {
            "1" {
                Write-Host "--- PC Serial Number ---" -ForegroundColor Green
                (Get-CimInstance Win32_BIOS).SerialNumber
            }
            "2" {
                Write-Host "--- PC Brand and Model ---" -ForegroundColor Green
                $cs = Get-CimInstance Win32_ComputerSystem
                Write-Output "$($cs.Manufacturer) $($cs.Model)"
            }
            "3" {
                Write-Host "--- Windows OS Version ---" -ForegroundColor Green
                $os = Get-CimInstance Win32_OperatingSystem
                Write-Output "$($os.Caption) (Build $($os.BuildNumber))"
            }
            "4" {
                Write-Host "--- Processor (CPU) ---" -ForegroundColor Green
                (Get-CimInstance Win32_Processor).Name
            }
            "5" {
                Write-Host "--- Total RAM ---" -ForegroundColor Green
                $ram = [math]::Round((Get-CimInstance Win32_PhysicalMemory | Measure-Object -Property Capacity -Sum).Sum / 1GB, 2)
                Write-Output "Total RAM: $ram GB"
            }
            "6" {
                Write-Host "--- Storage Drive Serials ---" -ForegroundColor Green
                Get-CimInstance Win32_DiskDrive | Select-Object Model, SerialNumber | Format-Table -AutoSize
            }
            "7" {
                Write-Host "--- FULL SYSTEM SUMMARY ---" -ForegroundColor Green
                $bios = Get-CimInstance Win32_BIOS
                $cs = Get-CimInstance Win32_ComputerSystem
                $os = Get-CimInstance Win32_OperatingSystem
                $cpu = Get-CimInstance Win32_Processor
                $ram = [math]::Round((Get-CimInstance Win32_PhysicalMemory | Measure-Object -Property Capacity -Sum).Sum / 1GB, 2)

                [PSCustomObject]@{
                    'Serial Number' = $bios.SerialNumber
                    'Brand & Model' = "$($cs.Manufacturer) $($cs.Model)"
                    'OS Version'    = "$($os.Caption) (Build $($os.BuildNumber))"
                    'CPU'           = $cpu.Name
                    'Total RAM'     = "$ram GB"
                } | Format-List

                Write-Host "--- Storage Drives ---" -ForegroundColor Green
                Get-CimInstance Win32_DiskDrive | Select-Object Model, SerialNumber | Format-Table -AutoSize
            }
            "0" {
                return
            }
            "X" {
                exit
            }
            default {
                continue
            }
        }

        Write-Host ""
        $postAction = (Read-Host "Press Enter to return to Menu B, or type X to Total Exit").ToUpper()
        if ($postAction -eq "X") { exit }
    }
}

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
            "1" {
                Invoke-AdobeCacheCleanup
            }
            "2" {
                Invoke-VLCCacheCleanup
            }
            "3" {
                Invoke-AdobeCacheCleanup
                Write-Host ""
                Invoke-VLCCacheCleanup
            }
            "0" {
                return
            }
            "X" {
                exit
            }
            default {
                continue
            }
        }

        Write-Host ""
        $postAction = (Read-Host "Press Enter to return to Menu C, or type X to Total Exit").ToUpper()
        if ($postAction -eq "X") { exit }
    }
}

# Main Menu Loop
while ($true) {
    Clear-Host
    Write-Host "=================================================" -ForegroundColor Green
    Write-Host "         WINDOWS 11 SYSTEM UTILITY SUITE" -ForegroundColor Blue
    Write-Host "         By Ajay, kumarajay.in@gmail.com" -ForegroundColor Red
    Write-Host "         Active User: $($ActiveUser.Username)" -ForegroundColor Cyan
    Write-Host "=================================================" -ForegroundColor Green
    Write-Host " [A] PC Cleanup Tool" -ForegroundColor Green
    Write-Host " [B] Hardware Info Tool" -ForegroundColor Green
    Write-Host " [C] Advance Cleanup (Adobe & VLC)" -ForegroundColor Green
    Write-Host " [X] Total Exit" -ForegroundColor Red
    Write-Host "=================================================" -ForegroundColor Green

    $mainChoice = (Read-Host "Select a menu (A, B, C, or X)").ToUpper()

    switch ($mainChoice) {
        "A" { Show-CleanupMenu }
        "B" { Show-HardwareMenu }
        "C" { Show-AdvanceCleanupMenu }
        "X" { exit }
        default { continue }
    }
}
