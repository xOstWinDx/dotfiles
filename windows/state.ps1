function Read-DotfilesFile([string]$Path) {
    $file = [IO.FileInfo]::new($Path)
    if ($file.LinkTarget -or [IO.Directory]::Exists($Path)) { throw "Вместо файла ссылка или каталог: $Path" }
    if ($file.Exists) { return ,([IO.File]::ReadAllBytes($Path)) }
}

function Test-DotfilesEqual($A, $B) {
    if ($null -eq $A -or $null -eq $B) { return $null -eq $A -and $null -eq $B }
    return [Linq.Enumerable]::SequenceEqual[byte]($A, $B)
}

function New-DotfilesChange($Key, $Path, $Before, $After) {
    if (!(Test-DotfilesEqual $Before $After)) {
        [pscustomobject]@{ Key = $Key; Path = $Path; Before = $Before; After = $After }
    }
}

function Write-DotfilesFile($Path, $Bytes) {
    if ($null -eq $Bytes) { [IO.File]::Delete($Path); return }
    $parent = [IO.Path]::GetDirectoryName($Path)
    $null = [IO.Directory]::CreateDirectory($parent)
    $temp = Join-Path $parent ([IO.Path]::GetRandomFileName())
    try {
        [IO.File]::WriteAllBytes($temp, $Bytes)
        [IO.File]::Move($temp, $Path, $true)
    } finally { [IO.File]::Delete($temp) }
}

function Get-DotfilesHash($Bytes) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes))
}

function Get-DotfilesRestorePlan($Layout, [string]$Backup) {
    $format = '^\d{8}-\d{9}-[0-9a-f]{8}$'
    if (!$Backup) {
        $Backup = Get-ChildItem -LiteralPath $Layout.Backups -Directory -ErrorAction Ignore |
            Where-Object { $_.Name -match $format -and [IO.File]::Exists((Join-Path $_.FullName 'manifest.json')) } |
            Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty Name
    }
    if (!$Backup -or $Backup -notmatch $format) { throw 'Нет резервной копии. Для -Backup укажите имя каталога снимка.' }
    $dir = Join-Path $Layout.Backups $Backup
    $manifest = Get-Content -LiteralPath (Join-Path $dir 'manifest.json') -Raw | ConvertFrom-Json -AsHashtable -NoEnumerate
    if ($manifest -isnot [Collections.IDictionary] -or !$manifest.Count) { throw 'Неверный манифест резервной копии.' }
    Write-Host "Восстановление из $dir"
    foreach ($key in $manifest.psbase.Keys) {
        if (!$Layout.Targets.Contains($key)) { throw "Неизвестный файл в манифесте: $key" }
        $path = $Layout.Targets[$key]
        $bytes = $null
        if ($null -ne $manifest[$key]) {
            $bytes = Read-DotfilesFile (Join-Path $dir $key)
            if ($null -eq $bytes -or (Get-DotfilesHash $bytes) -ne $manifest[$key]) { throw "Повреждена резервная копия: $key" }
        }
        New-DotfilesChange $key $path (Read-DotfilesFile $path) $bytes
    }
}

function Invoke-DotfilesPlan($Layout, $Plan) {
    if (!$Plan.Count) { Write-Host 'Конфигурация уже актуальна.'; return }
    $id = (Get-Date -Format 'yyyyMMdd-HHmmssfff') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    $dir = Join-Path $Layout.Backups $id
    $manifest = [ordered]@{}
    foreach ($change in $Plan) {
        # null означает, что до установки файла не было. Пустой файл — не null.
        $manifest[$change.Key] = $null
        if ($null -ne $change.Before) {
            Write-DotfilesFile (Join-Path $dir $change.Key) $change.Before
            $manifest[$change.Key] = Get-DotfilesHash $change.Before
        }
    }
    $json = ConvertTo-Json -InputObject $manifest
    Write-DotfilesFile (Join-Path $dir 'manifest.json') ([Text.Encoding]::UTF8.GetBytes($json))
    Write-Host "Резервная копия: $dir"
    $written = 0
    try {
        foreach ($change in $Plan) {
            if (!(Test-DotfilesEqual (Read-DotfilesFile $change.Path) $change.Before)) {
                throw "Файл изменился во время установки: $($change.Path). Повторите запуск."
            }
            Write-DotfilesFile $change.Path $change.After
            $written++
        }
    } catch {
        $failure = $_
        for ($i = $written - 1; $i -ge 0; $i--) {
            $change = $Plan[$i]
            try {
                if (Test-DotfilesEqual (Read-DotfilesFile $change.Path) $change.After) {
                    Write-DotfilesFile $change.Path $change.Before
                } else { Write-Warning "При откате сохранена параллельная правка: $($change.Path)" }
            } catch { Write-Warning "Не удалось вернуть $($change.Path). Копия: $dir" }
        }
        throw $failure
    }
    Write-Host "Изменено файлов: $written. Снимок для восстановления: $id"
}
