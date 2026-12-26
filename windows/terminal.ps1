# Windows Terminal хранит в settings.json и настройки пользователя, и динамические
# профили. Обновляем только указанные поля, а не весь документ из шаблона.
function Merge-DotfilesObject($Target, $Overlay) {
    foreach ($key in $Overlay.psbase.Keys) {
        $value = $Overlay[$key]
        if ($value -is [Collections.IDictionary] -and $Target[$key] -is [Collections.IDictionary]) {
            Merge-DotfilesObject $Target[$key] $value
        } else {
            $Target[$key] = $value
        }
    }
}

function Merge-DotfilesEntry($Parent, $List, $Key, $Entry) {
    foreach ($item in $Parent[$List]) {
        if ($item[$Key] -eq $Entry[$Key]) {
            Merge-DotfilesObject $item $Entry
            return
        }
    }
    $Parent[$List] += @($Entry)
}

function Add-DotfilesBindings($Settings, $Template, [version]$TerminalVersion) {
    # До Terminal 1.22 клавиша была частью самой команды. На новой машине
    # settings.json может ещё не существовать — формат определяем по пакету.
    $legacy = $TerminalVersion -and $TerminalVersion -lt [version]'1.22'
    $taken = @{}
    foreach ($list in 'actions', 'keybindings') {
        foreach ($entry in $Settings[$list]) {
            if ($entry -isnot [Collections.IDictionary]) { continue }
            foreach ($key in $entry['keys']) { if ($key) { $taken[$key] = $true } }
        }
    }
    if (!$legacy) { $Settings.keybindings ??= @() }
    foreach ($binding in $Template.keybindings) {
        $key = $binding['keys']
        if ($taken[$key]) { continue }
        $action = $Template.actions.Where({ $_.id -eq $binding.id }, 'First')[0]
        if ($legacy) {
            $Settings.actions += @([ordered]@{ keys = $key; command = $action.command ?? 'unbound' })
        } else {
            if ($action) { Merge-DotfilesEntry $Settings 'actions' 'id' $action }
            $Settings.keybindings += @($binding)
        }
    }
}

function Get-DotfilesTerminalSettings([string]$Text, [string]$AgentExe, [bool]$Repair, [version]$TerminalVersion) {
    # Файл, целиком заполненный NUL после сбоя Terminal, не содержит JSON.
    # Любой другой нечитаемый документ заменяем только по явной просьбе.
    if ($Text -match '^[\s\x00]*$') {
        $settings = [ordered]@{}
        if ($Text.Length) { Write-Warning 'Пустой settings.json: создам новый, сохранив оригинал.' }
    } else {
        try {
            $settings = ConvertFrom-Json -InputObject $Text -AsHashtable -DateKind String -NoEnumerate -ErrorAction Stop
            if ($settings -isnot [Collections.IDictionary]) { throw 'Ожидался объект.' }
        } catch {
            if (!$Repair) { throw 'Не удалось прочитать settings.json. Исправьте JSON или укажите -RepairTerminal для замены с резервной копией.' }
            Write-Warning 'Повреждённый settings.json будет заменён с сохранением оригинала.'
            $settings = [ordered]@{}
        }
    }
    $before = ConvertTo-Json -InputObject $settings -Depth 100
    $template = Get-Content -LiteralPath "$PSScriptRoot/terminal/settings.json" -Raw | ConvertFrom-Json -AsHashtable
    $shell, $agent = $template.profiles.list
    $template.profiles.Remove('list')

    if ($settings.profiles -is [array]) { $settings.profiles = [ordered]@{ list = $settings.profiles } }
    $settings.profiles ??= [ordered]@{}
    $settings.profiles.list ??= @()
    $settings.actions ??= @()
    $profiles = $settings.profiles.list
    # Используем уже созданный Terminal профиль стабильного pwsh. Если источника
    # ещё нет, у собственного профиля не будет зависимости от версии MSIX.
    $generated = '{574e775e-4f2a-5b96-ac1e-a2962a402336}'
    $source = 'Windows.Terminal.PowershellCore'
    if ($shell.guid -notin $profiles.guid -and $source -notin $settings.disabledProfileSources) {
        if ($profiles.Where({ $_.guid -eq $generated -and $_.source -eq $source }).Count) {
            $shell.guid = $generated
        } elseif (!$profiles.Count -and !$settings.Contains('disabledProfileSources')) {
            $settings.disabledProfileSources = @($source)
        }
    }
    # Не меняем реестр. На системе с политикой по умолчанию разрешаем локальный
    # профиль только процессу этой вкладки, не отменяя явно заданных ограничений.
    $policies = Get-ExecutionPolicy -List | Where-Object { $_.Scope -ne 'Process' -and $_.ExecutionPolicy -ne 'Undefined' }
    if (!$policies) { $shell.commandline += ' -ExecutionPolicy RemoteSigned' }
    elseif (@($policies)[0].ExecutionPolicy -in 'Restricted', 'AllSigned') {
        Write-Warning 'Действующая политика PowerShell может запрещать локальный неподписанный профиль. Политика не изменена.'
    }
    $template.defaultProfile = $shell.guid
    $managed = @($shell)
    if ($AgentExe) {
        $agent.commandline = $agent.commandline.Replace('omp.exe', ('"' + $AgentExe + '"'))
        $managed += $agent
    }
    foreach ($entry in $managed) {
        Merge-DotfilesEntry $settings.profiles 'list' 'guid' $entry
    }
    if (!$settings.Contains('newTabMenu')) {
        $settings.newTabMenu = @(foreach ($entry in $managed) { [ordered]@{ type = 'profile'; profile = $entry.guid } })
        $settings.newTabMenu += @(@{ type = 'remainingProfiles' })
    } elseif ('remainingProfiles' -notin $settings.newTabMenu.type) {
        foreach ($entry in $managed) {
            if ($entry.guid -notin $settings.newTabMenu.profile -and $entry.name -notin $settings.newTabMenu.profile) {
                $settings.newTabMenu += @([ordered]@{ type = 'profile'; profile = $entry.guid })
            }
        }
    }
    foreach ($list in 'schemes', 'themes') {
        $settings[$list] ??= @()
        foreach ($entry in $template[$list]) { Merge-DotfilesEntry $settings $list 'name' $entry }
        $template.Remove($list)
    }
    Add-DotfilesBindings $settings $template $TerminalVersion
    $template.Remove('actions')
    $template.Remove('keybindings')
    # Terminal сам сворачивает одинаковые light/dark в строку при сохранении.
    if ($settings.theme -is [string] -and $settings.theme -ceq $template.theme.light -and $settings.theme -ceq $template.theme.dark) {
        $template.Remove('theme')
    }
    Merge-DotfilesObject $settings $template
    $after = ConvertTo-Json -InputObject $settings -Depth 100
    if ($after -ceq $before) { return $Text }
    return $after + "`n"
}
