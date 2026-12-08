# ============================================================================
# PC Hardware & L2/L3 Diagnostic Info Tool
# Created by Ajay (kumarajay.in@gmail.com)
# ============================================================================

$Host.UI.RawUI.WindowTitle = "PC Hardware & L2/L3 Diagnostic Tool - Created by Ajay"

function Exit-Or-Return {
    Write-Host ""
    $ans = Read-Host "Press [Enter] to go back, [M] for Main Menu, or [X] to Exit"
    if ($ans -match '^[Xx]$') { exit }
    if ($ans -match '^[Mm]$') { return "MAIN" }
    return "BACK"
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
    $exp = Read-Host "Choose an export format (or X to exit)"

    if ($exp -match '^[Xx]$') { exit }

    if ($exp -in '1','2','3') {
        $desktop = [Environment]::GetFolderPath("Desktop")
        $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
        $hostName = $env:COMPUTERNAME

        switch ($exp) {
            '1' {
                $path = "$desktop\${hostName}_Inventory_$timestamp.txt"
                $inventory | Format-List | Out-File -FilePath $path -Encoding UTF8
            }
            '2' {
                $path = "$desktop\${hostName}_Inventory_$timestamp.csv"
                $inventory | Export-Csv -Path $path -NoTypeInformation -Encoding UTF8
            }
            '3' {
                $path = "$desktop\${hostName}_Inventory_$timestamp.html"
                $css = "<style>body{font-family:Segoe UI,Arial,sans-serif;margin:20px;background:#f9f9f9;}h2{color:#1b5e20;}table{border-collapse:collapse;width:100%;background:#fff;}th,td{border:1px solid #ccc;padding:10px;text-align:left;vertical-align:top;}th{background-color:#2e7d32;color:white;width:220px;}</style>"
                $inventory | ConvertTo-Html -Title "$hostName - System Inventory" -Head $css -PreContent "<h2>System Hardware, Software & L2/L3 Diagnostic Report ($hostName)</h2>" | Out-File -FilePath $path -Encoding UTF8
            }
        }
        Write-Host "Successfully exported to: $path" -ForegroundColor Green
    }
}

