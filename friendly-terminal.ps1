# friendly-terminal.ps1 - easier-to-read output for PowerShell on Windows.
# Loaded from your PowerShell profile by install.ps1. To undo, delete the
# "terminal-setup" block there. This file is plain ASCII on purpose, so that
# Windows PowerShell 5.1 reads it correctly.

$global:FriendlyEsc = [char]27
$global:FriendlyIsAdmin = $false
if ($env:OS -eq 'Windows_NT') {
    $principal = New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())
    $global:FriendlyIsAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function _FriendlyColor([string]$Code, [string]$Text) {
    "$FriendlyEsc[${Code}m$Text$FriendlyEsc[0m"
}

# --- Prompt: a line between commands, then time, folder, and any failure ---
# A red ADMIN badge and a red # mean this whole window is running as admin.
function prompt {
    $ok = $?
    $width = 80
    try { if ([Console]::WindowWidth -gt 1) { $width = [Console]::WindowWidth - 1 } } catch { }
    $folder = "$($ExecutionContext.SessionState.Path.CurrentLocation)"
    if ($HOME -and ($folder -eq $HOME -or $folder.StartsWith($HOME + [IO.Path]::DirectorySeparatorChar))) {
        $folder = '~' + $folder.Substring($HOME.Length)
    }
    $top = _FriendlyColor '38;5;244' ([string][char]0x2500 * $width)
    $badge = ''
    $mark = [string][char]0x276F
    if ($FriendlyIsAdmin) {
        $badge = (_FriendlyColor '1;97;41' ' ADMIN ') + '  '
        $mark = _FriendlyColor '1;31' '#'
    }
    $time = _FriendlyColor '38;5;244' (Get-Date -Format 'HH:mm:ss')
    $where = _FriendlyColor '1;36' $folder
    $failed = ''
    if (-not $ok) { $failed = '  ' + (_FriendlyColor '31' ([string][char]0x2717 + ' failed')) }
    "`n$top`n$badge$time  $where$failed`n$mark "
}

# --- Colors while you type or paste, and a label above each result ---
if (Get-Module PSReadLine) {
    try {
        Set-PSReadLineOption -Colors @{
            Command   = "$FriendlyEsc[1;38;2;255;200;61m"
            Keyword   = '#C586C0'
            String    = '#CE9178'
            Variable  = '#9CDCFE'
            Parameter = '#569CD6'
            Comment   = '#6A9955'
            Number    = '#B5CEA8'
            Type      = '#4EC9B0'
            Error     = '#F44747'
        }
    } catch { }

    if (-not $global:FriendlyReadLine -and (Test-Path Function:\PSConsoleHostReadLine)) {
        $global:FriendlyReadLine = $function:PSConsoleHostReadLine
        function global:PSConsoleHostReadLine {
            $line = & $global:FriendlyReadLine
            if ("$line".Trim()) {
                $bar = [string][char]0x2500 * 2
                if (" $line " -match '\s(sudo|gsudo)\s') {
                    Write-Host (_FriendlyColor '1;31' "$bar output (command uses sudo) $bar")
                } else {
                    Write-Host (_FriendlyColor '38;5;244' "$bar output $bar")
                }
            }
            $line
        }
    }
}

