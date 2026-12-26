# Только эти цели разрешены как при установке, так и при восстановлении.
function Get-DotfilesLayout([string]$TargetRoot) {
    if ($TargetRoot) {
        $userDir = [IO.Path]::GetFullPath($TargetRoot, $PWD.ProviderPath)
        $local = Join-Path $userDir 'AppData/Local'
        $roaming = Join-Path $userDir 'AppData/Roaming'
        $allHosts = Join-Path $userDir 'Documents/PowerShell/profile.ps1'
        $gitDir = Join-Path $userDir '.config/git'
    } else {
        $userDir = $HOME
        $local = $env:LOCALAPPDATA
        $roaming = $env:APPDATA
        $allHosts = $PROFILE.CurrentUserAllHosts
        $gitDir = if ($env:XDG_CONFIG_HOME) { Join-Path $env:XDG_CONFIG_HOME 'git' } else { Join-Path $userDir '.config/git' }
    }
    $base = Join-Path $local 'dotfiles'
    $targets = [ordered]@{}
    foreach ($asset in 'powershell/profile.ps1', 'powershell/prompt.omp.json', 'powershell/lsd.yaml', 'powershell/help.txt',
                        'terminal/caret.hlsl', 'terminal/omp.yml', 'terminal/omp.png', 'terminal/omp.png.LICENSE') {
        $targets[$asset] = Join-Path $base $asset
    }
    $targets['fastfetch/config.jsonc'] = Join-Path $userDir '.config/fastfetch/config.jsonc'
    $targets['fastfetch/ridge.ans'] = Join-Path $userDir '.config/fastfetch/ridge.ans'
    $targets['yazi/theme.toml'] = Join-Path $roaming 'yazi/config/theme.toml'
    $targets['yazi/keymap.toml'] = Join-Path $roaming 'yazi/config/keymap.toml'
    $targets['bottom/bottom.toml'] = Join-Path $roaming 'bottom/bottom.toml'
    $targets['git/config'] = Join-Path $gitDir 'config'
    $targets['profile.ps1'] = $allHosts
    # Сначала ресурсы, затем настройки: открытый Terminal сразу подхватит запись.
    $targets['terminal/settings.json'] = Join-Path $local 'Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json'
    return @{ Targets = $targets; Backups = (Join-Path $base 'backups') }
}

function Get-DotfilesAgentPath {
    $localExe = Join-Path $env:LOCALAPPDATA 'omp/omp.exe'
    $cmd = Get-Command omp.exe -CommandType Application -ErrorAction Ignore | Select-Object -First 1
    if ($cmd -and $cmd.Source -ne $localExe) { return 'omp.exe' }
    if ([IO.File]::Exists($localExe)) { return '%LOCALAPPDATA%\omp\omp.exe' }
}

function Set-DotfilesBlock([string]$Text, [string]$Body, [switch]$Prepend) {
    $open = '# >>> dotfiles >>>'
    $close = '# <<< dotfiles <<<'
    $nl = if ($Text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $block = $open + $nl + $Body.TrimEnd().ReplaceLineEndings($nl) + $nl + $close
    $markers = [regex]::Matches($Text, '(?m)^# (>>> dotfiles >>>|<<< dotfiles <<<)[ \t]*(?=\r?$)')
    if ($markers.Count) {
        if ($markers.Count -ne 2 -or $markers[0].Value.TrimEnd() -cne $open -or $markers[1].Value.TrimEnd() -cne $close) {
            throw 'Повреждены или дублируются границы блока dotfiles. Проверьте строки # >>> dotfiles >>> и # <<< dotfiles <<<.'
        }
        return $Text.Substring(0, $markers[0].Index) + $block + $Text.Substring($markers[1].Index + $markers[1].Length)
    }
    if ($Prepend -or !$Text) { return $block + $nl + $Text }
    if (!$Text.EndsWith("`n")) { $Text += $nl }
    return $Text + $nl + $block + $nl
}

function Get-DotfilesProfile([string]$Text, [bool]$Replace) {
    if ($Replace) { $Text = '' }
    if ($Text -match '(?im)^\s*(?:&\s+)?(?:oh-my-posh|starship)(?:\.exe)?\s+init\b') {
        Write-Warning 'В profile.ps1 уже настроено приглашение. Для перехода без двойного запуска есть -ReplaceProfile (с резервной копией).'
    }
    $body = @'
if (Test-Path -LiteralPath "$env:LOCALAPPDATA\dotfiles\powershell\profile.ps1" -PathType Leaf) {
    . "$env:LOCALAPPDATA\dotfiles\powershell\profile.ps1"
}
'@
    $result = Set-DotfilesBlock $Text $body
    $errors = $null
    $null = [Management.Automation.Language.Parser]::ParseInput($result, [ref]$null, [ref]$errors)
    if ($errors.Count) { throw "Синтаксическая ошибка в профиле PowerShell, строка $($errors[0].Extent.StartLineNumber). Файлы не изменены." }
    return $result
}

function ConvertFrom-DotfilesBytes($Bytes) {
    if ($null -eq $Bytes) { return '' }
    $reader = [IO.StreamReader]::new([IO.MemoryStream]::new($Bytes), [Text.UTF8Encoding]::new($false, $true))
    try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
}

function Get-DotfilesPlan($Layout, [string]$AgentExe, [bool]$UseDelta, [bool]$ReplaceProfile, [bool]$RepairTerminal) {
    foreach ($key in $Layout.Targets.Keys) {
        if (!$AgentExe -and $key -like 'terminal/omp.*') { continue }
        if (!$UseDelta -and $key -eq 'git/config') { continue }
        $path = $Layout.Targets[$key]
        $old = Read-DotfilesFile $path
        if ($key -in 'terminal/settings.json', 'profile.ps1', 'git/config') {
            $text = ConvertFrom-DotfilesBytes $old
            $result = switch ($key) {
                'terminal/settings.json' { Get-DotfilesTerminalSettings $text $AgentExe $RepairTerminal $Layout.TerminalVersion }
                'profile.ps1' { Get-DotfilesProfile $text $ReplaceProfile }
                'git/config' {
                    # Личные настройки ниже блока и в ~/.gitconfig имеют приоритет.
                    Set-DotfilesBlock $text ([IO.File]::ReadAllText("$PSScriptRoot/git/config")) -Prepend
                }
            }
            if ($result -ceq $text) { continue }
            $new = [Text.Encoding]::UTF8.GetBytes($result)
        } else {
            $new = [IO.File]::ReadAllBytes((Join-Path $PSScriptRoot $key))
        }
        New-DotfilesChange $key $path $old $new
    }
}
