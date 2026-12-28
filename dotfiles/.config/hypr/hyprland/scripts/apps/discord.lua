-- Класс окна Discord (обычно "discord", но проверьте: hyprctl clients | grep -i discord)
local APP_CLASS = "discord"

-- Ищем уже открытое окно по селектору class:...
local win = hl.get_window("class:" .. APP_CLASS)

if win then
    hl.dispatch(hl.dsp.focus({ window = win }))
else
    -- Одна shell-команда: если Flatpak-пакет есть — запускаем его,
    -- иначе запускаем нативный бинарник с Ozone/Wayland.
    local cmd = [[
        if flatpak info com.discordapp.Discord >/dev/null 2>&1; then
            exec flatpak run com.discordapp.Discord
        else
            exec discord --enable-features=UseOzonePlatform --ozone-platform=wayland
        fi
    ]]
    hl.dispatch(hl.dsp.exec_cmd(cmd))
end
