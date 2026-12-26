# dotfiles

Два независимых способа настроить терминал: **Windows Terminal + PowerShell 7** с Catppuccin Mocha и **Bash + Starship** с Tokyo Night на Linux. На Windows не нужны WSL, Bash и заранее установленный Git. На Linux не нужен PowerShell.

[Windows](#windows) · [Клавиши и агенты](#клавиши-и-агенты) · [Резервные копии](#резервные-копии-в-windows) · [Linux](#linux) · [Проверка проекта](#проверка-проекта)

## Windows

### Установка одной командой

Откройте **Windows PowerShell** из меню «Пуск» от обычного пользователя. Если репозиторий уже скачан, выполните в его папке:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -WithOmp
```

**На новом компьютере** скопируйте следующий блок целиком. Это одна команда PowerShell: она скачивает снимок ветки `main` с GitHub, распаковывает его во временную папку, запускает тот же `install.ps1` и удаляет временные файлы. Установленные конфиги не зависят от этой папки.

```powershell
& {
    $ErrorActionPreference = 'Stop'
    $dir = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
    try {
        Invoke-WebRequest -UseBasicParsing https://codeload.github.com/xOstWinDx/dotfiles/zip/refs/heads/main -OutFile "$dir.zip"
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory("$dir.zip", $dir)
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$dir\dotfiles-main\install.ps1" -WithOmp
        if ($LASTEXITCODE) { throw "Установка завершилась с кодом $LASTEXITCODE. См. сообщение выше." }
    } finally {
        Remove-Item -LiteralPath "$dir.zip", $dir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
```

`-WithOmp` устанавливает [oh-my-pi](https://github.com/can1357/oh-my-pi) для работы с ИИ. Если агент не нужен, уберите ключ. Уже установленный `omp.exe` обнаруживается автоматически. **Oh My Posh** — отдельная программа, она отвечает только за вид приглашения PowerShell.

Ориентир — актуальная Windows 11 x64, штатный Windows PowerShell 5.1, доступ к GitHub, WinGet и PowerShell Gallery. Сначала установщик ищет PowerShell 7.5+ и WinGet, при необходимости регистрирует App Installer или восстанавливает его через `Microsoft.WinGet.Client`. Затем устанавливает недостающие программы. WinGet принимает условия источника и пакетов; отдельные установщики могут показать запрос UAC. Запускать весь скрипт от администратора не требуется.

Скачивайте код из доверенной ветки. Чтобы сначала его проверить, используйте локальную копию и `-DryRun`. `Bypass` действует только в процессе установки: скрипт не меняет политику Windows или PowerShell в реестре и не разблокирует файлы целыми каталогами. Если постоянная политика не задана, настроенная вкладка запускает `pwsh` с `RemoteSigned`. Явные ограничения и групповые политики остаются в силе.

После установки **закройте все окна Windows Terminal и откройте его снова**, чтобы обновились шрифты и `PATH`. Введите `devhelp` для краткой памятки. Если пакет не установился, причина появится сразу, а в конце останется список пропусков. Исправьте причину и повторите ту же команду: уже установленные инструменты пропускаются.

### Что получится

| Область | Настройка |
| --- | --- |
| Windows Terminal | Стабильная версия, PowerShell по умолчанию, Catppuccin Mocha, JetBrainsMono Nerd Font Mono 11, полупрозрачный фон и приглушённые неактивные панели. |
| Каретка | Мигающая вертикальная черта. Локальный [шейдер](windows/terminal/caret.hlsl) укорачивает и утолщает её, не меняя системный курсор. Это экспериментальная функция Terminal. |
| Приглашение | [Oh My Posh](windows/powershell/prompt.omp.json): текущий каталог, ветка и изменения Git, Python-окружение, долгие команды и ненулевой код выхода. Предыдущие приглашения сворачиваются. |
| Ввод | PSReadLine, подсказки из истории, поиск через `fzf`, дополнение SSH по именам `Host` из локального `~/.ssh/config`, значки Terminal-Icons. |
| Файлы | `lsd`, `fd`, `rg`, `bat`, `zoxide`, Yazi с русскими клавишами выхода. `ff` ищет файлы с предпросмотром, `z` переходит к часто посещаемым папкам. |
| Разработка | Git for Windows, `posh-git`, `lazygit`, `delta` для просмотра изменений, `uv` для Python. `venv` активирует существующее `.venv`. |
| Система | `btm` открывает монитор bottom. Fastfetch с ANSI-пейзажем показывается в домашней папке в окне Terminal от 100×28, а не в каждой панели проекта. |

Интерактивная часть профиля не загружается в обычных запусках `pwsh -File`, `pwsh -Command`, `-NonInteractive` и при перенаправленном вводе или выводе. Программы и агенты не получают приветствие и цветное приглашение вместо результата команды.

### Клавиши и агенты

| Клавиши | Действие |
| --- | --- |
| `Tab`, `↑` / `↓`, `→` | Меню автодополнения, поиск по префиксу, принятие подсказки. |
| `Ctrl+R` / `Ctrl+T` | Найти команду в истории без автоматического выполнения / вставить путь к файлу. |
| `Alt+C` / `Alt+С` | Открыть Yazi. `q` или `й` — перейти в выбранную папку, `Q` или `Й` — остаться в исходной. |
| `Alt+O` / `Alt+Щ` | Открыть `omp` в **текущей папке**. От 132 колонок — справа в панели шириной 62%, в узком окне — в новой вкладке. |
| `Alt+Shift+D` | Разделить вкладку с текущим профилем. |
| `Alt+Shift+Z` | Развернуть активную панель или вернуться к разделённому виду. |
| `Alt+стрелка` / `Ctrl+Shift+W` | Перейти в соседнюю панель / закрыть активную. Последняя панель закрывает вкладку. |
| `Alt+Enter` | Передать сочетание приложению вместо переключения Terminal на полный экран. |

В профиле `omp` — компактный вывод инструментов, просмотр работы субагентов, мышь, состояние в заголовке и уведомление на панели задач. [Дополнительный конфиг](windows/terminal/omp.yml) передаётся только этому профилю. Провайдера и вход в аккаунт настройте в самом агенте. Скрипт не переносит `~/.omp`, токены, историю, ключи SSH, адреса серверов или персональные GUID дистрибутивов WSL.

### Управление и обновление

Команды ниже выполняются из локальной копии репозитория в PowerShell 7.5+. Если выполнение локальных сценариев ограничено, используйте `pwsh.exe -NoProfile -ExecutionPolicy Bypass -File .\install.ps1` с теми же аргументами.

```powershell
.\install.ps1 Install -DryRun -WithOmp       # план без загрузок и изменений
.\install.ps1 Doctor -WithOmp                # чего не хватает и какие файлы отличаются
.\install.ps1 Deploy                         # только конфиги, без установки программ
.\install.ps1 Deploy -TargetRoot .\preview   # отдельное дерево файлов вместо живого профиля
.\install.ps1 Restore -DryRun                # посмотреть, что вернёт последний снимок
.\install.ps1 Restore                        # вернуть состояние до последнего изменения
```

Для обновления скачайте новую версию или выполните `git pull --ff-only` и повторите `Install` либо `Deploy`. При установке из временного архива можно просто повторить команду с GitHub. `Deploy` подключает `omp` и конфиг Delta только при наличии соответствующих программ. `Doctor` завершится с кодом `1`, если нашёл пропуски или отличия. Скрипт не запускает общее обновление всех пакетов Windows.

### Резервные копии в Windows

- **Terminal:** меняются общие параметры оформления, профиль PowerShell, профиль установленного `omp` и одноимённая тема. Остальные профили, схемы и занятые сочетания сохраняются. Цель — `LocalState\settings.json` стабильного приложения `Microsoft.WindowsTerminal`, не Preview. При изменении JSONC форматируется заново; комментарии остаются в резервной копии. Пустой файл или файл из нулевых байтов создаётся заново. Для замены другого неразбираемого JSON нужен явный `Deploy -RepairTerminal`.
- **PowerShell:** в `$PROFILE.CurrentUserAllHosts` добавляется блок `# >>> dotfiles >>>` … `# <<< dotfiles <<<`. Содержимое вне блока остаётся. Если уже есть старый профиль с собственным запуском Oh My Posh или Starship, сначала изучите его. `Deploy -ReplaceProfile` **заменит весь этот файл** загрузчиком с резервной копией. Отдельный `Microsoft.PowerShell_profile.ps1` не изменяется.
- **Файлы:** скрипты, темы и шейдер копируются в `%LOCALAPPDATA%\dotfiles`. Fastfetch использует `~/.config/fastfetch`, Yazi — `%APPDATA%\yazi\config`, bottom — `%APPDATA%\bottom`. Настройки этих утилит заменяются с копией. Для Delta добавляется блок в начало `~/.config/git/config` (учитывается `XDG_CONFIG_HOME`), так что личные настройки ниже и в `~/.gitconfig` имеют приоритет.

Перед записью меняющихся файлов создаётся снимок в `%LOCALAPPDATA%\dotfiles\backups\<дата-время-id>`. Если всё актуально, нового снимка нет. Для выбора конкретного снимка:

```powershell
Get-ChildItem "$env:LOCALAPPDATA\dotfiles\backups" -Directory
.\install.ps1 Restore -Backup '<имя каталога>'
```

`Restore` возвращает исходные байты, убирает файлы, которых раньше не было, и сохраняет вытесняемые версии в новом снимке. Это откат **файлов выбранного запуска**, а не удаление программ, модулей или шрифтов. Снимки могут содержать личные настройки: не публикуйте их. Для дерева `-TargetRoot` укажите тот же путь и при восстановлении.

## Linux

### Быстрый старт

```bash
curl -fsSL https://raw.githubusercontent.com/xOstWinDx/dotfiles/main/install.sh | bash
```

Или сначала скачайте и изучите код:

```bash
git clone https://github.com/xOstWinDx/dotfiles.git ~/dotfiles
cd ~/dotfiles
bash install.sh
```

Нужен Bash 5. Основные цели: Ubuntu 24.04/26.04, Mint, Pop!_OS, Arch Linux, CachyOS, EndeavourOS и Manjaro; Debian 12+ — по возможности. Архитектуры `x86_64` и `aarch64`. Установщик использует `apt` или `pacman`, а для системных пакетов может потребоваться `sudo`. На Arch установка недостающих пакетов идёт через `pacman -Syu --needed --noconfirm`: учитывайте полное обновление системы.

При запуске через `curl` скрипт подготавливает Git, `curl` или `wget` и сертификаты, клонирует репозиторий в `~/dotfiles` либо обновляет чистую копию через `git pull --ff-only`. Расположение и источник можно задать переменными `DOTFILES_DIR` и `DOTFILES_REPO_URL`. При запуске из скачанного репозитория используется эта копия. Не удаляйте её после установки: конфиги подключаются ссылками.

### Профили

| Профиль | Состав |
| --- | --- |
| `minimal` | Bash, `bash-completion`, Git, `curl`, `wget`, `jq`, `unzip`, `fzf`, `zoxide`, `ripgrep`, `fd`, `bat`, `eza`, `direnv`, Starship. |
| `server` | Всё из `minimal`, а также `tmux`, `micro`, `btop`, Fastfetch, `tealdeer`, `duf`, Git Delta, `gh`, `lazygit`, `lazydocker`, `mise`, `uv`, Atuin и `gum`. |
| `desktop` | Всё из `server`, а также Kitty, `fontconfig` и JetBrainsMono Nerd Font. |

Автовыбор: с графической сессией — `desktop`, по SSH или без графики — `server`. В интерактивном режиме доступен выбор через `gum` или текстовое меню. При подключении по SSH шрифт для значков нужен на клиенте, где работает терминал. Утилиты, полученные из релизов проектов, устанавливаются в `~/.local/bin`.

```bash
bash install.sh --profile desktop
dotfiles install --dry-run --yes --profile server
dotfiles install --profile minimal --no-chsh
dotfiles install --skip-configs       # только программы и шрифты
dotfiles deploy                       # конфиги и интеграция оболочки
dotfiles update                       # git pull --ff-only и повторная настройка
dotfiles doctor
dotfiles restore                      # последняя резервная копия
dotfiles restore "$HOME/.local/state/dotfiles/backups/<имя>" --yes
dotfiles help
```

Без подкоманды `dotfiles` запускает установку. `-p` — профиль, `-y` — без вопросов, `--skip-packages` — без программ и шрифтов, `--no-chsh` — не менять оболочку входа, `-v` — подробный вывод, `--plain` — без оформления. В `--dry-run` сохраняется только журнал. При частичных ошибках установщик сообщает о них и возвращает ненулевой код; повторный запуск можно делать после исправления причины.

Откройте новый терминал или выполните `exec bash -l`. Полезные команды: `ll`, `lt`, `z`, `gs`, `gd`, `gl`, `mkcd`, `take`, `bak`, `extract`, `serve`, `gclone`. В `tmux` после `Ctrl+B` клавиши `%` и `"` делят окно в текущей папке, `c` открывает новое окно, `r` перечитывает конфиг.

### Файлы и откат в Linux

`~/.local/bin/dotfiles` запускает CLI. Каталог `configs/` подключается как `${XDG_CONFIG_HOME:-~/.config}/dotfiles`. Отдельные ссылки ведут к настройкам Starship, bat, micro, tmux, Fastfetch, теме btop и, на десктопе, Kitty. Рабочий `btop.conf` копируется. В `~/.bashrc` и при необходимости в активный файл входа добавляется управляемый блок. Вне него личные строки сохраняются.

В `${XDG_STATE_HOME:-~/.local/state}/dotfiles` хранятся выбранный профиль, журналы и `backups/<дата-время>/` с `files/`, `manifest.tsv` и `info`. `restore` восстанавливает пути из манифеста, складывает вытесненные файлы в `displaced/` и не удаляет программы или новые файлы, которых нет в манифесте.

## Проверка проекта

```bash
make check                           # синтаксис Bash, ShellCheck и JSON при наличии утилит
```

```powershell
pwsh.exe -NoProfile -File .\tests\windows.ps1
```

Проверка Windows требует PowerShell 7.5+ и работает во временном каталоге без WinGet. Проверяются чистый профиль, слияние JSONC, две схемы горячих клавиш, `omp`, повторная установка, повреждённые настройки, откат и параллельная правка.

## Источники и лицензии

[WinGet и восстановление App Installer](https://learn.microsoft.com/windows/package-manager/winget/) · [PowerShell в Windows](https://learn.microsoft.com/powershell/scripting/install/install-powershell-on-windows) · [Профили PowerShell](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_profiles) · [Политики выполнения](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_execution_policies) · [Оформление Terminal](https://learn.microsoft.com/windows/terminal/customize-settings/profile-appearance) · [Клавиши Terminal](https://learn.microsoft.com/windows/terminal/customize-settings/actions) · [Nerd Fonts и Oh My Posh](https://ohmyposh.dev/docs/installation/fonts) · [Git Delta](https://dandavison.github.io/delta/get-started.html).

Проект — [MIT](LICENSE). `bash-preexec` — MIT, Ryan Caloras и соавторы. Значок профиля `omp` — [Lucide Bot](https://lucide.dev/icons/bot), [лицензия ISC](windows/terminal/omp.png.LICENSE). Сторонние программы и шрифты распространяются на условиях их авторов.
