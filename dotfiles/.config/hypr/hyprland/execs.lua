hl.on("hyprland.start", function ()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
    hl.exec_cmd("qs -n -c zzz-end4")
    hl.exec_cmd("$HOME/.config/hypr/custom/scripts/__restore_video_wallpaper.sh")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("playerctld daemon")
    for _, kind in ipairs({"text", "image"}) do
        hl.exec_cmd("wl-paste --type " .. kind .. " --watch bash -c 'cliphist store && qs -c zzz-end4 ipc call cliphistService update'")
    end
    hl.exec_cmd("command -v pypr >/dev/null && pypr")
end)
