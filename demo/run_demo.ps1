<#
.SYNOPSIS
  ClockAI demo: starts the backend (in-memory DB, demo accounts) and the app, with one command.

.DESCRIPTION
  1. Creates backend\.venv and installs dependencies on first run (CPU-only PyTorch).
  2. Starts the FastAPI backend and waits until it is healthy.
  3. Runs the Flutter app on a running Android emulator, or in Chrome.
  Quitting the app (press q, or Ctrl+C) also stops the backend.

.PARAMETER Target
  auto (default) | android | chrome | backend

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File demo\run_demo.ps1
  powershell -ExecutionPolicy Bypass -File demo\run_demo.ps1 -Target chrome
#>
param(
    [ValidateSet('auto', 'android', 'chrome', 'backend')]
    [string]$Target = 'auto',
    [int]$Port = 8000
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Backend = Join-Path $Root 'backend'
$Mobile = Join-Path $Root 'mobile'
$EnvFile = Join-Path $PSScriptRoot '.env.demo'
$LogDir = Join-Path $PSScriptRoot '.logs'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null

function Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Info($msg) { Write-Host "    $msg" -ForegroundColor Gray }
function Fail($msg) { Write-Host "`n[x] $msg" -ForegroundColor Red; exit 1 }

function Test-Health {
    try {
        $r = Invoke-WebRequest -Uri "http://127.0.0.1:$Port/health" -UseBasicParsing -TimeoutSec 2
        return $r.Content -match 'ClockAI'
    } catch { return $false }
}

# ---------------------------------------------------------------- Python env
Step 'Backend environment'
$python = Get-Command python -ErrorAction SilentlyContinue
if (-not $python) { Fail 'Python 3.11+ is required (https://www.python.org/downloads/).' }
$pyVersion = & python -c "import sys; print('%d.%d' % sys.version_info[:2])"
if ([version]$pyVersion -lt [version]'3.11') { Fail "Python 3.11+ is required (found $pyVersion)." }

$Venv = Join-Path $Backend '.venv'
$Py = Join-Path $Venv 'Scripts\python.exe'
if (-not (Test-Path $Py)) {
    Info "creating virtual environment (Python $pyVersion)"
    & python -m venv $Venv
}

$Requirements = Join-Path $Backend 'requirements.txt'
$Stamp = Join-Path $Venv '.clockai-requirements'
$ReqHash = (Get-FileHash $Requirements -Algorithm SHA256).Hash
$Installed = if (Test-Path $Stamp) { Get-Content $Stamp -Raw } else { '' }
if ($Installed.Trim() -ne $ReqHash) {
    Info 'installing dependencies - first run takes a few minutes'
    & $Py -m pip install --quiet --upgrade pip
    & $Py -m pip install --quiet torch torchvision --index-url https://download.pytorch.org/whl/cpu
    if ($LASTEXITCODE -ne 0) { Fail 'PyTorch installation failed.' }
    & $Py -m pip install --quiet -r $Requirements
    if ($LASTEXITCODE -ne 0) { Fail 'Dependency installation failed.' }
    Set-Content -Path $Stamp -Value $ReqHash
} else {
    Info 'dependencies up to date'
}

& $Py -c "import torch, fastapi, shap" 2>$null
if ($LASTEXITCODE -ne 0) {
    Fail "backend\.venv looks broken (common when the project lives in a OneDrive folder with files 'online-only'). Delete backend\.venv and run this script again."
}

# ---------------------------------------------------------------- Backend
$BackendProc = $null
if (Test-Health) {
    Step "Backend already running on port $Port - reusing it"
} else {
    Step 'Starting backend'
    $BackendProc = Start-Process -FilePath $Py -WorkingDirectory $Backend -PassThru -NoNewWindow `
        -ArgumentList @('-m', 'uvicorn', 'app.main:app', '--host', '0.0.0.0', '--port', "$Port", '--env-file', "`"$EnvFile`"") `
        -RedirectStandardOutput (Join-Path $LogDir 'backend.out.log') `
        -RedirectStandardError (Join-Path $LogDir 'backend.log')
    $deadline = (Get-Date).AddMinutes(5)
    while (-not (Test-Health)) {
        if ($BackendProc.HasExited) { Fail "Backend stopped during start-up. See $LogDir\backend.log" }
        if ((Get-Date) -gt $deadline) { Fail "Backend did not become healthy. See $LogDir\backend.log" }
        Start-Sleep -Seconds 2
    }
    Info "API ready on http://localhost:$Port  (docs: http://localhost:$Port/docs)"
}

Write-Host ''
Write-Host '    Demo accounts (password Demo1234):' -ForegroundColor White
Write-Host '      doctor@clockai.demo   user@clockai.demo   admin@clockai.demo' -ForegroundColor White

try {
    if ($Target -eq 'backend') {
        Step 'Backend only - press Ctrl+C to stop'
        while ($true) { Start-Sleep -Seconds 3600 }
    }

    # ------------------------------------------------------------ App
    $flutter = Get-Command flutter -ErrorAction SilentlyContinue
    if (-not $flutter) {
        Step 'Flutter not found - running the backend only'
        Info 'Install Flutter (https://docs.flutter.dev/get-started/install) to launch the app.'
        Info "Meanwhile, try the API at http://localhost:$Port/docs  - press Ctrl+C to stop."
        while ($true) { Start-Sleep -Seconds 3600 }
    }

    Push-Location $Mobile
    Step 'Preparing the app'
    & flutter pub get | Out-Null

    $device = $null
    if ($Target -ne 'chrome') {
        $devices = (& flutter devices --machine 2>$null | Out-String | ConvertFrom-Json)
        $device = $devices | Where-Object { $_.targetPlatform -like 'android*' } | Select-Object -First 1
        if (-not $device -and $Target -eq 'android') {
            $emulators = & flutter emulators 2>$null | Select-String -Pattern '^\s*(\S+)\s+.*android' | ForEach-Object { $_.Matches[0].Groups[1].Value }
            if (-not $emulators) { Fail 'No Android emulator found. Create one in Android Studio (Device Manager) or use -Target chrome.' }
            Info "booting emulator $($emulators[0])"
            & flutter emulators --launch $emulators[0] | Out-Null
            $deadline = (Get-Date).AddMinutes(4)
            while (-not $device -and (Get-Date) -lt $deadline) {
                Start-Sleep -Seconds 5
                $devices = (& flutter devices --machine 2>$null | Out-String | ConvertFrom-Json)
                $device = $devices | Where-Object { $_.targetPlatform -like 'android*' } | Select-Object -First 1
            }
            if (-not $device) { Fail 'The emulator did not come online.' }
        }
    }

    $defines = @('--dart-define=DEMO_MODE=true')
    if ($device) {
        $apiUrl = if ($device.emulator) { "http://10.0.2.2:$Port" } else {
            $ip = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254*' } | Select-Object -First 1).IPAddress
            "http://${ip}:$Port"
        }
        Step "Launching ClockAI on $($device.name)  (API: $apiUrl)"
        & flutter run -d $device.id "--dart-define=API_BASE_URL=$apiUrl" @defines
    } else {
        Step "Launching ClockAI in Chrome  (API: http://localhost:$Port)"
        Info 'Tip: open DevTools (F12) and toggle the device toolbar for a phone-sized view.'
        & flutter run -d chrome --web-port 8080 "--dart-define=API_BASE_URL=http://localhost:$Port" @defines
    }
} finally {
    if ((Get-Location).Path -eq $Mobile) { Pop-Location }
    if ($BackendProc -and -not $BackendProc.HasExited) {
        Write-Host "`n==> Stopping backend" -ForegroundColor Cyan
        Stop-Process -Id $BackendProc.Id -Force -ErrorAction SilentlyContinue
    }
}