# --- Hide things that look like secrets ---
# A safety net, not a guarantee: it only knows common patterns.
$global:FriendlyRules = @(
    @('-----BEGIN [A-Z ]*PRIVATE KEY-----.*-----END [A-Z ]*PRIVATE KEY-----', '[hidden private key]'),
    @('(hooks\.slack\.com)/(services|workflows|triggers)/[A-Za-z0-9_/-]+', '$1/[hidden]'),
    @('(discord(?:app)?\.com/api/webhooks)/[A-Za-z0-9_/-]+', '$1/[hidden]'),
    @('(://[^/:@\s]+):[^/@\s]+@', '$1:[hidden]@'),
    @('(^|[^A-Za-z0-9])(sk-|xox[a-z]-|xapp-|gh[pousr]_|github_pat_|glpat-|AKIA|ASIA|AIza)[A-Za-z0-9_-]{12,}', '$1$2[hidden]'),
    @('eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]+', '[hidden]'),
    @('((?:[Bb]earer|[Bb]asic) )[A-Za-z0-9_.+/=-]{16,}', '$1[hidden]'),
    @('((?:(?i:password|passwd|secret|token|(?:api|master|access|account|shared|private|secret|signing|encryption|salt|auth)[_-]?key)|_KEY)(?:\\?["''])?\s*[=:]\s*(?:\\?["''])?)[^\]\s"''$<{(\\\[][^\s"'',;\\]{3,}', '$1[hidden]')
)
function _FriendlyMask {
    begin { $inKey = $false }
    process {
        $text = "$_"
        if ($text -cmatch '^-----BEGIN [A-Z ]*PRIVATE KEY-----\s*$') { $inKey = $true }
        if ($inKey) {
            if ($text -cmatch '^-----END [A-Z ]*PRIVATE KEY-----') { $inKey = $false }
            '[hidden private key]'
            return
        }
        foreach ($rule in $FriendlyRules) { $text = $text -creplace $rule[0], $rule[1] }
        $text
    }
}

