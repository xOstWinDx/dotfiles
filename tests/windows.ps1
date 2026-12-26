#requires -Version 7.5
# Не запускает WinGet и не читает пользовательские конфиги.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../windows/state.ps1"
. "$PSScriptRoot/../windows/terminal.ps1"
. "$PSScriptRoot/../windows/deploy.ps1"

function Assert-True([bool]$Condition, [string]$Message) {
    if (!$Condition) { throw $Message }
}
function Assert-Error([scriptblock]$Run, [string]$Expected) {
    try { & $Run } catch {
        if ($_.Exception.Message -notmatch $Expected) { throw }
        return
    }
    throw "Ожидалась ошибка: $Expected"
}

$root = Join-Path ([IO.Path]::GetTempPath()) "dotfiles тест $([guid]::NewGuid())"
try {
    $layout = Get-DotfilesLayout $root
    foreach ($path in @($layout.Targets.Values) + $layout.Backups) {
        if (!$path.StartsWith($root + [IO.Path]::DirectorySeparatorChar)) { throw "Путь вне временного профиля: $path" }
    }
    $wt = $layout.Targets['terminal/settings.json']
    $ps = $layout.Targets['profile.ps1']
    $git = $layout.Targets['git/config']
    $logo = $layout.Targets['fastfetch/ridge.ans']
    $agent = '%LOCALAPPDATA%\omp\omp.exe'
    $plan = @(Get-DotfilesPlan $layout '' $false $false $false)
    Assert-True (!(Test-Path -LiteralPath $root)) 'Одно построение плана изменило файлы.'
    Invoke-DotfilesPlan $layout $plan
    $settings = Get-Content -LiteralPath $wt -Raw | ConvertFrom-Json
    Assert-True ($settings.profiles.list.commandline -match '^pwsh.exe -NoLogo' -and $settings.defaultProfile -in $settings.profiles.list.guid) 'Не запускается PowerShell по умолчанию.'
    Assert-True ('omp' -notin $settings.profiles.list.name -and !(Test-Path $layout.Targets['terminal/omp.yml'])) 'Профиль отсутствующего агента не должен появляться.'
    Assert-True ($settings.profiles.defaults.font.face -eq 'JetBrainsMono Nerd Font Mono' -and (Test-Path $layout.Targets['terminal/caret.hlsl'])) 'Нет шрифта или ресурса каретки.'
    Assert-True ('unbound' -in $settings.keybindings.id -and 'alt+shift+z' -in $settings.keybindings.keys) 'Нет клавиш нового Terminal на чистой системе.'
    $legacy = Get-DotfilesTerminalSettings '{"actions":[{"command":"paste","keys":["ctrl+c","ctrl+v"]}]}' '' $false ([version]'1.18') | ConvertFrom-Json
    Assert-True (!$legacy.keybindings -and $legacy.actions[0].keys.Count -eq 2 -and $legacy.actions.Count -eq 5) 'Затёрты пользовательские сочетания в старом Terminal.'
    Assert-True ($legacy.actions.Where({ $_.keys -eq 'alt+enter' })[0].command -eq 'unbound' -and $legacy.actions.Where({ $_.keys -eq 'alt+shift+z' })[0].command -eq 'togglePaneZoom') 'Не работают клавиши Terminal до 1.22.'
    Assert-True (@(Get-DotfilesPlan $layout '' $false $false $false).Count -eq 0) 'Повторное развёртывание не идемпотентно.'
    $settings.theme = 'Catppuccin Mocha'
    $savedByTerminal = $settings | ConvertTo-Json -Depth 100 -Compress
    Assert-True ((Get-DotfilesTerminalSettings $savedByTerminal '' $false) -ceq $savedByTerminal) 'Terminal сохранил тему строкой, но установщик требует лишнюю перезапись.'
    $settings.theme = 'light'
    $changed = Get-DotfilesTerminalSettings ($settings | ConvertTo-Json -Depth 100) '' $false | ConvertFrom-Json
    Assert-True ($changed.theme.dark -eq 'Catppuccin Mocha' -and $changed.theme.light -eq 'Catppuccin Mocha') 'Другая строковая тема ошибочно признана настроенной.'
    Invoke-DotfilesPlan $layout @(Get-DotfilesRestorePlan $layout '')
    Assert-True (!(Test-Path $wt) -and !(Test-Path $ps) -and !(Test-Path $logo)) 'Откат не убрал созданные файлы.'

    $original = @'
{
  // JSONC: неизвестные поля, одна привязка, профиль WSL и тема владельца
  "other": "2026-03-01T04:05:06.010Z",
  "profiles": { "defaults": { "font": { "features": { "liga": 0 } } }, "list": [
    { "source": "Microsoft.WSL", "name": "Linux", "guid": "{00112233-0000-0000-0000-112233445566}" },
    { "source": "Windows.Terminal.PowershellCore", "name": "PowerShell", "guid": "{574e775e-4f2a-5b96-ac1e-a2962a402336}" }
  ] },
  "schemes": [{ "name": "Моя тема" }],
  "actions": [{ "id": "mine", "command": "paste" }],
  "keybindings": [{ "keys": "ctrl+c", "id": "mine" }],
  "newTabMenu": [{ "type": "profile", "profile": "Linux" }],
}
'@
    $profileCode = "# Сохранить строку`r`n`$env:MY_OPTION = 'yes'`r`n"
    $userGit = "[core]`npager = less`n"
    Write-DotfilesFile $wt ([Text.Encoding]::UTF8.GetBytes($original))
    Write-DotfilesFile $ps ([Text.Encoding]::UTF8.GetBytes($profileCode))
    Write-DotfilesFile $git ([Text.Encoding]::UTF8.GetBytes($userGit))
    Write-DotfilesFile $logo ([byte[]]::new(0))
    Invoke-DotfilesPlan $layout @(Get-DotfilesPlan $layout $agent $true $false $false)
    $settings = Get-Content -LiteralPath $wt -Raw | ConvertFrom-Json -DateKind String
    Assert-True ($settings.other -ceq '2026-03-01T04:05:06.010Z' -and 'Linux' -in $settings.profiles.list.name -and 'Моя тема' -in $settings.schemes.name) 'Утрачены личные параметры JSONC.'
    Assert-True ($settings.profiles.list.Count -eq 3 -and $settings.profiles.defaults.font.features.liga -eq 0) 'Дубль PowerShell или потеря вложенного параметра.'
    $omp = $settings.profiles.list | Where-Object name -eq 'omp'
    Assert-True ($omp.commandline.Contains('"%LOCALAPPDATA%\omp\omp.exe" --config') -and $omp.guid -in $settings.newTabMenu.profile) 'Не создан рабочий пункт omp.'
    Assert-True ($settings.keybindings.Where({ $_.keys -eq 'ctrl+c' }).Count -eq 1 -and $settings.keybindings[0].id -eq 'mine') 'Перехвачена клавиша пользователя.'
    $zoom = $settings.keybindings | Where-Object keys -eq 'alt+shift+z'
    Assert-True ($zoom.id -in $settings.actions.id -and 'unbound' -in $settings.keybindings.id) 'Неверная связь современных действий с клавишами.'
    Assert-True ([IO.File]::ReadAllText($ps).StartsWith($profileCode) -and [IO.File]::ReadAllText($git).EndsWith($userGit)) 'Код пользователя или приоритет Git изменён.'
    Assert-True (@(Get-DotfilesPlan $layout $agent $true $false $false).Count -eq 0) 'Повторное слияние меняет конфиг.'
    $replaced = @(Get-DotfilesPlan $layout $agent $true $true $false)
    Assert-True ($replaced.Count -eq 1 -and $replaced[0].Key -eq 'profile.ps1' -and (ConvertFrom-DotfilesBytes $replaced[0].After) -notmatch 'MY_OPTION') 'Замена профиля задела лишние файлы.'
    Invoke-DotfilesPlan $layout @(Get-DotfilesRestorePlan $layout '')
    Assert-True ([IO.File]::ReadAllText($ps) -ceq $profileCode -and [IO.File]::ReadAllText($wt) -ceq $original -and [IO.File]::ReadAllText($git) -ceq $userGit) 'Откат не вернул исходное содержимое.'
    Assert-True ([IO.FileInfo]::new($logo).Length -eq 0) 'Откат удалил существовавший пустой файл.'

    Write-DotfilesFile $wt ([byte[]]::new(128))
    Invoke-DotfilesPlan $layout @(Get-DotfilesPlan $layout '' $false $false $false)
    $fixed = Get-Content -LiteralPath $wt -Raw | ConvertFrom-Json
    Assert-True ('PowerShell' -in $fixed.profiles.list.name) 'Повреждённый NUL-файл не исправлен.'
    Invoke-DotfilesPlan $layout @(Get-DotfilesRestorePlan $layout '')
    Assert-True ([Convert]::ToHexString([IO.File]::ReadAllBytes($wt)) -eq ('00' * 128)) 'Побайтовый откат NUL-файла не выполнен.'
    Assert-Error { Get-DotfilesTerminalSettings '{broken' '' $false } 'RepairTerminal'
    $recovered = Get-DotfilesTerminalSettings '{broken' '' $true | ConvertFrom-Json
    Assert-True ('PowerShell' -in $recovered.profiles.list.name) 'Явное исправление JSON не сработало.'
    Assert-Error { Get-DotfilesProfile "# >>> dotfiles >>>`n`$x=1" $false } 'границы'

    # Изменение в Terminal между подготовкой плана и записью последнего файла.
    $plan = @(Get-DotfilesPlan $layout '' $false $false $false)
    [IO.File]::WriteAllText($wt, '{"theme":"light"}')
    Assert-Error { Invoke-DotfilesPlan $layout $plan } 'изменился'
    Assert-True ([IO.File]::ReadAllText($wt) -ceq '{"theme":"light"}' -and [IO.File]::ReadAllText($ps) -ceq $profileCode -and !(Test-Path $layout.Targets['terminal/caret.hlsl'])) 'Частичная установка или потеря параллельной правки.'
    $backup = Get-ChildItem -LiteralPath $layout.Backups -Directory | Sort-Object Name -Descending | Select-Object -First 1
    [IO.File]::WriteAllText((Join-Path $backup.FullName 'profile.ps1'), 'changed')
    Assert-Error { $null = @(Get-DotfilesRestorePlan $layout $backup.Name) } 'Повреждена'
    Assert-Error { Get-DotfilesRestorePlan $layout '../outside' } 'резервной копии'
    Write-Host 'OK: чистый профиль, JSONC, omp, слияние, повтор, откат, повреждения, параллельная правка.'
} finally {
    if ([IO.Directory]::Exists($root)) { [IO.Directory]::Delete($root, $true) }
}
