-- ######## Window rules ########

-- ######## Floating rules ########
local floating_classes = {
    "xdg-desktop-portal-gtk", "org.kde.polkit-kde-authentication-agent-1",
    "pavucontrol", "org.pulseaudio.pavucontrol", "nwg-look", "qt5ct", "qt6ct", "mpv",
    "file-roller", "org.gnome.FileRoller", "Kvantum Manager", "lxappearance", "yad",
    "com.obsproject.Studio", "org.gnome.Calculator", "org.telegram.desktop",
    "com.github.hluk.copyq", "org.gnome.NautilusPreviewer", "heroic", "com.kobollt.meowsic",
    "org.gnome.Nautilus", "mousepad"
}

for _, class in ipairs(floating_classes) do
    hl.window_rule({ match = { class = "^(" .. class .. ")$" }, float = true })
end

-- ######## Size Rules ########
local size_rules = {
    { size = "60% 80%", match = { class = "^org.gnome.[Nn]autilus$" } },
    { size = "20% 40%", match = { class = "^org.gnome.[Nn]autilus$", title = "File Operation Progress" } },
    { size = "20% 40%", match = { class = "^org.gnome.[Nn]autilus$", title = "Confirm to replace files" } },
    { size = "60% 70%", match = { title = "Kvantum Manager" } },
    { size = "60% 70%", match = { class = "^nwg-look|qt5ct|qt6ct|mpv$" } },
    { size = "1000 700", match = { class = "^pavucontrol|org.pulseaudio.pavucontrol$" } },
    { size = "70% 80%", match = { class = "^kitty$", title = "update" } },
    { size = "60% 60%", match = { class = "^kitty$", title = "yazi" } },
    { size = "50% 55%", match = { class = "^kitty$", title = "monitor" } },
    { size = "50% 60%", match = { class = "^kitty$", title = "browser" } },
    { size = "70% 80%", match = { class = "^kitty$", title = "floating" } },
    { size = "50% 80%", match = { class = "^com.obsproject.Studio$" } },
    { size = "1000 800", match = { class = "^org.telegram.desktop$" } },
    { size = "30% 55%", match = { class = "^org.gnome.Calculator$" } },
    { size = "400 450", match = { class = "^com.github.hluk.copyq$" } },
    { size = "1000 800", match = { class = "^heroic$" } },
    { size = "1100 700", match = { class = "^com.kobollt.meowsic$" } },
    { size = "1000 700", match = { title = "^Select Executable$" } },
    { size = "1000 700", match = { title = "^Select EXE to Run$" } },
    { size = "1000 700", match = { title = "^Enter name of file to save to^" } }
}

for _, rule in ipairs(size_rules) do
    hl.window_rule({
        match = rule.match,
        size = rule.size
    })
end

-- ######## Tag Rules ########
-- Browser tags
local browser_classes = {
    "[Ff]irefox", "org.mozilla.firefox", "[Ff]irefox-esr", "[Ff]irefox-bin",
    "[Gg]oogle-chrome(-beta|-dev|-unstable)?", "chrome-.+-Default", "[Cc]hromium",
    "[Mm]icrosoft-edge(-stable|-beta|-dev|-unstable)", "[Bb]rave-browser(-beta|-dev|-unstable)?",
    "[Tt]horium-browser|[Cc]achy-browser", "zen-alpha|zen"
}
for _, class in ipairs(browser_classes) do
    hl.window_rule({ match = { class = "^(" .. class .. ")$" }, tag = "browser" })
end

-- Terminal tags
hl.window_rule({ match = { class = "^(Alacritty|kitty|kitty-dropterm)$" }, tag = "terminal" })

-- File manager tags
hl.window_rule({ match = { class = "^([Tt]hunar|org.gnome.Nautilus|[Pp]cmanfm-qt)$" }, tag = "file-manager" })

-- IDE tags
local ide_classes = { "codium|codium-url-handler|VSCodium", "VSCode|code-url-handler|code", "jetbrains-.+" }
for _, class in ipairs(ide_classes) do
    hl.window_rule({ match = { class = "^(" .. class .. ")$" }, tag = "ide" })
end

-- ######## Workspace rules ########
hl.workspace_rule({
    workspace = "special:exposed",
    gaps_out = 60,
    gaps_in = 30,
    border_size = 5
})

-- ######## Layer rules ########
hl.layer_rule({
    match = { namespace = "swaync-control-center" },
    blur = true,
    ignore_alpha = 0.4
})

hl.layer_rule({
    match = { namespace = "swaync-notification-window" },
    blur = true,
    ignore_alpha = 0.4
})
-- Only the extra Hyprland border on known Telegram Mini App windows.
require("custom.telegram_miniapps")

-- Native file choosers draw their own GTK client-side decoration. Do not
-- blur the transparent shadow extents or draw a second compositor frame.
hl.window_rule({
    name = "gtk-portal-dialog-decoration",
    match = { class = "(?i)^xdg-desktop-portal-gtk$", float = true },
    border_size = 0,
    no_blur = true,
    rounding = 0,
})

-- Chromium/Electron can use a native GTK chooser instead of the portal.
-- Limit this to floating file dialogs, never the main application window.
hl.window_rule({
    name = "chatgpt-file-dialog-decoration",
    match = {
        class = "(?i)^(chatgpt|chromium|google-chrome(-beta|-dev|-unstable)?|firefox|org[.]mozilla[.]firefox)$",
        title = "(?i)^(save( file| as)?|open( file| folder)?|select( file| folder)?|choose( file| folder)?|enter name of file to save to|сохранить( файл| как)?|открыть( файл| папку)?|выбрать( файл| папку)?)([.:… ]+.*)?$",
        float = true,
    },
    border_size = 0,
    no_blur = true,
    rounding = 0,
})
