@echo off
rem Removes emulator support from this folder. Usage: cleanse.bat [/list] [/yes]
setlocal
set "OKC_BAT=%~f0"
set "OKC_ARGS=%*"
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex ((Get-Content -Raw -LiteralPath $env:OKC_BAT) -split '#PS'+'#')[-1]"
exit /b %errorlevel%
#PS#
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $env:OKC_BAT
Set-Location -LiteralPath $root
$opts = @("$env:OKC_ARGS".Split(' ') | Where-Object { $_ })
foreach ($o in $opts) { if ($o -notin '/list', '/yes') { Write-Host 'Usage: cleanse.bat [/list] [/yes]'; exit 2 } }
$files = @('okcore.conf') + @(Get-ChildItem manifests/*.xml, vendor/okcore/*.mk -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
$new = [ordered]@{}
foreach ($f in $files) {
  if (-not (Test-Path -LiteralPath $f)) { continue }
  $full = (Resolve-Path -LiteralPath $f).ProviderPath
  $text = [IO.File]::ReadAllText($full)
  if ($text -notmatch 'okcore-emulator (begin|end)') { continue }
  $inside = $false; $keep = New-Object Text.StringBuilder
  foreach ($line in [regex]::Matches($text, '[^\n]*\n|[^\n]+$')) {
    $v = $line.Value
    if ($v -match 'okcore-emulator begin') { if ($inside) { $inside = $null; break }; $inside = $true; continue }
    if ($v -match 'okcore-emulator end') { if (-not $inside) { $inside = $null; break }; $inside = $false; continue }
    if (-not $inside) { [void]$keep.Append($v) }
  }
  if ($inside -ne $false) { Write-Host "The okcore-emulator markers in $f don't match up. Nothing was changed."; exit 2 }
  $new[$full] = $keep.ToString()
}
$dir = Test-Path -LiteralPath emulator
if (-not $dir -and $new.Count -eq 0) { Write-Host 'No emulator support here. Nothing to do.'; exit 0 }
Write-Host 'This removes:'
if ($dir) { Write-Host '  emulator/' }
foreach ($f in $new.Keys) { Write-Host "  the emulator lines in $f" }
if ('/list' -in $opts) { exit 0 }
if (Test-Path -LiteralPath .git) {
  if (-not (Get-Command git -ErrorAction SilentlyContinue)) { Write-Host 'Git is needed to check for uncommitted changes. Nothing was changed.'; exit 2 }
  if (git status --porcelain) { Write-Host 'You have uncommitted changes. Commit them first. Nothing was changed.'; exit 2 }
}
if ('/yes' -notin $opts) {
  if ((Read-Host 'Continue? [y/N]') -notin 'y', 'yes') { Write-Host 'Nothing was changed.'; exit 1 }
}
foreach ($f in $new.Keys) { [IO.File]::WriteAllText($f, $new[$f], (New-Object Text.UTF8Encoding $false)) }
if ($dir) { Remove-Item -Recurse -Force -LiteralPath emulator }
Write-Host 'Emulator support removed.'
exit 0
