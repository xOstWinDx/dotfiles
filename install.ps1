#requires -Version 5.1
<#
.SYNOPSIS
    Установка терминала Windows и пользовательских конфигов.
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -WithOmp
.EXAMPLE
    .\install.ps1 Deploy -DryRun
.EXAMPLE
    .\install.ps1 Restore -Backup 20261201-153002118-a1b2c3d4
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('Install', 'Deploy', 'Doctor', 'Restore')]
    [string]$Action = 'Install',
    [switch]$DryRun,
    [switch]$WithOmp,
    [switch]$ReplaceProfile,
    [switch]$RepairTerminal,
    [string]$Backup,
    [ValidatePattern('\S')]
    [string]$TargetRoot
)

$ErrorActionPreference = 'Stop'
try {
    if ($env:OS -ne 'Windows_NT') { throw 'Для Linux используйте bash install.sh.' }
    if ($TargetRoot -and $Action -eq 'Install') { throw 'Для отдельного каталога используйте Deploy -TargetRoot <путь> без установки пакетов.' }
    if ($Backup -and $Action -ne 'Restore') { throw '-Backup применим только к Restore.' }
    if ($WithOmp -and $Action -notin 'Install', 'Doctor') { throw '-WithOmp применим только к Install и Doctor. Deploy находит уже установленный omp.' }
    if (($ReplaceProfile -or $RepairTerminal) -and $Action -notin 'Install', 'Deploy') { throw 'Выберите Install или Deploy для изменения конфигурации.' }
    $install = $Action -eq 'Install' -and !$DryRun
    . "$PSScriptRoot\windows\packages.ps1"

    # До этого места достаточно штатного Windows PowerShell. Ничего не ставим
    # при диагностике, просмотре плана, развёртывании конфигов или откате.
    if ($PSVersionTable.PSVersion -lt [version]'7.5') {
        $runtime = if ($install) { Initialize-DotfilesRuntime } else { Get-DotfilesPwsh }
        if (!$runtime) {
            if ($Action -eq 'Doctor' -or ($Action -eq 'Install' -and $DryRun)) {
                Write-Host "Не найдены: $(@(Get-DotfilesMissing) -join ', ')"
                if ($WithOmp) { Write-Host 'Дополнительно: oh-my-pi (omp).' }
                Write-Host 'После установки PowerShell 7.5+ будут настроены Terminal, профиль PowerShell и утилиты. Изменений нет.'
                if ($Action -eq 'Doctor') { exit 1 }
                exit 0
            }
            throw 'Нужен PowerShell 7.5+. Для установки запустите install.ps1 без указания действия.'
        }
        $forward = @($Action)
        foreach ($argName in 'DryRun', 'WithOmp', 'ReplaceProfile', 'RepairTerminal', 'Verbose') {
            if ($PSBoundParameters[$argName]) { $forward += "-$argName" }
        }
        if ($Backup) { $forward += @('-Backup', $Backup) }
        if ($TargetRoot) { $forward += @('-TargetRoot', $TargetRoot) }
        & $runtime -NoLogo -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath @forward
        exit $LASTEXITCODE
    }

    . "$PSScriptRoot\windows\state.ps1"
    . "$PSScriptRoot\windows\terminal.ps1"
    . "$PSScriptRoot\windows\deploy.ps1"
    $layout = Get-DotfilesLayout $TargetRoot
    $issues = @()
    if ($Action -eq 'Restore') {
        $plan = @(Get-DotfilesRestorePlan $layout $Backup)
    } else {
        if ($install) {
            $issues = @(Install-DotfilesPackages)
            if ($WithOmp -and !(Get-DotfilesAgentPath)) { $issues += @(Install-DotfilesAgent) }
        }
        $agentExe = Get-DotfilesAgentPath
        if ($Action -eq 'Doctor' -or ($Action -eq 'Install' -and $DryRun)) {
            $missing = @(Get-DotfilesMissing)
            if ($WithOmp -and !$agentExe) { $missing += 'oh-my-pi (omp)' }
            if ($missing.Count) { Write-Host "Не найдены: $($missing -join ', ')" }
            else { Write-Host 'Зависимости найдены.' }
            if ($Action -eq 'Doctor') { $issues += $missing }
        }
        if ($Action -eq 'Install' -and $DryRun -and $WithOmp -and !$agentExe) { $agentExe = 'omp.exe' }
        $delta = ($Action -eq 'Install' -and $DryRun) -or [bool](Get-Command delta.exe -CommandType Application -ErrorAction Ignore)
        if (!$TargetRoot) { $layout.TerminalVersion = Get-DotfilesTerminalVersion }
        $plan = @(Get-DotfilesPlan $layout $agentExe $delta $ReplaceProfile $RepairTerminal)
    }
    if ($DryRun -or $Action -eq 'Doctor') {
        foreach ($item in $plan) {
            $verb = if ($null -eq $item.After) { 'Удалить' } elseif ($null -eq $item.Before) { 'Создать' } else { 'Обновить' }
            Write-Host "  $verb`: $($item.Path)"
        }
        Write-Host "Различий в конфигурации: $($plan.Count). Ничего не изменено."
        if ($Action -eq 'Doctor' -and ($issues.Count -or $plan.Count)) { exit 1 }
    } else {
        Invoke-DotfilesPlan $layout $plan
        if ($issues.Count) { throw "Установлено не всё: $($issues -join '; '). Устраните причину и повторите Install." }
        if (!$TargetRoot -and $Action -ne 'Restore') { Write-Host 'Перезапустите Windows Terminal. В настроенном PowerShell доступна памятка devhelp.' }
    }
    exit 0
} catch {
    Write-Verbose $_.ScriptStackTrace
    Write-Error -Message $_.Exception.Message -ErrorAction Continue
    exit 1
}
