# Windows PowerShell 5.1 и PowerShell 7.

$dotfilesWinGetPackages = [ordered]@{
    'Git'         = @{ Id = 'Git.Git'; Exe = 'git.exe' }
    'Oh My Posh'  = @{ Id = 'JanDeDobbeleer.OhMyPosh'; Exe = 'oh-my-posh.exe' }
    'fzf'         = @{ Id = 'junegunn.fzf'; Exe = 'fzf.exe' }
    'fd'          = @{ Id = 'sharkdp.fd'; Exe = 'fd.exe' }
    'ripgrep'     = @{ Id = 'BurntSushi.ripgrep.MSVC'; Exe = 'rg.exe' }
    'lsd'         = @{ Id = 'lsd-rs.lsd'; Exe = 'lsd.exe' }
    'bat'         = @{ Id = 'sharkdp.bat'; Exe = 'bat.exe' }
    'zoxide'      = @{ Id = 'ajeetdsouza.zoxide'; Exe = 'zoxide.exe' }
    'yazi'        = @{ Id = 'sxyazi.yazi'; Exe = 'yazi.exe' }
    'lazygit'     = @{ Id = 'JesseDuffield.lazygit'; Exe = 'lazygit.exe' }
    'delta'       = @{ Id = 'dandavison.delta'; Exe = 'delta.exe' }
    'uv'          = @{ Id = 'astral-sh.uv'; Exe = 'uv.exe' }
    'fastfetch'   = @{ Id = 'Fastfetch-cli.Fastfetch'; Exe = 'fastfetch.exe' }
    'bottom'      = @{ Id = 'Clement.bottom'; Exe = 'btm.exe' }
}
$dotfilesGalleryModules = @('Terminal-Icons', 'posh-git')
$dotfilesNerdFont = 'JetBrainsMono Nerd Font Mono'

function Get-DotfilesPathEntries {
    $paths = @(
        $env:Path
        [Environment]::GetEnvironmentVariable('Path', 'Machine')
        [Environment]::GetEnvironmentVariable('Path', 'User')
        "$env:LOCALAPPDATA\Microsoft\WindowsApps"
        "$env:LOCALAPPDATA\Microsoft\WinGet\Links"
        "$env:ProgramFiles\WinGet\Links"
        if ($env:ProgramW6432) { "$env:ProgramW6432\WinGet\Links" }
    )
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in ($paths -split ';')) {
        if (-not $entry) { continue }
        $directory = [Environment]::ExpandEnvironmentVariables($entry.Trim().Trim('"'))
        if ($directory -and $seen.Add($directory)) { $directory }
    }
}

function Update-DotfilesProcessPath {
    # Не теряем каталоги, добавленные только для текущего процесса.
    $env:Path = (Get-DotfilesPathEntries) -join ';'
}

function Get-DotfilesExeCandidates {
    param([string]$Executable, [string[]]$PathEntries)

    $programFiles = @($env:ProgramW6432, $env:ProgramFiles, ${env:ProgramFiles(x86)})
    $extraPaths = switch ($Executable) {
        'pwsh.exe' {
            "$env:LOCALAPPDATA\Microsoft\WindowsApps\Microsoft.PowerShell_8wekyb3d8bbwe\pwsh.exe"
            "$env:LOCALAPPDATA\Programs\PowerShell\7\pwsh.exe"
            foreach ($root in $programFiles) { if ($root) { "$root\PowerShell\7\pwsh.exe" } }
        }
        'winget.exe' {
            "$env:LOCALAPPDATA\Microsoft\WindowsApps\Microsoft.DesktopAppInstaller_8wekyb3d8bbwe\winget.exe"
        }
        'git.exe' {
            "$env:LOCALAPPDATA\Programs\Git\cmd\git.exe"
            foreach ($root in $programFiles) { if ($root) { "$root\Git\cmd\git.exe" } }
        }
        'btm.exe' {
            "$env:LOCALAPPDATA\Programs\bottom\btm.exe"
            foreach ($root in $programFiles) { if ($root) { "$root\bottom\btm.exe" } }
        }
        'omp.exe' { "$env:LOCALAPPDATA\omp\omp.exe" }
    }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $candidates = @(
        foreach ($directory in $PathEntries) { "$($directory.TrimEnd('\', '/'))\$Executable" }
        $extraPaths
    )
    foreach ($candidate in $candidates) {
        if ($candidate -match '^(?:[a-z]:[\\/]|\\\\)' -and $seen.Add($candidate) -and
            [IO.File]::Exists($candidate)) { $candidate }
    }
}