# --- findtext: search files, showing a short snippet of each match ---
#   findtext hooks.slack.com C:\code        (no folder = current folder)
#   findtext --reveal hooks.slack.com       (show hidden values)
# Ignores upper/lower case. Shows 3 matches per file and counts the rest.
# Skips binary files and anything Windows won't let you read.
function findtext {
    $rest = @($args)
    $reveal = $false
    if ($rest.Count -and "$($rest[0])" -match '^--?reveal$') {
        $reveal = $true
        $rest = @($rest | Select-Object -Skip 1)
    }
    if (-not $rest.Count) { Write-Host 'Usage: findtext [--reveal] <text> [folder]'; return }
    $want = [string]$rest[0]
    $folder = '.'
    if ($rest.Count -gt 1) { $folder = [string]$rest[1] }
    $total = 0; $files = 0; $hidden = $false

    Get-ChildItem -Path $folder -Recurse -File -Force -ErrorAction SilentlyContinue | ForEach-Object {
        $path = $_.FullName
        $count = 0; $number = 0
        try {
            # A zero byte near the start means a binary file, unless it is UTF-16.
            $stream = New-Object IO.FileStream ($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
            try {
                $bytes = New-Object byte[] 4096
                $read = $stream.Read($bytes, 0, 4096)
            } finally { $stream.Dispose() }
            $utf16 = $read -ge 2 -and (($bytes[0] -eq 255 -and $bytes[1] -eq 254) -or ($bytes[0] -eq 254 -and $bytes[1] -eq 255))
            $zero = [Array]::IndexOf($bytes, [byte]0, 0, $read)
            if ($zero -ge 0 -and -not $utf16) { return }

            foreach ($raw in [IO.File]::ReadLines($path)) {
                $number++
                if ($raw.IndexOf($want, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
                $count++; $total++
                if ($count -eq 1) { $files++; Write-Host "`n$(_FriendlyColor '1;36' $path)" }
                $text = $raw
                if (-not $reveal) {
                    $text = $raw | _FriendlyMask
                    if ($text -cne $raw) { $hidden = $true }
                }
                if ($count -gt 3) { continue }
                $at = $text.IndexOf($want, [StringComparison]::OrdinalIgnoreCase)
                $from = [Math]::Max(0, $at - 50)
                $length = [Math]::Min(140 + $want.Length, $text.Length - $from)
                $snippet = ($text.Substring($from, $length) -replace '[\t\x1b]', ' ').TrimStart()
                $before = ''; $after = ''
                if ($from -gt 0) { $before = '...' }
                if ($from + $length -lt $text.Length) { $after = '...' }
                Write-Host "  line ${number}: $before$snippet$after"
            }
        } catch { }
        if ($count -gt 3) { Write-Host "    ... and $($count - 3) more in this file" }
    }
    Write-Host "`n$total matching lines in $files files"
    if ($hidden) { Write-Host 'Values that look like secrets are hidden. Use findtext --reveal to see them.' }
}

# --- show: run a command, label the result, copy it ready to paste ---
#   show git status
#   show 'Get-Process | Select-Object -First 5'   (quote anything with | or ;)
#   show --reveal Get-Content .env    (hidden values on screen, never in the copy)
function show {
    $rest = @($args)
    $reveal = $false
    if ($rest.Count -and "$($rest[0])" -match '^--?reveal$') {
        $reveal = $true
        $rest = @($rest | Select-Object -Skip 1)
    }
    if (-not $rest.Count) { Write-Host 'Usage: show [--reveal] <command>    Quote it if it contains | or ;'; return }

    if ($rest.Count -eq 1) {
        $command = [string]$rest[0]
    } else {
        # Rebuild the command, putting quotes back around anything unusual.
        $command = ($rest | ForEach-Object {
            $word = [string]($_ -join ',')
            if ($word -match '^[\w./\\:=~*+,-]+$') { $word } else { "'" + $word.Replace("'", "''") + "'" }
        }) -join ' '
    }

    $log = New-Object 'System.Collections.Generic.List[string]'
    $failed = $false
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $global:LASTEXITCODE = 0
    $filter = '_FriendlyMask'
    if ($reveal) { $filter = { process { $_ } } }
    $screen = {
        process {
            $text = "$_"
            if ($text.Length -gt 400) { $text = $text.Substring(0, 400) + " ... [$($text.Length - 400) more characters]" }
            Write-Host $text
        }
    }
    try {
        $block = [scriptblock]::Create($command)
        & $block 2>&1 | ForEach-Object {
            if ($_ -is [Management.Automation.ErrorRecord]) {
                # Programs often print normal messages as errors, so only
                # PowerShell's own errors count as a failure here.
                if ($_.FullyQualifiedErrorId -notlike 'NativeCommandError*') { $failed = $true }
                "$_"
            } else { $_ }
        } | Out-String -Stream -Width 4096 | ForEach-Object {
            $text = "$_".TrimEnd()
            $log.Add($text)
            $text
        } | & $filter | & $screen
    } catch {
        $failed = $true
        $log.Add("$_")
        Write-Host $(if ($reveal) { "$_" } else { "$_" | _FriendlyMask })
    }
    $code = $global:LASTEXITCODE
    $took = [int]$timer.Elapsed.TotalSeconds

    Write-Host ''
    if ($code) {
        $result = "failed, exit code $code"
        Write-Host ((_FriendlyColor '1;31' ([string][char]0x2717 + ' Failed')) + " with code $code after ${took}s")
    } elseif ($failed) {
        $result = 'failed'
        Write-Host ((_FriendlyColor '1;31' ([string][char]0x2717 + ' Failed')) + " after ${took}s")
    } else {
        $result = 'done'
        Write-Host ((_FriendlyColor '1;32' ([string][char]0x2713 + ' Done')) + " in ${took}s")
    }

    # Copy the command, its output, and the result, without color codes
    # or anything that looks like a secret.
    $copy = @("> $command") + $log.ToArray() + @("[$result]") |
        ForEach-Object { $_ -replace '\x1b\[[0-9;]*[A-Za-z]', '' } | _FriendlyMask
    try {
        Set-Clipboard -Value ($copy -join "`r`n") -ErrorAction Stop
        Write-Host (_FriendlyColor '38;5;244' 'Copied, with likely secrets hidden. Still look it over before you paste it.')
    } catch { Write-Host 'Could not copy to the clipboard.' }
}
