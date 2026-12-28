local APP_CLASS = "firefox"

local wins = hl.get_windows({ class = APP_CLASS })

if wins and #wins > 0 then
    -- фокус существующего окна
    hl.dispatch(hl.dsp.focus({ window = wins[1] }))
else
    -- запуск если нет окна
    hl.dispatch(hl.dsp.exec_cmd("firefox"))
end