function Invoke-DotfilesNative {
    param([string]$Executable, [string[]]$Arguments)

    # Проверяем код завершения сами, независимо от настроек вызывающей оболочки.
    $ErrorActionPreference = 'Continue'
    $PSNativeCommandUseErrorActionPreference = $false
    $previous = Get-Variable -Name LASTEXITCODE -Scope Global -ErrorAction Ignore
    $previousValue = if ($previous) { $previous.Value }
    $global:LASTEXITCODE = $null
    try {
        $lastLines = @(& $Executable @Arguments 2>&1 | Select-Object -Last 6)
        $exitCode = $global:LASTEXITCODE
    } catch {
        $lastLines = @($_)
        $exitCode = $null
    } finally {
        if ($previous) { $global:LASTEXITCODE = $previousValue }
        else { Remove-Variable -Name LASTEXITCODE -Scope Global -ErrorAction Ignore }
    }
    [pscustomobject]@{ ExitCode = $exitCode; Output = $lastLines }
}

function Assert-DotfilesNativeSuccess {
    param($Result, [string]$Operation)

    if ($Result.ExitCode -eq 0) { return }
    $status = if ($null -eq $Result.ExitCode) { 'не удалось запустить команду' }
        else { 'код 0x{0:X8}' -f $Result.ExitCode }
    $detail = $Result.Output | ForEach-Object { "$_".Trim() } |
        Where-Object { $_ -match '[\p{L}\p{Nd}]' } | Select-Object -Last 1
    if ($detail) { $status += ": $detail" }
    throw ('{0}: {1}' -f $Operation, $status)
}

function Find-DotfilesExe {
    param([string]$Executable, [string[]]$PathEntries = @(Get-DotfilesPathEntries))

    foreach ($candidate in (Get-DotfilesExeCandidates $Executable $PathEntries)) {
        $result = Invoke-DotfilesNative $candidate @('--version')
        if ($result.ExitCode -eq 0) { return $candidate }
    }
}

function Test-DotfilesPwshVersion {
    param([string]$Version)

    return ($Version -match '^\d+\.\d+\.\d+(?:\.\d+)?$' -and [version]$Version -ge [version]'7.5')
}

function Get-DotfilesPwsh {
    $currentExe = [IO.Path]::Combine($PSHOME, 'pwsh.exe')
    if ((Test-DotfilesPwshVersion $PSVersionTable.PSVersion.ToString()) -and [IO.File]::Exists($currentExe)) {
        return $currentExe
    }
    foreach ($candidate in (Get-DotfilesExeCandidates 'pwsh.exe' @(Get-DotfilesPathEntries))) {
        $result = Invoke-DotfilesNative $candidate @('-NoLogo', '-NoProfile', '-NonInteractive', '-Command', '$PSVersionTable.PSVersion.ToString()')
        if ($result.ExitCode -eq 0 -and $result.Output.Count -eq 1 -and
            (Test-DotfilesPwshVersion $result.Output[0])) { return $candidate }
    }
}

function Get-DotfilesTerminalVersion {
    # Псевдоним wt.exe также существует у Preview; ищем стабильный пакет явно.
    $package = Get-AppxPackage -Name Microsoft.WindowsTerminal -ErrorAction SilentlyContinue -WarningAction SilentlyContinue |
        Where-Object { $_.Status -eq 'Ok' } | Select-Object -First 1
    if ($package) { return [version]$package.Version }
}

function Test-DotfilesNerdFont {
    foreach ($scope in @('HKCU', 'HKLM')) {
        $fonts = Get-Item -LiteralPath "${scope}:\Software\Microsoft\Windows NT\CurrentVersion\Fonts" -ErrorAction SilentlyContinue
        if (-not $fonts) { continue }
        $folder = if ($scope -eq 'HKCU') { "$env:LOCALAPPDATA\Microsoft\Windows\Fonts" }
            else { "$env:WINDIR\Fonts" }
        try {
            foreach ($name in $fonts.GetValueNames()) {
                $face = ($name -replace '\s*\([^)]*\)$', '') -replace '[^a-zA-Z]', ''
                if ($face -notmatch '^JetBrainsMonoNerdFontMono(?:Regular)?$') { continue }
                $file = [string]$fonts.GetValue($name)
                if (-not $file) { continue }
                if (-not [IO.Path]::IsPathRooted($file)) { $file = [IO.Path]::Combine($folder, $file) }
                if ([IO.File]::Exists($file)) { return $true }
            }
        } finally {
            $fonts.Dispose()
        }
    }
    return $false
}

