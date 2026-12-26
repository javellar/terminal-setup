# Points your PowerShell profile at this folder. Safe to run more than once.
# It doesn't change your execution policy or any security setting.
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot 'friendly-terminal.ps1'
$old = ''
if (Test-Path -LiteralPath $PROFILE) {
    $backup = "$PROFILE.backup-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    Copy-Item -LiteralPath $PROFILE -Destination $backup
    $old = [IO.File]::ReadAllText($PROFILE)
    Write-Host "Your old settings are saved in $backup"
} else {
    New-Item -ItemType Directory -Force -Path (Split-Path $PROFILE) | Out-Null
}
# Remove our earlier block, then add a fresh one at the end.
$old = [regex]::Replace($old, '(?s)\r?\n?# >>> terminal-setup >>>.*?# <<< terminal-setup <<<', '').TrimEnd()
$block = "# >>> terminal-setup >>>`r`n. '" + $script.Replace("'", "''") + "'`r`n# <<< terminal-setup <<<`r`n"
if ($old) { $block = "$old`r`n`r`n$block" }
[IO.File]::WriteAllText($PROFILE, $block, (New-Object Text.UTF8Encoding $true))
Write-Host 'PASS: installed. Open a new PowerShell window.'
