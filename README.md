# Service Monitor

A PowerShell script that monitors Windows services at configurable intervals, detects failures, and automatically attempts to restart them with retry limits.

## Features

- Monitors multiple services defined in a JSON config file
- Periodic health checks at configurable intervals
- Automatic restart on failure with configurable retry limits
- Per-service restart toggle (monitor-only vs auto-restart)
- Increasing backoff between retry attempts
- Comprehensive logging to file and console
- Graceful shutdown on Ctrl+C
- Color-coded console output

## Requirements

- PowerShell 5.1+ (Windows)
- Administrator privileges (required for service restart operations)

## Usage

```powershell
# Monitor with default config
.\Monitor-Services.ps1 -ConfigPath .\services.json

# Custom interval and retries
.\Monitor-Services.ps1 -ConfigPath .\services.json -Interval 30 -MaxRetries 5

# Custom log path
.\Monitor-Services.ps1 -ConfigPath .\services.json -LogPath C:\Logs\monitor.log

# Show help
.\Monitor-Services.ps1 -Help
```

### Parameters

| Parameter | Description |
|-----------|-------------|
| `-ConfigPath` | Path to services.json configuration file |
| `-Interval` | Check interval in seconds (default: from config or 60) |
| `-MaxRetries` | Max restart attempts per cycle (default: from config or 3) |
| `-LogPath` | Log file path (default: from config or `./service-monitor.log`) |
| `-Help` | Show help information |

## Configuration

Edit `services.json`:

```json
{
    "services": [
        {
            "name": "Spooler",
            "displayName": "Print Spooler",
            "restartOnFailure": true
        },
        {
            "name": "BITS",
            "displayName": "Background Intelligent Transfer Service",
            "restartOnFailure": false
        }
    ],
    "settings": {
        "defaultInterval": 60,
        "defaultMaxRetries": 3,
        "defaultLogPath": "./service-monitor.log"
    }
}
```

| Field | Description |
|-------|-------------|
| `name` | Windows service name (as shown in `services.msc`) |
| `displayName` | Friendly name for logs and display |
| `restartOnFailure` | `true` to auto-restart, `false` for monitor-only |

## Sample Output

```
=============================
  Service Monitor
=============================

[2026-04-18 10:00:00] [INFO] Starting service monitor
[2026-04-18 10:00:00] [INFO] Services to monitor: 4

--- Monitoring cycle #1 ---
[2026-04-18 10:00:00] [SUCCESS] [OK] Print Spooler (Spooler) - Running
[2026-04-18 10:00:00] [ERROR] [DOWN] Windows Update (wuauserv) - Stopped
[2026-04-18 10:00:00] [WARN] Attempting to restart 'Windows Update' - Attempt 1/3
[2026-04-18 10:00:06] [SUCCESS] Successfully restarted 'Windows Update'
[2026-04-18 10:00:06] [SUCCESS] [OK] Windows Time (W32Time) - Running
[2026-04-18 10:00:06] [SUCCESS] All monitored services are healthy.
[2026-04-18 10:00:06] [INFO] Next check in 60s...
```



<sub><sup>Originally developed and tested locally during learning. Later organized and pushed to GitHub for portfolio visibility.</sup></sub>