function Install-DotfilesGalleryModule {
    param([string]$Name)

    if (Get-Command Install-PSResource -ErrorAction Ignore) {
        Install-PSResource -Name $Name -Repository PSGallery -Scope CurrentUser -TrustRepository -ErrorAction Stop | Out-Null
    } else {
        if (-not (Get-PackageProvider -Name NuGet -ListAvailable -ErrorAction Ignore |
                Where-Object { $_.Version -ge [version]'2.8.5.201' })) {
            Install-PackageProvider -Name NuGet -MinimumVersion '2.8.5.201' -Scope CurrentUser -Force -ErrorAction Stop | Out-Null
        }
        Install-Module -Name $Name -Repository PSGallery -Scope CurrentUser -Force -ErrorAction Stop | Out-Null
    }
}

function Install-DotfilesNerdFont {
    param([string[]]$PathEntries)

    Write-Host "Установка шрифта: $dotfilesNerdFont…"
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        $principal = [Security.Principal.WindowsPrincipal]::new($identity)
        $elevated = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } finally {
        $identity.Dispose()
    }

    if ($elevated) {
        # В повышенной оболочке Oh My Posh устанавливает шрифты для всех пользователей.
        if (-not (Get-Module -ListAvailable -Name NerdFonts | Where-Object { $_.Version -ge [version]'1.1.2' })) {
            Install-DotfilesGalleryModule 'NerdFonts'
        }
        # Без -Force модуль использует кэш архива и не заменяет другие установленные начертания.
        NerdFonts\Install-NerdFont -Name JetBrainsMono -Variant Mono -Scope CurrentUser -ErrorAction Stop | Out-Null
    } else {
        $posh = Find-DotfilesExe 'oh-my-posh.exe' $PathEntries
        if (-not $posh) { throw 'Для установки шрифта нужен Oh My Posh.' }
        $result = Invoke-DotfilesNative $posh @('font', 'install', 'JetBrainsMono')
        Assert-DotfilesNativeSuccess $result 'Установка шрифта'
    }
    if (-not (Test-DotfilesNerdFont)) { throw 'Шрифт не зарегистрирован в Windows.' }
}

function Initialize-DotfilesWinGet {
    Update-DotfilesProcessPath
    $winget = Find-DotfilesExe 'winget.exe'
    if ($winget) { return $winget }

    Write-Host 'Регистрация App Installer для текущего пользователя…'
    try {
        Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -ErrorAction Stop | Out-Null
    } catch {
        Write-Verbose ('Не удалось зарегистрировать App Installer: {0}' -f $_.Exception.Message)
    }
    Update-DotfilesProcessPath
    $winget = Find-DotfilesExe 'winget.exe'
    if ($winget) { return $winget }

    Write-Host 'Восстановление WinGet из официального модуля Microsoft…'
    $protocol = [Net.ServicePointManager]::SecurityProtocol
    $legacy = $PSVersionTable.PSEdition -eq 'Desktop'
    $processPath = $env:Path
    try {
        if ($legacy) { [Net.ServicePointManager]::SecurityProtocol = $protocol -bor [Net.SecurityProtocolType]::Tls12 }
        if (-not (Get-Module -ListAvailable -Name Microsoft.WinGet.Client)) {
            Install-DotfilesGalleryModule 'Microsoft.WinGet.Client'
        }
        Import-Module Microsoft.WinGet.Client -ErrorAction Stop | Out-Null
        Repair-WinGetPackageManager -ErrorAction Stop | Out-Null
    } catch {
        throw ('Не удалось восстановить WinGet для текущего пользователя: {0}' -f $_.Exception.Message)
    } finally {
        $env:Path = $processPath
        if ($legacy) { [Net.ServicePointManager]::SecurityProtocol = $protocol }
    }
    Update-DotfilesProcessPath
    $winget = Find-DotfilesExe 'winget.exe'
    if (-not $winget) { throw 'WinGet недоступен после восстановления. Проверьте App Installer и псевдоним winget.exe.' }
    return $winget
}

function Install-DotfilesWinGetPackage {
    param([string]$WinGet, [string]$Id, [string]$Name)

    Write-Host "Установка: $Name…"
    $result = Invoke-DotfilesNative $WinGet @('install', '--id', $Id, '--exact', '--source', 'winget',
        '--silent', '--accept-package-agreements', '--accept-source-agreements')
    Update-DotfilesProcessPath
    Assert-DotfilesNativeSuccess $result "WinGet ($Id)"
}

function Initialize-DotfilesRuntime {
    $pwsh = Get-DotfilesPwsh
    if ($pwsh) { return $pwsh }

    $winget = Initialize-DotfilesWinGet
    Install-DotfilesWinGetPackage $winget 'Microsoft.PowerShell' 'PowerShell 7.5+'
    $pwsh = Get-DotfilesPwsh
    if (-not $pwsh) { throw 'После установки не найден рабочий pwsh.exe версии 7.5 или новее.' }
    return $pwsh
}

