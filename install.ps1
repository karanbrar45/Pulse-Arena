# Copies PulseArena into a Serverpod App Studio project (Windows).
#
#   powershell -ExecutionPolicy Bypass -File .\install.ps1 C:\path\to\your_project
#
# your_project is the folder App Studio created, the one that contains
# your_project_server, your_project_client and your_project_flutter.
param([Parameter(Mandatory = $true)][string]$Target)

$ErrorActionPreference = 'Stop'
$Src = Split-Path -Parent $MyInvocation.MyCommand.Path
$Target = (Resolve-Path $Target).Path

$serverDir = Get-ChildItem -Path $Target -Directory -Filter '*_server' | Select-Object -First 1
if (-not $serverDir) { throw "No *_server folder in $Target. Point this at the project root App Studio created." }
$name = $serverDir.Name.Substring(0, $serverDir.Name.Length - '_server'.Length)
$server = $serverDir.FullName
$flutter = Join-Path $Target "${name}_flutter"
if (-not (Test-Path $flutter)) { throw "No ${name}_flutter folder in $Target." }
Write-Host "Installing PulseArena into project '$name'"

# 1. Server: models, endpoints, game engine, tests.
New-Item -ItemType Directory -Force -Path "$server\lib\src", "$server\test\integration", "$server\test\unit" | Out-Null
foreach ($dir in 'models', 'endpoints', 'arena') {
  Copy-Item -Recurse -Force "$Src\pulse_arena_server\lib\src\$dir" "$server\lib\src\"
}
Copy-Item -Force "$Src\pulse_arena_server\test\integration\arena_flow_test.dart" "$server\test\integration\"
Copy-Item -Force "$Src\pulse_arena_server\test\unit\rules_and_parser_test.dart" "$server\test\unit\"

# 2. Flutter app (keeps a backup of the generated main.dart).
$main = "$flutter\lib\main.dart"
$backup = "$flutter\lib\main.dart.appstudio.bak"
if ((Test-Path $main) -and -not (Test-Path $backup)) { Copy-Item $main $backup }
Copy-Item -Recurse -Force "$Src\pulse_arena_flutter\lib\*" "$flutter\lib\"

$utf8 = New-Object System.Text.UTF8Encoding($false)

# 3. Use this project's package names if it is not called pulse_arena.
if ($name -ne 'pulse_arena') {
  Get-ChildItem -Recurse -Filter '*.dart' -Path "$flutter\lib", "$server\test" | ForEach-Object {
    $text = [System.IO.File]::ReadAllText($_.FullName)
    $new = $text.Replace('package:pulse_arena_client/', "package:${name}_client/").
                 Replace('pulse_arena_client.dart', "${name}_client.dart").
                 Replace('package:pulse_arena_server/', "package:${name}_server/")
    if ($new -ne $text) { [System.IO.File]::WriteAllText($_.FullName, $new, $utf8) }
  }
}

# 4. If the project's main.dart used flutter/material.dart, follow it.
if ((Test-Path $backup) -and (Select-String -Path $backup -Pattern 'package:flutter/material.dart' -Quiet)) {
  [System.IO.File]::WriteAllText("$flutter\lib\core\ui.dart", "export 'package:flutter/material.dart';`n", $utf8)
  Write-Host "Using package:flutter/material.dart (as your project does)."
}

# 5. Dependencies.
function Add-Dep($file, $dep, $version) {
  $lines = [System.IO.File]::ReadAllLines($file)
  if ($lines | Where-Object { $_ -match "^  ${dep}:" }) { return }
  $out = New-Object System.Collections.Generic.List[string]
  $done = $false
  foreach ($line in $lines) {
    $out.Add($line)
    if (-not $done -and $line -match '^dependencies:') { $out.Add("  ${dep}: $version"); $done = $true }
  }
  [System.IO.File]::WriteAllLines($file, $out, $utf8)
  Write-Host "  + $dep $version"
}
Write-Host 'Adding server dependencies:'
Add-Dep "$server\pubspec.yaml" 'crypto' '^3.0.6'
Write-Host 'Adding Flutter dependencies:'
Add-Dep "$flutter\pubspec.yaml" 'flutter_riverpod' '^3.0.0'
Add-Dep "$flutter\pubspec.yaml" 'qr_flutter' '^4.1.0'
Add-Dep "$flutter\pubspec.yaml" 'record' '^6.0.0'
Add-Dep "$flutter\pubspec.yaml" 'audioplayers' '^6.1.0'
Add-Dep "$flutter\pubspec.yaml" 'http' '^1.2.0'
Add-Dep "$flutter\pubspec.yaml" 'shared_preferences' '^2.3.0'
Add-Dep "$flutter\pubspec.yaml" 'google_fonts' '^6.2.0'

# 6. Microphone permission on Android (for asking questions by voice).
$manifest = "$flutter\android\app\src\main\AndroidManifest.xml"
if ((Test-Path $manifest) -and -not (Select-String -Path $manifest -Pattern 'RECORD_AUDIO' -Quiet)) {
  $text = [System.IO.File]::ReadAllText($manifest)
  $index = $text.IndexOf('<application')
  if ($index -ge 0) {
    $text = $text.Insert($index, "<uses-permission android:name=`"android.permission.RECORD_AUDIO`"/>`n    ")
    [System.IO.File]::WriteAllText($manifest, $text, $utf8)
    Write-Host 'Added RECORD_AUDIO permission to AndroidManifest.xml'
  }
}

Write-Host ''
Write-Host 'Done. Next steps:'
Write-Host "  1. Install packages: run 'dart pub get' in $server and 'flutter pub get' in $flutter"
Write-Host '     (or ask your coding agent / App Studio to run pub get)'
Write-Host '  2. Ask your coding agent: "Run serverpod generate, then create and apply the database migration."'
Write-Host '     (CLI: serverpod generate; serverpod create-migration)'
Write-Host "  3. Optional voice: add gnaniApiKey: 'YOUR_KEY' under development: in $server\config\passwords.yaml"
Write-Host '  4. Run it, open the app, and press "Host on the big screen".'
Write-Host 'See README.md for the demo script and deployment.'
