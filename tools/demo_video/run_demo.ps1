# One command: start the app, record the demo, post-process, stop the app.
#   pwsh tools/demo_video/run_demo.ps1            full recording + MP4
#   pwsh tools/demo_video/run_demo.ps1 -Dry       dry run (screenshots only)
#   pwsh tools/demo_video/run_demo.ps1 -Dry -Until 9
#   pwsh tools/demo_video/run_demo.ps1 -PostOnly  re-run post-production on the last recording
#   pwsh tools/demo_video/run_demo.ps1 -Dry -KeepApp   leave the app running afterwards (open http://127.0.0.1:4848)
#   pwsh tools/demo_video/run_demo.ps1 -Dry -Skip 13   development: skip scenes (13 = the ~27 min Bonsai run)
param([switch]$Dry, [int]$Until = 0, [switch]$PostOnly, [int]$Port = 4848, [switch]$KeepApp, [string]$Skip = '')
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$repo = (Resolve-Path (Join-Path $here '..\..')).Path

if (-not (Test-Path (Join-Path $here 'node_modules\playwright'))) {
  Push-Location $here; npm install; Pop-Location
}

if (-not $PostOnly) {
  # R outside RStudio: the project's renv library and RStudio's pandoc (flowAI's report needs it).
  $env:R_LIBS = Join-Path $repo 'renv\library\windows\R-4.6\x86_64-w64-mingw32'
  if (-not $env:RSTUDIO_PANDOC) {
    $pandoc = Get-ChildItem 'C:\Program Files\RStudio' -Filter pandoc.exe -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pandoc) { $env:RSTUDIO_PANDOC = $pandoc.DirectoryName }
  }
  $rscript = Get-ChildItem 'C:\Program Files\R' -Filter Rscript.exe -Recurse | Where-Object FullName -like '*\bin\Rscript.exe' | Sort-Object FullName -Descending | Select-Object -First 1

  if (-not (Test-Path (Join-Path $here 'data\batch\PBMC_treated_rep2.fcs'))) {
    Push-Location $repo; & $rscript.FullName tools/demo_video/make_demo_data.R; Pop-Location
  }

  $log = Join-Path $here 'out\app.log'
  New-Item -ItemType Directory -Force (Join-Path $here 'out') | Out-Null
  $app = Start-Process -FilePath $rscript.FullName -WorkingDirectory $repo -PassThru -NoNewWindow `
    -ArgumentList '-e', "`"shiny::runApp('.', port=$Port, launch.browser=FALSE)`"" `
    -RedirectStandardError $log -RedirectStandardOutput (Join-Path $here 'out\app.out.log')
  try {
    $ok = $false
    for ($i = 0; $i -lt 90; $i++) {
      try { Invoke-WebRequest "http://127.0.0.1:$Port" -UseBasicParsing -TimeoutSec 2 | Out-Null; $ok = $true; break } catch { Start-Sleep 2 }
    }
    if (-not $ok) { throw "App did not start; see $log" }
    $env:CYTOGATER_URL = "http://127.0.0.1:$Port"
    $nodeArgs = @('record_demo.mjs')
    if ($Dry) { $nodeArgs += '--dry' }
    if ($Until -gt 0) { $nodeArgs += @('--until', $Until) }
    if ($Skip) { $nodeArgs += @('--skip', $Skip) }   # development only, e.g. -Skip 13 to leave out Bonsai
    Push-Location $here
    node @nodeArgs
    $rc = $LASTEXITCODE
    Pop-Location
    if ($rc -ne 0) { throw "Recording failed (exit $rc). See out\ and $log" }
  } finally {
   if ($KeepApp) {
    Write-Host "App left running at http://127.0.0.1:$Port (Rscript PID $($app.Id))"
   } else {
    # Stop the app and its future workers (children of this Rscript).
    Get-CimInstance Win32_Process -Filter "ParentProcessId=$($app.Id)" | ForEach-Object {
      Get-CimInstance Win32_Process -Filter "ParentProcessId=$($_.ProcessId)" | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
      Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
    }
    Stop-Process -Id $app.Id -Force -ErrorAction SilentlyContinue
   }
  }
}

if (-not $Dry) {
  Push-Location $here; node post.mjs; $rc = $LASTEXITCODE; Pop-Location
  if ($rc -ne 0) { throw "Post-production failed (exit $rc)" }
}