# Показываем причину сразу, а в итоговый список возвращаем только имя.
function Write-DotfilesPackageFailure([string]$Name, [string]$Reason) {
    Write-Warning ('{0}: {1}' -f $Name, $Reason)
    return $Name
}

function Install-DotfilesPackages {
    if (-not (Test-DotfilesPwshVersion $PSVersionTable.PSVersion.ToString())) {
        throw 'Для установки пакетов требуется PowerShell 7.5 или новее.'
    }
    $hasTerminal = Get-DotfilesTerminalVersion
    $winget = $null
    try {
        $winget = Initialize-DotfilesWinGet
    } catch {
        if (-not $hasTerminal) { throw }
        Write-DotfilesPackageFailure 'WinGet' $_.Exception.Message
    }
    if (-not $hasTerminal) {
        Install-DotfilesWinGetPackage $winget 'Microsoft.WindowsTerminal' 'Windows Terminal'
        if (-not (Get-DotfilesTerminalVersion)) { throw 'После установки стабильный Windows Terminal не зарегистрирован для текущего пользователя.' }
    }

    $pathEntries = @(Get-DotfilesPathEntries)
    foreach ($package in $dotfilesWinGetPackages.GetEnumerator()) {
        $exe = $package.Value.Exe
        if (Find-DotfilesExe $exe $pathEntries) { continue }
        if (-not $winget) {
            $package.Key
            continue
        }
        try {
            Install-DotfilesWinGetPackage $winget $package.Value.Id $package.Key
            $pathEntries = @(Get-DotfilesPathEntries)
            if (-not (Find-DotfilesExe $exe $pathEntries)) { throw "После установки не найден рабочий $exe." }
        } catch {
            Write-DotfilesPackageFailure $package.Key $_.Exception.Message
        }
    }

    if (-not (Test-DotfilesNerdFont)) {
        try {
            Install-DotfilesNerdFont $pathEntries
        } catch {
            Write-DotfilesPackageFailure $dotfilesNerdFont $_.Exception.Message
        }
    }

    $moduleNames = @(Get-Module -ListAvailable -Name $dotfilesGalleryModules | Select-Object -ExpandProperty Name)
    foreach ($module in $dotfilesGalleryModules) {
        if ($module -in $moduleNames) { continue }
        try {
            Write-Host "Установка модуля: $module…"
            Install-DotfilesGalleryModule $module
            if (-not (Get-Module -ListAvailable -Name $module)) { throw 'Модуль недоступен в PowerShell.' }
        } catch {
            Write-DotfilesPackageFailure $module $_.Exception.Message
        }
    }
}

function Install-DotfilesAgent {
    if (Find-DotfilesExe 'omp.exe') { return }
    try {
        $winget = Initialize-DotfilesWinGet
        Install-DotfilesWinGetPackage $winget 'can1357.oh-my-pi' 'omp'
        if (-not (Find-DotfilesExe 'omp.exe')) { throw 'После установки не найден рабочий omp.exe.' }
    } catch {
        Write-DotfilesPackageFailure 'omp' $_.Exception.Message
    }
}

function Get-DotfilesMissing {
    $pwsh = Get-DotfilesPwsh
    $pathEntries = @(Get-DotfilesPathEntries)
    if (-not $pwsh) { 'PowerShell 7.5+' }
    # Для диагностики достаточно файлов и псевдонимов. Не запускаем WinGet и утилиты.
    if (-not (Get-DotfilesExeCandidates 'winget.exe' $pathEntries)) { 'WinGet' }
    if (-not (Get-DotfilesTerminalVersion)) { 'Windows Terminal' }
    foreach ($package in $dotfilesWinGetPackages.GetEnumerator()) {
        if (-not (Get-DotfilesExeCandidates $package.Value.Exe $pathEntries)) { $package.Key }
    }
    if (-not (Test-DotfilesNerdFont)) { $dotfilesNerdFont }

    if ($pwsh -and -not (Test-DotfilesPwshVersion $PSVersionTable.PSVersion.ToString())) {
        # В 5.1 и 7 разные каталоги модулей текущего пользователя.
        $result = Invoke-DotfilesNative $pwsh @('-NoLogo', '-NoProfile', '-NonInteractive', '-Command',
            'Get-Module -ListAvailable -Name Terminal-Icons,posh-git | Select-Object -ExpandProperty Name | Sort-Object -Unique')
        $moduleNames = if ($result.ExitCode -eq 0) { $result.Output }
    } else {
        $moduleNames = Get-Module -ListAvailable -Name $dotfilesGalleryModules | Select-Object -ExpandProperty Name
    }
    foreach ($module in $dotfilesGalleryModules) {
        if ($module -notin $moduleNames) { $module }
    }
}
