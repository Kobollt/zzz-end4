# Установка zzz-end4 на Arch Linux

Профиль рассчитан на Hyprland с конфигурацией Lua. Проверялся с Hyprland 0.57.2, Quickshell 0.3.2 и Matugen 4.2. Для установки нужны обычная учётная запись, рабочий видеодрайвер и доступ в интернет. Команды для домашнего каталога выполняйте без sudo.

## 1. Получить проект

Для новой установки выполните

```bash
sudo pacman -Syu --needed git
mkdir -p ~/.config/quickshell
git clone https://github.com/Kobollt/zzz-end4.git ~/.config/quickshell/zzz-end4
cd ~/.config/quickshell/zzz-end4
```

Если проект уже установлен, достаточно обновить его

```bash
cd ~/.config/quickshell/zzz-end4
git pull --ff-only origin main
```

Если Git сообщает о конфликте, сохраните локальные изменения перед продолжением. Один только pull обновляет оболочку и файлы в репозитории. Для переноса настроек Hyprland, Kitty и Zsh выполните также шаг 3.

## 2. Установить зависимости

Из корня проекта установите [пакеты Arch](arch.txt). Команда обновляет систему целиком. Если уже используете другой аудиосервер, проверьте предложенные замены перед подтверждением.

```bash
sudo pacman -Syu --needed - < requires/arch.txt
xdg-user-dirs-update
```

Для значков нужен **Material Symbols Rounded**. Если шрифта нет, установите пакет `ttf-material-symbols-variable-git` из AUR через привычный менеджер, например `yay -S --needed ttf-material-symbols-variable-git`. Проверьте вывод `fc-match 'Material Symbols Rounded'`. Для заголовков используется Blast, при отсутствии сработает системная замена. Inter и Caskaydia Cove Nerd Font включены в список пакетов.

Цвета создают **Matugen** и **materialyoucolor**. OpenCV и NumPy определяют цветовую схему, Pillow обрабатывает изображения. Pywal и Pywalfox для этого не нужны. Для нового окружения используйте Python 3.12. Если end4 уже создал работающее окружение, сначала проверьте импорты и пропустите установку при успехе.

```bash
venv="$HOME/.local/state/quickshell/.venv"
if [ ! -x "$venv/bin/python" ]; then
    uv venv --python 3.12 "$venv"
fi
"$venv/bin/python" -c 'import cv2, numpy, PIL, materialyoucolor' ||
    uv pip install --python "$venv/bin/python" -r requires/colors.txt
```

## 3. Перенести профиль

Проверьте список изменений первой командой. Вторая команда сохранит заменяемые файлы в отдельной папке внутри `~/.local/state/zzz-end4/backups/` и выведет её путь. Закройте Options перед применением.

```bash
python3 scripts/install-dotfiles.py
python3 scripts/install-dotfiles.py --apply
Hyprland --verify-config -c ~/.config/hypr/hyprland.lua
```

Установщик копирует файлы из [dotfiles](../dotfiles), включая скрытые. Совпадающие файлы заменяются, в том числе ваши привязки клавиш, `~/.zshrc` и шаблоны Matugen. Дополнительные файлы в каталогах остаются на месте. Символические ссылки автоматически не заменяются. Чтобы вернуть старую версию конкретного файла, скопируйте его из выведенного каталога резервной копии по тому же относительному пути.

- **Hyprland** загружает правила, сценарии, сочетания клавиш и zzz-end4. Локальные `monitors.lua` и `workspaces.lua` сохраняются. На новом устройстве используется автоматическая конфигурация экранов.
- **Kitty** запускает Zsh напрямую. Менять системную оболочку через chsh необязательно. При первом запуске Zinit скачает Powerlevel10k и плагины с GitHub. Для запуска без загрузок используйте `ZZZ_OFFLINE=1 kitty`. Личные настройки можно хранить в `~/.zshrc.local`.
- **Matugen** создаёт палитру оболочки, цвета Hyprland, Hyprlock и Fuzzel. Для Kitty включите окраску терминала в Options. Стартовая тема Kitty работает до первой генерации цветов.
- **Wallpapers** копируются в каталог изображений XDG, обычно `~/Pictures/Wallpapers`. Существующие изображения не заменяются. Для нового профиля выбирается `laying.png`. Существующий `~/.config/illogical-impulse/config.json` сохраняется.

После успешной проверки выйдите из сеанса и войдите в Hyprland. Если установлена только оболочка без профиля, для перезапуска достаточно `qs -c zzz-end4 kill` и `qs -c zzz-end4 -d`.

## Сочетания клавиш

| Клавиши | Действие |
| --- | --- |
| Super + T | Открыть Kitty с Zsh |
| Super + F | Открыть Firefox или перейти к его окну |
| Super + E | Файловый менеджер |
| Super + Esc или Super + I | Options |
| Ctrl + F в Options | Поиск по разделам и параметрам |
| Super + / | Справка и редактор сочетаний |
| Super + Tab | Обзор рабочих столов |
| Super + Shift + W | Выбор обоев |
| Super + W | Случайные обои |
| Super + L | Заблокировать экран |
| Alt + Shift | Переключить английскую и русскую раскладки |

## Дополнительно

| Возможность | Пакеты и условия |
| --- | --- |
| Выпадающий терминал и масштабирование | `pyprland` из AUR. Профиль `~/.config/pypr/config.toml` уже включён. Super + A открывает терминал |
| Emoji из отдельного скрипта | `fuzzel wtype` |
| Снимки и запись экрана | `grim slurp wf-recorder libpulse` |
| Сеть, Bluetooth, яркость | `networkmanager bluez bluez-utils brightnessctl`. Настройте соответствующие службы, если они ещё не работают |
| Загрузка видео и изображений | `yt-dlp gallery-dl nodejs`, FFmpeg уже в основном списке |
| Видеообои | `mpvpaper` |
| Темы приложений | `adw-gtk-theme`, по желанию `kde-material-you-colors` |
| Расширения терминала | `lazygit yazi starship` по желанию. По умолчанию используется Powerlevel10k |
| Вход в систему | [Отдельная установка темы SDDM](../README.md#login-screen-on-a-second-machine). Для отпечатков нужен `fprintd` и поддержка PAM |
| Дополнительные приложения | `telegram-desktop`, `code`, `discord`, `pavucontrol`, `btop` или собственные команды в `hyprland/keybinds.lua`. Для Super + F2 нужна команда `meowsic` |
