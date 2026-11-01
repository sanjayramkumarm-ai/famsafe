$Device = "7c8fac0d"

# 1) Find adb
$adb = @(
  "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe",
  "$env:ANDROID_HOME\platform-tools\adb.exe",
  "$env:ANDROID_SDK_ROOT\platform-tools\adb.exe"
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $adb) {
  $adb = (Get-ChildItem -Path C:\,S:\ -Recurse -Filter adb.exe -ErrorAction SilentlyContinue | Select-Object -First 1).FullName
}
if (-not $adb) { "adb.exe not found. Run: flutter doctor -v and look for the Android SDK path."; return }
"adb: $adb"

# 2) Put adb on PATH permanently (new windows will know 'adb')
$dir = Split-Path $adb
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
if ($userPath -notlike "*$dir*") { [Environment]::SetEnvironmentVariable("Path", "$userPath;$dir", "User") }
$env:Path += ";$dir"

# 3) Start the server if it is not answering
try {
  Invoke-WebRequest http://localhost:4000 -UseBasicParsing -TimeoutSec 3 | Out-Null
  "Server: already running"
} catch {
  "Server: starting in a new window..."
  Start-Process powershell -ArgumentList '-NoExit','-Command','cd S:\famsafe\server; npm start'
  Start-Sleep -Seconds 6
}

# 4) Check the phone
& $adb devices
& $adb -s $Device reverse tcp:4000 tcp:4000
& $adb -s $Device reverse --list

# 5) Keep the tunnel alive in the background
$job = Start-Job -ArgumentList $adb, $Device -ScriptBlock {
  param($a, $d)
  while ($true) {
    & $a -s $d reverse tcp:4000 tcp:4000 2>$null | Out-Null
    Start-Sleep -Seconds 3
  }
}

# 6) Run the app
try {
  Set-Location S:\famsafe\mobile
  flutter run -d $Device
} finally {
  Stop-Job $job -ErrorAction SilentlyContinue
  Remove-Job $job -ErrorAction SilentlyContinue
}