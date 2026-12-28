-- Telegram Mini Apps: remove the extra border and use the preferred opening size.
-- Telegram Desktop 7.5.2 labels these "Mini App: " / "Мини-приложение: ".
-- Daily Wallet is the one explicitly verified unprefixed fallback.
-- Do not match all Telegram floating windows (chats, calls, media, dialogs).
hl.window_rule({
    name = "telegram-miniapps-border",
    match = {
        class = "^(org[.]telegram[.]desktop|TelegramDesktop)$",
        title = "^(Daily Wallet|Mini App: .+|Мини-приложение: .+)$",
        float = true,
    },
    border_size = 0,
    size = "527 878",
})

-- A floating match may be resolved after static size rules, and the native
-- Telegram webview can acquire its title only after mapping. Handle either
-- case once, only for newly opened windows; never pin a manually resized size.
local pending = {}
local function is_telegram(w)
    return w.class == "org.telegram.desktop" or w.class == "TelegramDesktop"
end
local function is_miniapp(title)
    return title == "Daily Wallet" or title:match("^Mini App: .+$")
        or title:match("^Мини%-приложение: .+$")
end
local function resize_miniapp(w)
    if w.mapped and w.floating and (not w.fullscreen or w.fullscreen == 0) then
        hl.dispatch(hl.dsp.window.resize({ window = w, x = 527, y = 878, relative = false }))
    end
end
hl.on("window.open", function(w)
    if not (is_telegram(w) and w.floating) then return end
    if is_miniapp(w.title) then
        resize_miniapp(w)
    elseif w.title == "" then
        pending[w.stable_id] = { timestamp = os.time(), x = w.size.x, y = w.size.y }
    end
end)
hl.on("window.title", function(w)
    local p = pending[w.stable_id]
    if not p or w.title == "" then return end
    pending[w.stable_id] = nil
    if os.time() - p.timestamp <= 10 and is_telegram(w)
        and w.size.x == p.x and w.size.y == p.y
        and is_miniapp(w.title) then
        resize_miniapp(w)
    end
end)
hl.on("window.close", function(w) pending[w.stable_id] = nil end)
