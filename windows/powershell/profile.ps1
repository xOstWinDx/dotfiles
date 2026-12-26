# Интерактивный профиль PowerShell 7.5+; подключается из CurrentUserAllHosts.
if ($PSVersionTable.PSVersion -lt [version]'7.5') { return }
$dotfilesLaunchArgs = [Environment]::GetCommandLineArgs()
$dotfilesScriptLaunch = $dotfilesLaunchArgs -match '^-(?:c|command|commandwithargs|e|ec|encodedcommand|f|file|noninteractive)$'
if ($Host.Name -ne 'ConsoleHost' -or [Console]::IsOutputRedirected -or
    [Console]::IsInputRedirected -or $dotfilesScriptLaunch) { return }

$global:DotfilesPowerShellRoot = $PSScriptRoot
[Console]::InputEncoding = [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = [Console]::OutputEncoding
$env:VIRTUAL_ENV_DISABLE_PROMPT = '1'
if ($env:WT_SESSION) { Remove-Item Env:NO_COLOR -ErrorAction Ignore }

# Добавляем пользовательский PATH, не меняя существующий порядок.
$dotfilesPaths = @($env:PATH -split ';' | Where-Object { $_ })
foreach ($entry in ([Environment]::GetEnvironmentVariable('PATH', 'User') -split ';')) {
    if ($entry -and $entry -notin $dotfilesPaths) { $env:PATH += ";$entry"; $dotfilesPaths += $entry }
}
$dotfilesBottom = Join-Path $env:LOCALAPPDATA 'Programs/bottom'
if ((Test-Path -LiteralPath (Join-Path $dotfilesBottom 'btm.exe')) -and $dotfilesBottom -notin $dotfilesPaths) {
    $env:PATH += ";$dotfilesBottom"
}

# Ищем GNU-утилиты рядом с Git, в том числе в пользовательской установке.
$dotfilesGit = Get-Command git.exe -CommandType Application -ErrorAction Ignore | Select-Object -First 1
$dotfilesGitRoots = @()
if ($dotfilesGit) { $dotfilesGitRoots += Split-Path (Split-Path $dotfilesGit.Source -Parent) -Parent }
if ($env:ProgramFiles) { $dotfilesGitRoots += Join-Path $env:ProgramFiles 'Git' }
if (${env:ProgramFiles(x86)}) { $dotfilesGitRoots += Join-Path ${env:ProgramFiles(x86)} 'Git' }
if ($env:LOCALAPPDATA) { $dotfilesGitRoots += Join-Path $env:LOCALAPPDATA 'Programs/Git' }
$dotfilesUnix = $null
foreach ($root in $dotfilesGitRoots) {
    $candidate = Join-Path $root 'usr/bin'
    if (Test-Path -LiteralPath (Join-Path $candidate 'ls.exe')) { $dotfilesUnix = $candidate; break }
}
if ($dotfilesUnix) {
    $fileExe = Join-Path $dotfilesUnix 'file.exe'
    if (!$env:YAZI_FILE_ONE -and (Test-Path -LiteralPath $fileExe)) { $env:YAZI_FILE_ONE = $fileExe }
    foreach ($name in @('ls','grep','head','tail','less','wc','sort','uniq','diff','which','touch')) {
        $exe = Join-Path $dotfilesUnix "$name.exe"
        if (Test-Path -LiteralPath $exe) { Set-Alias -Name $name -Value $exe -Scope Global -Force }
    }
    Set-Alias -Name rawls -Value (Join-Path $dotfilesUnix 'ls.exe') -Scope Global -Force
}
$env:LS_COLORS = 'di=38;2;137;180;250:ln=38;2;148;226;213:ex=38;2;166;227;161:*.py=38;2;249;226;175:*.pyi=38;2;249;226;175:*.json=38;2;250;179;135:*.yaml=38;2;203;166;247:*.yml=38;2;203;166;247:*.toml=38;2;203;166;247:*.md=38;2;148;226;213:*.sql=38;2;180;190;254:*.log=38;2;147;153;178:*.zip=38;2;243;139;168:*.gz=38;2;243;139;168'
$env:BAT_THEME = 'Catppuccin Mocha'
$env:FZF_DEFAULT_OPTS = '--height=60% --layout=reverse --border=rounded --color=bg:#1e1e2e,fg:#cdd6f4,hl:#f38ba8,fg+:#cdd6f4,bg+:#313244,hl+:#f38ba8,info:#b4befe,prompt:#cba6f7,pointer:#94e2d5,marker:#a6e3a1,spinner:#f5e0dc,header:#89b4fa,border:#6c7086'

if (Get-Command lsd -CommandType Application -ErrorAction Ignore) {
    Remove-Item Alias:ls -Force -ErrorAction Ignore
    function global:ls { & lsd --config-file (Join-Path $global:DotfilesPowerShellRoot 'lsd.yaml') @args }
}
function global:ll { ls -lah @args }
function global:la { ls -A @args }
function global:l { ls -l @args }
function global:lt { ls --tree --depth 2 @args }
function global:llt { ls --tree --long --depth 2 @args }
function global:.. { Set-Location .. }
function global:... { Set-Location ../.. }
function global:mkcd { param([Parameter(Mandatory)][string]$Path) New-Item -ItemType Directory -Force -Path $Path | Out-Null; Set-Location -LiteralPath $Path }
function global:venv { if (Test-Path .venv/Scripts/Activate.ps1) { . ./.venv/Scripts/Activate.ps1 } else { Write-Warning 'Нет .venv. Создайте окружение: uv venv' } }
function global:gs { git status --short --branch @args }
function global:gd { git diff @args }
function global:gl { git log --oneline --graph --decorate -20 @args }
function global:ccat { bat --paging=never @args }
function global:devhelp { Get-Content -LiteralPath (Join-Path $global:DotfilesPowerShellRoot 'help.txt') -Encoding utf8 }
function global:ff {
    if (!(Get-Command fd.exe -ErrorAction Ignore) -or !(Get-Command fzf.exe -ErrorAction Ignore)) {
        Write-Warning 'Для ff нужны fd и fzf.'; return
    }
    $options = @('--scheme=path', '--prompt=file › ')
    if (Get-Command bat.exe -ErrorAction Ignore) {
        $options += @('--preview', 'bat --color=always --paging=never --style=numbers --line-range=:200 -- {}', '--preview-window', 'right,55%,border-left,<54(down,50%,border-top)')
    }
    fd.exe --type f --hidden --exclude .git --exclude node_modules --exclude .venv --exclude AppData | fzf.exe @options
}

# Только явные Host из локального конфига; ключи и адреса не читаются.
Register-ArgumentCompleter -Native -CommandName ssh,scp,sftp -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)
    $config = Join-Path $HOME '.ssh/config'
    if (Test-Path -LiteralPath $config) {
        Get-Content -LiteralPath $config | ForEach-Object {
            if ($_ -match '^\s*Host\s+([^#]+)') { $Matches[1] -split '\s+' }
        } | Where-Object { $_ -and $_ -notmatch '[*?!]' -and $_ -like "$wordToComplete*" } | Sort-Object -Unique |
            ForEach-Object { [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_) }
    }
}