# ============================================================================
# SUB-MENU A: BASIC INFORMATION (L1)
# ============================================================================
function Show-MenuA {
    while ($true) {
        Clear-Host
        Write-Host "==========================================================" -ForegroundColor Cyan
        Write-Host "            MENU A: BASIC INFORMATION (L1)" -ForegroundColor Cyan
        Write-Host "==========================================================" -ForegroundColor Cyan
        Write-Host " [1] PC Serial Number"
        Write-Host " [2] PC Brand and Model"
        Write-Host " [3] Windows OS Version and Build"
        Write-Host " [4] CPU / Processor Name"
        Write-Host " [5] Total RAM Capacity (GB)"
        Write-Host " [6] HDD / SSD & Local Drive Space"
        Write-Host " [7] Peripherals (KBD, Mouse, Monitor, Cam, Audio)"
        Write-Host " [8] Network, Hostname, Printers & Attached Devices"
        Write-Host " [9] Installed Software"
        Write-Host " [10] Full Inventory & Export (TXT / CSV / HTML)"
        Write-Host "----------------------------------------------------------"
        Write-Host " [M] Back to Main Menu        [X] Exit Program" -ForegroundColor Yellow
        Write-Host "=========================================================="

        $subA = Read-Host "Select an option from Menu A"

        switch ($subA.ToUpper()) {
            '1' {
                (Get-CimInstance Win32_BIOS).SerialNumber
            }
            '2' {
                $cs = Get-CimInstance Win32_ComputerSystem
                "$($cs.Manufacturer) $($cs.Model)"
            }
            '3' {
                $os = Get-CimInstance Win32_OperatingSystem
                "$($os.Caption) (Build $($os.BuildNumber))"
            }
            '4' {
                (Get-CimInstance Win32_Processor).Name
            }
            '5' {
                $ram = [math]::Round((Get-CimInstance Win32_PhysicalMemory | Measure-Object Capacity -Sum).Sum / 1GB, 2)
                "Total RAM: $ram GB"
            }
            '6' {
                Write-Host "`n--- Physical HDD / SSD Drives ---" -ForegroundColor Cyan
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
            '7' {
                Write-Host "`n--- Keyboards ---" -ForegroundColor Cyan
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
            '8' {
                Write-Host "`n--- Hostname & Domain ---" -ForegroundColor Cyan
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
            '9' {
                Write-Host "`n--- Installed Software ---" -ForegroundColor Cyan
                $apps = Get-InstalledSoftware
                $apps | Format-Table -AutoSize
                Write-Host "Total Installed Programs: $($apps.Count)" -ForegroundColor Yellow
            }
            '10' {
                Export-InventoryReport
            }
            'M' {
                return
            }
            'X' {
                exit
            }
            default {
                Write-Host "Invalid option. Please try again." -ForegroundColor Red
            }
        }

        if ((Exit-Or-Return) -eq "MAIN") { return }
    }
}

# ============================================================================
# SUB-MENU B: ADVANCED DIAGNOSTICS (L2 & L3)
# ============================================================================
function Show-MenuB {
    while ($true) {
        Clear-Host
        Write-Host "==========================================================" -ForegroundColor Magenta
        Write-Host "         MENU B: ADVANCED DIAGNOSTICS (L2 & L3)" -ForegroundColor Magenta
        Write-Host "==========================================================" -ForegroundColor Magenta
        Write-Host " [1] System Health, Uptime, Pending Reboot & Battery"
        Write-Host " [2] Security Posture (BitLocker, TPM, Defender, Firewall)"
        Write-Host " [3] Advanced Hardware (BIOS Date, GPU, RAM Slots, SMART)"
        Write-Host " [4] Advanced Network (MACs, Wi-Fi Signal, Mapped Drives)"
        Write-Host " [5] Domain / Entra ID (Azure AD) Join & Trust Status"
        Write-Host " [6] L3 Diagnostics: Critical/Error Logs & BSOD Dumps"
        Write-Host " [7] L3 Diagnostics: Top Processes, Stopped Services & Patches"
        Write-Host " [8] Full L1-L3 Inventory & Export (TXT / CSV / HTML)"
        Write-Host "----------------------------------------------------------"
        Write-Host " [M] Back to Main Menu        [X] Exit Program" -ForegroundColor Yellow
        Write-Host "=========================================================="

        $subB = Read-Host "Select an option from Menu B"

        switch ($subB.ToUpper()) {
            '1' {
                Write-Host "`n--- Uptime & Reboot Status ---" -ForegroundColor Cyan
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
            '2' {
                Write-Host "`n--- TPM Status ---" -ForegroundColor Cyan
                Get-Tpm -ErrorAction SilentlyContinue | Select-Object TpmPresent, TpmReady, TpmEnabled, TpmActivated | Format-List

                Write-Host "--- BitLocker Encryption Status ---" -ForegroundColor Cyan
                try {
                    Get-BitLockerVolume -ErrorAction Stop | Select-Object MountPoint, VolumeStatus, EncryptionPercentage, ProtectionStatus | Format-Table -AutoSize
                } catch {
                    Write-Host "BitLocker info requires Administrator privileges or is unavailable." -ForegroundColor Yellow
                }

                Write-Host "--- Windows Defender & Firewall ---" -ForegroundColor Cyan
                Get-MpComputerStatus -ErrorAction SilentlyContinue | Select-Object AntivirusEnabled, RealTimeProtectionEnabled, AntivirusSignatureLastUpdated | Format-List
                Get-NetFirewallProfile | Select-Object Name, Enabled | Format-Table -AutoSize
            }
            '3' {
                Write-Host "`n--- BIOS & Motherboard Details ---" -ForegroundColor Cyan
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
            '4' {
                Write-Host "`n--- Physical Network Adapters & MAC Addresses ---" -ForegroundColor Cyan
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
            '5' {
                Write-Host "`n--- Domain Secure Channel Test ---" -ForegroundColor Cyan
                try {
                    $trust = Test-ComputerSecureChannel -ErrorAction Stop
                    Write-Host "Domain Trust Healthy: $trust" -ForegroundColor Green
                } catch {
                    Write-Host "Not domain-joined or Domain Controller unreachable." -ForegroundColor Yellow
                }

                Write-Host "`n--- Entra ID (Azure AD) / Device Registration Status ---" -ForegroundColor Cyan
                dsregcmd /status | Select-String "AzureAdJoined|EnterpriseJoined|DomainJoined|DeviceId|TenantName|WamDefaultSet"
            }
            '6' {
                Write-Host "`n--- Last 15 Critical / Error Events (System & Application) ---" -ForegroundColor Cyan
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
            '7' {
                Write-Host "`n--- Top 10 Memory-Consuming Processes ---" -ForegroundColor Cyan
                Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 10 Name, Id, @{N='RAM(MB)';E={[math]::Round($_.WorkingSet64/1MB,1)}}, @{N='CPU(s)';E={[math]::Round($_.CPU,1)}} | Format-Table -AutoSize

                Write-Host "--- Stopped Automatic Services ---" -ForegroundColor Cyan
                Get-Service | Where-Object { $_.StartType -eq 'Automatic' -and $_.Status -ne 'Running' } |
                Select-Object Name, DisplayName, Status | Format-Table -AutoSize

                Write-Host "--- Last 10 Installed Windows Updates (Hotfixes) ---" -ForegroundColor Cyan
                Get-HotFix -ErrorAction SilentlyContinue | Sort-Object InstalledOn -Descending | Select-Object -First 10 HotFixID, Description, InstalledOn | Format-Table -AutoSize
            }
            '8' {
                Export-InventoryReport
            }
            'M' {
                return
            }
            'X' {
                exit
            }
            default {
                Write-Host "Invalid option. Please try again." -ForegroundColor Red
            }
        }

        if ((Exit-Or-Return) -eq "MAIN") { return }
    }
}

# ============================================================================
# MAIN ENTRY MENU
# ============================================================================
while ($true) {
    Clear-Host
    Write-Host "==========================================================" -ForegroundColor Green
    Write-Host "       SYSTEM HARDWARE & L2/L3 DIAGNOSTIC TOOL" -ForegroundColor Green
    Write-Host "       PSZ.2 By Ajay | kumarajay.in@gmail.com" -ForegroundColor Red
    Write-Host "==========================================================" -ForegroundColor Green
    Write-Host ""
    Write-Host " [A] Basic Information (L1 Hardware, Peripherals & Software)" -ForegroundColor Cyan
    Write-Host " [B] Advanced Information (L2/L3 Health, Security & Logs)" -ForegroundColor Magenta
    Write-Host ""
    Write-Host " [X] Exit Program" -ForegroundColor Yellow
    Write-Host "=========================================================="

    $mainChoice = Read-Host "Select a Main Menu (A, B, or X)"

    switch ($mainChoice.ToUpper()) {
        'A' { Show-MenuA }
        'B' { Show-MenuB }
        'X' { exit }
        default {
            Write-Host "Invalid selection. Please enter A, B, or X." -ForegroundColor Red
            Start-Sleep -Seconds 1
        }
    }
}
