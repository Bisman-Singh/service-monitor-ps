<#
.SYNOPSIS
    Monitors specified Windows services and attempts to restart them on failure.

.DESCRIPTION
    Monitor-Services.ps1 reads a JSON configuration file listing services to monitor.
    It periodically checks their status, logs events, and optionally attempts to restart
    failed services with configurable retry limits.

.PARAMETER ConfigPath
    Path to the services.json configuration file.

.PARAMETER Interval
    Monitoring interval in seconds. Default: 60.

.PARAMETER MaxRetries
    Maximum restart attempts per service per monitoring cycle. Default: 3.

.PARAMETER LogPath
    Path to the log file. Default: ./service-monitor.log.

.PARAMETER Help
    Display help information.

.EXAMPLE
    .\Monitor-Services.ps1 -ConfigPath .\services.json

.EXAMPLE
    .\Monitor-Services.ps1 -ConfigPath .\services.json -Interval 30 -MaxRetries 5

.EXAMPLE
    .\Monitor-Services.ps1 -ConfigPath .\services.json -LogPath C:\Logs\monitor.log
#>

[CmdletBinding()]
param(
    [string]$ConfigPath = "",
    [int]$Interval = 0,
    [int]$MaxRetries = 0,
    [string]$LogPath = "",
    [switch]$Help
)

# ─── Help ────────────────────────────────────────────────────────────────────────
if ($Help) {
    @"
Monitor-Services.ps1 - Service Monitoring and Auto-Restart Tool

USAGE:
    .\Monitor-Services.ps1 [-ConfigPath <path>] [-Interval <seconds>] [-MaxRetries <n>] [-LogPath <path>] [-Help]

PARAMETERS:
    -ConfigPath   Path to services.json config file (required)
    -Interval     Check interval in seconds (default: from config or 60)
    -MaxRetries   Max restart attempts per cycle (default: from config or 3)
    -LogPath      Path to log file (default: from config or ./service-monitor.log)
    -Help         Show this help message

CONFIG FILE FORMAT (services.json):
    {
        "services": [
            { "name": "ServiceName", "displayName": "Friendly Name", "restartOnFailure": true }
        ],
        "settings": {
            "defaultInterval": 60,
            "defaultMaxRetries": 3,
            "defaultLogPath": "./service-monitor.log"
        }
    }

EXAMPLES:
    .\Monitor-Services.ps1 -ConfigPath .\services.json
    .\Monitor-Services.ps1 -ConfigPath .\services.json -Interval 30
"@
    exit 0
}

# ─── Functions ───────────────────────────────────────────────────────────────────

function Write-Log {
    <#
    .SYNOPSIS
        Writes a timestamped message to both console and log file.
    #>
    param(
        [string]$Message,
        [ValidateSet("INFO", "WARN", "ERROR", "SUCCESS")]
        [string]$Level = "INFO"
    )

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logLine = "[$timestamp] [$Level] $Message"

    # Console color
    switch ($Level) {
        "INFO"    { Write-Host $logLine -ForegroundColor Cyan }
        "WARN"    { Write-Host $logLine -ForegroundColor Yellow }
        "ERROR"   { Write-Host $logLine -ForegroundColor Red }
        "SUCCESS" { Write-Host $logLine -ForegroundColor Green }
    }

    # File logging
    if ($script:LogFilePath) {
        try {
            $logDir = Split-Path -Path $script:LogFilePath -Parent
            if ($logDir -and -not (Test-Path $logDir)) {
                New-Item -ItemType Directory -Path $logDir -Force | Out-Null
            }
            Add-Content -Path $script:LogFilePath -Value $logLine -ErrorAction SilentlyContinue
        }
        catch {
            # Silently continue if log write fails
        }
    }
}

function Test-ServiceExists {
    <#
    .SYNOPSIS
        Checks if a Windows service exists.
    #>
    param([string]$ServiceName)

    try {
        $svc = Get-Service -Name $ServiceName -ErrorAction Stop
        return $true
    }
    catch {
        return $false
    }
}

function Get-ServiceState {
    <#
    .SYNOPSIS
        Gets the current state of a service.
    #>
    param([string]$ServiceName)

    try {
        $svc = Get-Service -Name $ServiceName -ErrorAction Stop
        return $svc.Status.ToString()
    }
    catch {
        return "NotFound"
    }
}

function Restart-MonitoredService {
    <#
    .SYNOPSIS
        Attempts to restart a service with retry logic.
    #>
    param(
        [string]$ServiceName,
        [string]$DisplayName,
        [int]$MaxAttempts
    )

    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        Write-Log "Attempting to restart '$DisplayName' ($ServiceName) - Attempt $attempt/$MaxAttempts" -Level "WARN"

        try {
            Restart-Service -Name $ServiceName -Force -ErrorAction Stop
            Start-Sleep -Seconds 5  # Wait for service to start

            $state = Get-ServiceState -ServiceName $ServiceName
            if ($state -eq "Running") {
                Write-Log "Successfully restarted '$DisplayName' ($ServiceName)" -Level "SUCCESS"
                return $true
            }
            else {
                Write-Log "Service '$DisplayName' is in state '$state' after restart attempt $attempt" -Level "WARN"
            }
        }
        catch {
            Write-Log "Failed to restart '$DisplayName' ($ServiceName): $_" -Level "ERROR"
        }

        if ($attempt -lt $MaxAttempts) {
            $waitSeconds = $attempt * 5  # Increasing backoff
            Write-Log "Waiting ${waitSeconds}s before retry..." -Level "INFO"
            Start-Sleep -Seconds $waitSeconds
        }
    }

    Write-Log "FAILED to restart '$DisplayName' ($ServiceName) after $MaxAttempts attempts" -Level "ERROR"
    return $false
}

