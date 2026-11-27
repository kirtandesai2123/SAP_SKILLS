$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SrcDir = Join-Path $ScriptDir ".agents\skills"
$DestDir = if ($env:GEMINI_SKILLS_DIR) { $env:GEMINI_SKILLS_DIR } else { Join-Path $env:USERPROFILE ".gemini\config\skills" }

if (-not (Test-Path $SrcDir)) {
  throw "Source skills directory not found: $SrcDir"
}

New-Item -ItemType Directory -Force -Path $DestDir | Out-Null

Get-ChildItem -Path $SrcDir -Directory -Filter "sap-*" | ForEach-Object {
  $Target = Join-Path $DestDir $_.Name
  if (Test-Path $Target) {
    Remove-Item -Recurse -Force $Target
  }
  Copy-Item -Recurse -Force $_.FullName $Target
  Write-Host "Installed $($_.Name) -> $Target"
}

Write-Host "Done. Skills will be available in all workspaces."