if (Get-Module -ListAvailable PSReadLine) {
    Import-Module PSReadLine
    Set-PSReadLineOption -EditMode Windows -PredictionSource History -PredictionViewStyle InlineView -HistoryNoDuplicates -MaximumHistoryCount 20000
    Set-PSReadLineOption -Colors @{
        Command='#89b4fa'; Parameter='#cba6f7'; String='#a6e3a1'; Number='#fab387'
        Operator='#94e2d5'; Variable='#b4befe'; Comment='#9399b2'; Error='#f38ba8'
        InlinePrediction='#888fa7'; Selection="`e[48;2;69;71;90m"
    }
    Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
    Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
    Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
    Set-PSReadLineKeyHandler -Key 'Ctrl+u' -Function BackwardDeleteInput
    Set-PSReadLineKeyHandler -Key 'Ctrl+w' -Function BackwardDeleteWord
    if (Get-Command fzf.exe -ErrorAction Ignore) {
        Set-PSReadLineKeyHandler -Chord 'Ctrl+r' -BriefDescription 'SearchHistory' -ScriptBlock {
            $items = [Microsoft.PowerShell.PSConsoleReadLine]::GetHistoryItems()
            if (!$items.Count) { return }
            $line = $null; $cursor = 0
            [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
            $choice = ($items.CommandLine -join "`0") | fzf.exe --read0 --tac --no-sort --scheme=history --height=45% --prompt='history › ' --query=$line
            if ($choice) { [Microsoft.PowerShell.PSConsoleReadLine]::Replace(0, $line.Length, ($choice -join "`n").TrimEnd("`r", "`n")) }
        }
        if (Get-Command fd.exe -ErrorAction Ignore) {
            Set-PSReadLineKeyHandler -Chord 'Ctrl+t' -BriefDescription 'InsertFilePath' -ScriptBlock {
                $file = ff
                if ($file) {
                    $quoted = [System.Management.Automation.Language.CodeGeneration]::EscapeSingleQuotedStringContent($file)
                    [Microsoft.PowerShell.PSConsoleReadLine]::Insert("'$quoted'")
                }
            }
        }
    }
    if (Get-Command yazi.exe -ErrorAction Ignore) {
        Set-PSReadLineKeyHandler -Chord 'Alt+c','Alt+с' -BriefDescription 'ChooseDirectory' -ScriptBlock {
            if ($PWD.Provider.Name -ne 'FileSystem') { [Microsoft.PowerShell.PSConsoleReadLine]::Ding(); return }
            $tmp = [IO.Path]::GetTempFileName()
            try {
                yazi.exe --cwd-file $tmp -- $PWD.ProviderPath
                $dir = [IO.File]::ReadAllText($tmp).TrimEnd("`r", "`n")
                if ($dir -and $dir -ne $PWD.Path -and [IO.Directory]::Exists($dir)) {
                    Set-Location -LiteralPath $dir
                    [Microsoft.PowerShell.PSConsoleReadLine]::InvokePrompt()
                }
            } finally { [IO.File]::Delete($tmp) }
        }
    }
    $dotfilesOmpConfig = Join-Path $env:LOCALAPPDATA 'dotfiles/terminal/omp.yml'
    if ($env:WT_SESSION -and (Get-Command wt.exe -CommandType Application -ErrorAction Ignore) -and
        (Test-Path -LiteralPath $dotfilesOmpConfig -PathType Leaf)) {
        Set-PSReadLineKeyHandler -Chord 'Alt+o','Alt+щ' -BriefDescription 'OpenProjectInOmp' -ScriptBlock {
            if ($PWD.Provider.Name -ne 'FileSystem') { [Microsoft.PowerShell.PSConsoleReadLine]::Ding(); return }
            if ([Console]::WindowWidth -ge 132) {
                wt.exe -w 0 split-pane -V -s 0.62 -p '{fdfa523a-45f6-4f9f-8ce5-5d30719916b7}' -d $PWD.ProviderPath
            } else {
                wt.exe -w 0 new-tab -p '{fdfa523a-45f6-4f9f-8ce5-5d30719916b7}' -d $PWD.ProviderPath
            }
        }
    }
}
if (Get-Module -ListAvailable Terminal-Icons) {
    $iconLock = [Threading.Mutex]::new($false, "Local\Terminal-Icons-$env:USERNAME")
    try {
        try { $null = $iconLock.WaitOne() } catch [Threading.AbandonedMutexException] { }
        try { Import-Module Terminal-Icons } finally { $iconLock.ReleaseMutex() }
    } finally { $iconLock.Dispose() }
}
if (Get-Module -ListAvailable posh-git) { Import-Module posh-git }
if (Get-Command zoxide -CommandType Application -ErrorAction Ignore) { Invoke-Expression (& zoxide init powershell | Out-String) }
if (Get-Command oh-my-posh -CommandType Application -ErrorAction Ignore) {
    oh-my-posh init pwsh --config (Join-Path $global:DotfilesPowerShellRoot 'prompt.omp.json') | Invoke-Expression
}
if ($env:WT_SESSION -and $PWD.Provider.Name -eq 'FileSystem' -and $PWD.Path -eq $HOME -and
    [Console]::WindowWidth -ge 100 -and [Console]::WindowHeight -ge 28 -and
    !$global:PowerShellWelcomeShown -and !$env:CI -and !$env:CODEX_THREAD_ID -and !$env:CLAUDECODE -and
    (Get-Command fastfetch.exe -CommandType Application -ErrorAction Ignore)) {
    $global:PowerShellWelcomeShown = $true
    Write-Host ''
    fastfetch.exe
    Write-Host ''
}
