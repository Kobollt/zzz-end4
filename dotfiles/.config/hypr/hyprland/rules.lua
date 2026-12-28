-- ######## Window rules ########

hl.window_rule({
match = {
class = "^()$",
title = "^()$"
},
no_blur = true
})


hl.window_rule({
    match = {
        class = "^jetbrains-.*$",
        float = 1,
        title = "^$|^\\s$|^win\\d+$"
    },
    no_initial_focus = true
})

hl.workspace_rule({
workspace = "special:special",
gaps_out = 30
})

-- ######## Layer rules ########

hl.layer_rule({
match = { namespace = ".*" },
xray = true
})

hl.layer_rule({
match = { namespace = "walker" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "selection" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "overview" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "anyrun" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "indicator.*" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "osk" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "hyprpicker" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "noanim" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "gtk-layer-shell" },
blur = true
})

hl.layer_rule({
match = { namespace = "gtk-layer-shell" },
ignore_alpha = 0
})

hl.layer_rule({
match = { namespace = "launcher" },
blur = true
})

hl.layer_rule({
match = { namespace = "launcher" },
ignore_alpha = 0.5
})

hl.layer_rule({
match = { namespace = "notifications" },
blur = true
})

hl.layer_rule({
match = { namespace = "notifications" },
ignore_alpha = 0.69
})

hl.layer_rule({
match = { namespace = "logout_dialog" },
blur = true
})

hl.layer_rule({
match = { namespace = "sideleft.*" },
animation = "slide left"
})

hl.layer_rule({
match = { namespace = "sideright.*" },
animation = "slide right"
})

hl.layer_rule({
match = { namespace = "session[0-9]*" },
blur = true
})

hl.layer_rule({
match = { namespace = "bar[0-9]*" },
blur = true
})

hl.layer_rule({
match = { namespace = "bar[0-9]*" },
ignore_alpha = 0.6
})

hl.layer_rule({
match = { namespace = "barcorner.*" },
blur = true
})

hl.layer_rule({
match = { namespace = "barcorner.*" },
ignore_alpha = 0.6
})

hl.layer_rule({
match = { namespace = "dock[0-9]*" },
blur = true
})

hl.layer_rule({
match = { namespace = "dock[0-9]*" },
ignore_alpha = 0.6
})

hl.layer_rule({
match = { namespace = "overview[0-9]*" },
blur = true
})

hl.layer_rule({
match = { namespace = "overview[0-9]*" },
ignore_alpha = 0.6
})

hl.layer_rule({
match = { namespace = "cheatsheet[0-9]*" },
blur = true
})

hl.layer_rule({
match = { namespace = "cheatsheet[0-9]*" },
ignore_alpha = 0.6
})

hl.layer_rule({
match = { namespace = "osk[0-9]*" },
blur = true
})

hl.layer_rule({
match = { namespace = "osk[0-9]*" },
ignore_alpha = 0.6
})

-- Quickshell
hl.window_rule({
    match = {
        class = "org.quickshell",
        title = "^illogical-impulse Settings$"
    },
    float = true,
    no_initial_focus = true
})

hl.layer_rule({
match = { namespace = "quickshell:.*" },
blur_popups = true
})

hl.layer_rule({
match = { namespace = "quickshell:.*" },
blur = true
})

hl.layer_rule({
match = { namespace = "quickshell:.*" },
ignore_alpha = 0.79
})

hl.layer_rule({
match = { namespace = "quickshell:bar" },
animation = "slide"
})

hl.layer_rule({
match = { namespace = "quickshell:actionCenter" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "quickshell:cheatsheet" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "quickshell:dock" },
animation = "slide bottom"
})

hl.layer_rule({
match = { namespace = "quickshell:screenCorners" },
animation = "popin 120%"
})

hl.layer_rule({
match = { namespace = "quickshell:lockWindowPusher" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "quickshell:notificationPopup" },
animation = "fade"
})

hl.layer_rule({
match = { namespace = "quickshell:overlay" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "quickshell:overlay" },
ignore_alpha = 1
})

hl.layer_rule({
match = { namespace = "quickshell:overview" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "quickshell:osk" },
animation = "slide bottom"
})

hl.layer_rule({
match = { namespace = "quickshell:polkit" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "quickshell:popup" },
xray = false
})

hl.layer_rule({
match = { namespace = "quickshell:popup" },
ignore_alpha = 1
})

hl.layer_rule({
match = { namespace = "quickshell:mediaControls" },
ignore_alpha = 1
})

hl.layer_rule({
match = { namespace = "quickshell:reloadPopup" },
animation = "slide"
})

hl.layer_rule({
match = { namespace = "quickshell:regionSelector" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "quickshell:screenshot" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "quickshell:session" },
blur = true
})

hl.layer_rule({
match = { namespace = "quickshell:session" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "quickshell:session" },
ignore_alpha = 0
})

hl.layer_rule({
match = { namespace = "quickshell:sidebarRight" },
animation = "slide right"
})

hl.layer_rule({
match = { namespace = "quickshell:sidebarLeft" },
animation = "slide left"
})

hl.layer_rule({
match = { namespace = "quickshell:verticalBar" },
animation = "slide"
})

hl.layer_rule({
match = { namespace = "quickshell:osk" },
order = -1
})

hl.layer_rule({
match = { namespace = "quickshell:wallpaperSelector" },
animation = "slide top"
})

hl.layer_rule({
match = { namespace = "quickshell:wNotificationCenter" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "quickshell:wOnScreenDisplay" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "quickshell:wStartMenu" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "quickshell:wTaskView" },
ignore_alpha = 0
})

hl.layer_rule({
match = { namespace = "quickshell:wTaskView" },
no_anim = true
})

hl.layer_rule({
match = { namespace = "gtk4-layer-shell" },
no_anim = true
})
