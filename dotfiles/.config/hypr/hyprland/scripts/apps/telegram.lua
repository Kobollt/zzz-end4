local APP_CLASS = "telegram-desktop"

local wins = hl.get_windows({ class = APP_CLASS })

if wins and #wins > 0 then
    hl.dispatch(hl.dsp.focus({ window = wins[1] }))
else
    hl.dispatch(hl.dsp.exec_cmd("telegram-desktop"))
end
