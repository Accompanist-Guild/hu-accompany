# Runs every local check for the project and prints a pass/fail line for each.
#   powershell -ExecutionPolicy Bypass -File Setup\check_everything.ps1
# A failing step doesn't stop the others. Steps whose tool isn't installed are skipped and say so.
# The backend tests need Postgres: if nothing answers on localhost:5432 the script starts the
# docker-compose postgres service (Docker Desktop must be running).

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'  # Test-NetConnection's progress bar floods redirected output
$Root = Split-Path -Parent $PSScriptRoot

# Where each part of the project lives (relative to the repo root).
$BackendDir   = Join-Path $Root 'Backend'
$AppDir       = Join-Path $Root 'Frontend\app'
$NativeFfiDir = Join-Path $Root 'Setup\Engine\native_ffi'
$WebEngineDir = Join-Path $Root 'Setup\Engine\web_engine'

$results = [System.Collections.Generic.List[object]]::new()

function Step($name, $dir, [scriptblock]$body) {
    Write-Host "`n=== $name ===" -ForegroundColor Cyan
    Push-Location $dir
    try {
        $global:LASTEXITCODE = 0
        & $body
        $ok = ($LASTEXITCODE -eq 0)
    } catch {
        Write-Host $_ -ForegroundColor Red
        $ok = $false
    } finally {
        Pop-Location
    }
    $results.Add([pscustomobject]@{ Step = $name; Result = $(if ($ok) { 'PASS' } else { 'FAIL' }) })
}

function Skip($name, $why) {
    Write-Host "`n=== $name === skipped: $why" -ForegroundColor Yellow
    $results.Add([pscustomobject]@{ Step = $name; Result = "SKIP ($why)" })
}

function Have($cmd) { [bool](Get-Command $cmd -ErrorAction SilentlyContinue) }

# ---------------------------------------------------------------- Backend
$py = Join-Path $BackendDir '.venv\Scripts\python.exe'
if (-not (Test-Path $py)) { $py = 'python' }

$pgUp = Test-NetConnection localhost -Port 5432 -InformationLevel Quiet -WarningAction SilentlyContinue
if (-not $pgUp -and (Have docker)) {
    Write-Host 'Starting the local postgres container (docker compose up -d postgres)...'
    Push-Location $BackendDir
    docker compose up -d postgres 2>&1 | Out-Host
    Pop-Location
    for ($i = 0; $i -lt 30 -and -not $pgUp; $i++) {
        Start-Sleep -Seconds 2
        $pgUp = Test-NetConnection localhost -Port 5432 -InformationLevel Quiet -WarningAction SilentlyContinue
    }
    Start-Sleep -Seconds 3  # the port opens a moment before postgres accepts logins
}

Step 'backend: manage.py check' $BackendDir { & $py manage.py check }
Step 'backend: no model changes missing a migration' $BackendDir { & $py manage.py makemigrations --check --dry-run }
if ($pgUp) {
    # Passes only when the local DB is fully migrated and the code expects no new tables. On a fresh
    # DB run `manage.py migrate` once first. After a folder move or rename this must still pass:
    # a changed app label would show up here as migrations to apply (new tables).
    Step 'backend: migrate --plan shows nothing to apply' $BackendDir {
        $plan = & $py manage.py migrate --plan 2>&1 | Out-String
        Write-Host $plan
        $global:LASTEXITCODE = $(if ($plan -match 'No planned migration operations') { 0 } else { 1 })
    }
    Step 'backend: manage.py test' $BackendDir { & $py manage.py test --noinput }
} else {
    Skip 'backend: migrate --plan (local DB)' 'postgres not reachable on localhost:5432'
    Skip 'backend: manage.py test' 'postgres not reachable on localhost:5432'
}
Step 'backend: pytest (hum engine)' $BackendDir { & $py -m pytest -q }

# ---------------------------------------------------------------- App
if (Have flutter) {
    # A local Flutter newer than the one CI pins re-resolves pubspec.lock and reorders the generated
    # plugin files. Those changes are put back afterwards, unless the files were already edited.
    $generated = @('pubspec.lock', 'macos/Flutter/GeneratedPluginRegistrant.swift', 'windows/flutter')
    Push-Location $AppDir
    $alreadyEdited = [bool](git status --porcelain -- $generated)
    Pop-Location

    Step 'app: flutter pub get' $AppDir { flutter pub get }
    Step 'app: flutter analyze' $AppDir { flutter analyze --no-fatal-infos }
    Step 'app: flutter test' $AppDir { flutter test }

    if (-not $alreadyEdited) {
        Push-Location $AppDir
        git checkout -- $generated 2>$null
        Pop-Location
    }
} else {
    Skip 'app: flutter' 'flutter not installed'
}

# ---------------------------------------------------------------- Engine
if (Have cargo) {
    Step 'engine: cargo test (native_ffi)' $NativeFfiDir { cargo test }
    $wasm = (rustup target list --installed 2>$null) -contains 'wasm32-unknown-unknown'
    if ($wasm) {
        Step 'engine: cargo check wasm (web_engine)' $WebEngineDir {
            $env:RUSTFLAGS = '--cfg getrandom_backend="wasm_js"'
            cargo check --target wasm32-unknown-unknown
            Remove-Item Env:RUSTFLAGS
        }
    } else {
        Skip 'engine: cargo check wasm (web_engine)' 'wasm32-unknown-unknown target not installed'
    }
} else {
    Skip 'engine: cargo' 'Rust (cargo) not installed'
}

# ---------------------------------------------------------------- Summary
Write-Host "`n=== Summary ===" -ForegroundColor Cyan
$results | Format-Table -AutoSize | Out-Host
if ($results.Result -contains 'FAIL') { exit 1 } else { exit 0 }
