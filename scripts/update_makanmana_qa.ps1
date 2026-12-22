<#
  update_makanmana_qa.ps1  -  MakanMana QA side-by-side dev loop.

  Builds the CURRENT working-tree source into the QA flavor
  (applicationId com.makanmana.apps.qa, label "MakanMana QA") and
  installs + launches it on the connected physical device, WITHOUT
  touching the production app (com.makanmana.apps) or its data.

  Repeat this after each code change: edit -> run this -> review on phone.

  Safe by construction. This script NEVER:
    - uninstalls com.makanmana.apps (production)
    - clears production or QA app data (no `pm clear`, no `-d`)
    - builds an AAB
    - uploads to Google Play
    - deploys Firebase (functions / rules / storage / remote config)
    - runs git reset / clean / checkout / stash
#>

$ErrorActionPreference = 'Stop'

# Repo root = parent of this script's /scripts directory.
$RepoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $RepoRoot

$QaPackage = 'com.makanmana.apps.qa'
$Apk = Join-Path $RepoRoot 'build\app\outputs\flutter-apk\app-qa-debug.apk'

function Resolve-Adb {
    $cmd = Get-Command adb -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $default = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe'
    if (Test-Path $default) { return $default }
    throw 'adb not found on PATH or in the default Android SDK location.'
}
$Adb = Resolve-Adb

# 1) Verify a physical device is connected and authorised.
Write-Host '==> Checking for a connected device...' -ForegroundColor Cyan
$connected = & $Adb devices | Select-String -Pattern "`tdevice$"
if (-not $connected) {
    throw 'No authorised Android device connected (check cable / USB debugging).'
}
$serial = $connected[0].ToString().Split("`t")[0]
Write-Host "    device: $serial"

# Informational safety note: production stays installed and untouched.
$prod = & $Adb -s $serial shell pm list packages com.makanmana.apps 2>$null
Write-Host "    production com.makanmana.apps present: $([bool]$prod) (will NOT be modified)"

# 2/3) Build the current QA APK; STOP on any build failure.
Write-Host '==> flutter build apk --debug --flavor qa ...' -ForegroundColor Cyan
& flutter build apk --debug --flavor qa
if ($LASTEXITCODE -ne 0) { throw "QA build FAILED (exit $LASTEXITCODE) - not installing." }
if (-not (Test-Path $Apk)) { throw "Build reported success but APK is missing: $Apk" }

# 4) Install in place (keeps existing QA data; production untouched).
Write-Host '==> adb install -r (in-place QA update) ...' -ForegroundColor Cyan
& $Adb -s $serial install -r $Apk
if ($LASTEXITCODE -ne 0) { throw "adb install -r FAILED (exit $LASTEXITCODE)." }

# 5) Launch MakanMana QA.
Write-Host '==> Launching MakanMana QA ...' -ForegroundColor Cyan
& $Adb -s $serial shell monkey -p $QaPackage -c android.intent.category.LAUNCHER 1 | Out-Null

Write-Host ''
Write-Host 'QA update complete: MakanMana QA installed + launched.' -ForegroundColor Green
Write-Host 'Production com.makanmana.apps was not modified.' -ForegroundColor Green
