# zzz-end4

Оболочка Quickshell для Hyprland в стиле Zenless Zone Zero. Основана на [end4-pC](https://github.com/pctrade/end4-pC) и [illogical-impulse](https://github.com/end-4/dots-hyprland). В доработке кода, интерфейса и тестов использовался ИИ.

![Памятка сочетаний клавиш](screenshots/shortcuts.png)

## Установка

Нужны работающий Hyprland с Lua-конфигурацией, зависимости illogical-impulse, Quickshell, Python 3 и шрифт Material Symbols Rounded. Для запасных иконок рекомендуется Papirus. Для загрузок установите yt-dlp, FFmpeg, Node.js и gallery-dl.

Закройте предыдущий экземпляр оболочки. Если каталог zzz-end4 уже существует, сначала сохраните его копию и освободите путь для клонирования.

```sh
git clone https://github.com/Kobollt/zzz-end4.git ~/.config/quickshell/zzz-end4
qs -c zzz-end4
```

Для автозапуска укажите в конфигурации end4 значение `zzz-end4` для `qsConfig`. Если сочетаний ещё нет, добавьте их в подключённый `~/.config/hypr/hyprland/keybinds.lua` и выполните `hyprctl reload`.

```lua
hl.bind("SUPER + Tab", hl.dsp.global("quickshell:overviewWorkspacesToggle"), { description = "Toggle overview" })
hl.bind("SUPER + Slash", hl.dsp.global("quickshell:cheatsheetToggle"), { description = "Toggle cheatsheet" })
```

**Win + /** открывает памятку. Нажмите карандаш, введите сочетание вроде `SUPER + SHIFT + F8` и нажмите Save. Редактор меняет явные клавиатурные привязки `hl.bind("…", …)` в файлах `hyprland/keybinds.lua` и `custom/keybinds.lua` внутри конфигурации Hyprland. Рядом сохраняется предыдущая версия с суффиксом `.zzz-backup`.

**Win + Tab** открывает обзор и поиск. Введите `?` для справки, `?текст` для веб-поиска или `!ссылка` для YouTube и Pinterest. Одиночный `!` берёт ссылку из буфера обмена.

<img src="screenshots/apps.png" alt="Поиск приложений" width="48%"> <img src="screenshots/commands.png" alt="Справка по префиксам" width="48%">

Для погоды задайте свой ключ OpenWeather через переменную окружения `OPENWEATHER_API_KEY` или файл `~/.config/illogical-impulse/openweather.key`.

Конфигурация Hyprland и тема входа zzz-sddm-theme устанавливаются отдельно. Для SyncSound используется системная иконка `syncsound`, например `~/.local/share/icons/hicolor/512x512/apps/syncsound.png`.

Код распространяется под [GPLv3](LICENSE). Права на стороннюю графику и шрифты остаются у их авторов.