# ─── Validate config ─────────────────────────────────────────────────────────────
if ([string]::IsNullOrWhiteSpace($ConfigPath)) {
    # Try default location
    $ConfigPath = Join-Path $PSScriptRoot "services.json"
    if (-not (Test-Path $ConfigPath)) {
        Write-Error "No config file specified and default services.json not found. Use -ConfigPath."
        exit 1
    }
}

if (-not (Test-Path $ConfigPath)) {
    Write-Error "Config file not found: $ConfigPath"
    exit 1
}

# ─── Load config ─────────────────────────────────────────────────────────────────
try {
    $config = Get-Content -Path $ConfigPath -Raw | ConvertFrom-Json
}
catch {
    Write-Error "Failed to parse config file: $_"
    exit 1
}

if (-not $config.services -or $config.services.Count -eq 0) {
    Write-Error "No services defined in config file."
    exit 1
}

# Apply defaults from config, overridden by command-line parameters
$settings = $config.settings

if ($Interval -eq 0) {
    $Interval = if ($settings.defaultInterval) { $settings.defaultInterval } else { 60 }
}

if ($MaxRetries -eq 0) {
    $MaxRetries = if ($settings.defaultMaxRetries) { $settings.defaultMaxRetries } else { 3 }
}

if ([string]::IsNullOrWhiteSpace($LogPath)) {
    $LogPath = if ($settings.defaultLogPath) { $settings.defaultLogPath } else { "./service-monitor.log" }
}

$script:LogFilePath = $LogPath

# ─── Display configuration ───────────────────────────────────────────────────────
Write-Host ""
Write-Host "=============================" -ForegroundColor Green
Write-Host "  Service Monitor" -ForegroundColor Green
Write-Host "=============================" -ForegroundColor Green
Write-Host ""
Write-Log "Starting service monitor" -Level "INFO"
Write-Log "Config: $ConfigPath" -Level "INFO"
Write-Log "Log file: $LogPath" -Level "INFO"
Write-Log "Interval: ${Interval}s" -Level "INFO"
Write-Log "Max retries: $MaxRetries" -Level "INFO"
Write-Log "Services to monitor: $($config.services.Count)" -Level "INFO"
Write-Host ""

# List monitored services
foreach ($svc in $config.services) {
    $exists = Test-ServiceExists -ServiceName $svc.name
    $status = if ($exists) { "Found" } else { "NOT FOUND" }
    $restart = if ($svc.restartOnFailure) { "auto-restart" } else { "monitor only" }
    $level = if ($exists) { "INFO" } else { "WARN" }
    Write-Log "  $($svc.displayName) ($($svc.name)) - $status - $restart" -Level $level
}
Write-Host ""

# ─── Track restart attempts per service ──────────────────────────────────────────
$restartTracker = @{}
foreach ($svc in $config.services) {
    $restartTracker[$svc.name] = 0
}

# ─── Main monitoring loop ────────────────────────────────────────────────────────
Write-Log "Entering monitoring loop (Ctrl+C to stop)..." -Level "INFO"
Write-Host ""

$cycleCount = 0

try {
    while ($true) {
        $cycleCount++
        Write-Log "--- Monitoring cycle #$cycleCount ---" -Level "INFO"

        $allHealthy = $true

        foreach ($svc in $config.services) {
            $state = Get-ServiceState -ServiceName $svc.name

            switch ($state) {
                "Running" {
                    Write-Log "[OK] $($svc.displayName) ($($svc.name)) - Running" -Level "SUCCESS"
                    # Reset retry counter on success
                    $restartTracker[$svc.name] = 0
                }
                "Stopped" {
                    $allHealthy = $false
                    Write-Log "[DOWN] $($svc.displayName) ($($svc.name)) - Stopped" -Level "ERROR"

                    if ($svc.restartOnFailure) {
                        $attempts = $restartTracker[$svc.name]
                        if ($attempts -lt $MaxRetries) {
                            $success = Restart-MonitoredService -ServiceName $svc.name -DisplayName $svc.displayName -MaxAttempts 1
                            $restartTracker[$svc.name] = $attempts + 1

                            if (-not $success) {
                                Write-Log "Restart attempt $($attempts + 1)/$MaxRetries failed for $($svc.displayName)" -Level "ERROR"
                            }
                        }
                        else {
                            Write-Log "Max retries ($MaxRetries) exhausted for $($svc.displayName). Manual intervention required." -Level "ERROR"
                        }
                    }
                    else {
                        Write-Log "Auto-restart disabled for $($svc.displayName). Monitor only." -Level "WARN"
                    }
                }
                "NotFound" {
                    Write-Log "[MISSING] $($svc.displayName) ($($svc.name)) - Service not found on system" -Level "WARN"
                }
                default {
                    $allHealthy = $false
                    Write-Log "[WARN] $($svc.displayName) ($($svc.name)) - State: $state" -Level "WARN"
                }
            }
        }

        if ($allHealthy) {
            Write-Log "All monitored services are healthy." -Level "SUCCESS"
        }

        Write-Log "Next check in ${Interval}s..." -Level "INFO"
        Write-Host ""
        Start-Sleep -Seconds $Interval
    }
}
catch {
    # Handle Ctrl+C gracefully
    if ($_.Exception.GetType().Name -eq "PipelineStoppedException" -or
        $_.Exception -is [System.Management.Automation.PipelineStoppedException]) {
        Write-Host ""
        Write-Log "Monitor stopped by user." -Level "INFO"
    }
    else {
        Write-Log "Monitor encountered an error: $_" -Level "ERROR"
    }
}
finally {
    Write-Log "Service monitor shutting down." -Level "INFO"
    Write-Host ""
    Write-Host "Monitor stopped. Log file: $LogPath" -ForegroundColor Yellow
}
