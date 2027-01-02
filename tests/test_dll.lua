-- The DLL's own parts: settings, hotkey, the table's line, timers and threads, random numbers.
--   work/dll/out/lua53.exe tests/test_dll.lua      (from the repo root, after tools/build_dll.py)
local CE = dofile("dll/ce.lua")
local good, bad = 0, 0
local function check(ok, what) if ok then good = good + 1 else bad = bad + 1; print("FAIL " .. what) end end
local function keys(s) local r = CE.hotkey(s); return r and table.concat(r, " ") end

local s = CE.settings("\xEF\xBB\xBF; note\r\nHotkey = Shift+F5 ; mine\r\nsound=0\r\nOther=1\r\n")
check(s.hotkey == "Shift+F5" and s.sound == "0" and s.autostart == "1" and s.other == nil, "settings")
check(CE.settings(nil).hotkey == "Ctrl+0", "no settings file")
local f = io.open("dll/Z4DD.ini"); s = CE.settings(f:read("a")); f:close()
for k, v in pairs(CE.defaults) do check(s[k] == v, "the ini has the default of " .. k) end
check(keys("Ctrl+0") == "17 48" and keys("ctrl + shift + f12") == "17 16 123" and keys("F1") == "112", "hotkeys")
check(not keys("Ctrl") and not keys("") and not keys("Ctrl+F13") and not keys("A+B") and not keys("Ctrl+Ä"), "wrong hotkeys")

local seen = ""
local r = CE.new_record()
r.OnActivate = function(_, b) seen = seen .. (b and "a" or "A"); return true end
r.OnDeactivate = function(_, b) seen = seen .. (b and "d" or "D"); return true end
r.Active = true; r.Active = true; r.Active = false; check(seen == "aAdD" and r.Active == false, "the line: asks, tells, only changes")
r.OnActivate = function() return false end; r.Active = true; check(r.Active == false, "the line can say no")

local now, errors, out = 0, {}, {}
local T = CE.new_tasks(function() return now end, function(e) errors[#errors + 1] = e end)
T.thread(function(me) me.Priority = "x"; for i = 1, 3 do out[#out + 1] = i; T.sleep(10) end end)
T.thread(function() T.sleep(1); error("broken") end)
local ticks = 0
local timer = T.timer(nil, false); timer.Interval = 5; timer.OnTimer = function() ticks = ticks + 1 end
for _ = 1, 50 do now = now + 1; T.run() end
check(#out == 3 and #T.threads == 0, "threads sleep, go on and end")
check(#errors == 1 and errors[1]:find("broken"), "an error ends only its own thread")
check(ticks == 0, "a timer that is off"); timer.Enabled = true; for _ = 1, 50 do now = now + 1; T.run() end; check(ticks >= 9 and ticks <= 11, "a timer")
timer.OnTimer = function() error("again") end; now = now + 9; T.run(); check(#errors == 2 and timer.Enabled, "an error in a timer")

local a, b, c = CE.random(5), CE.random(6), CE.random(5)
local n, same, low = {}, 0, true
for _ = 1, 60000 do local x = a(1, 6); n[x] = (n[x] or 0) + 1; same = same + (x == b(1, 6) and 1 or 0); low = low and x == c(6) end
for i = 1, 6 do check(n[i] and n[i] > 9500 and n[i] < 10500, "random: " .. i .. " as often as the others") end
check(#n == 6 and same < 10700 and low, "random: other seed, other numbers; same seed, same numbers")
for _ = 1, 1000 do local x = a(); if x < 0 or x >= 1 then check(false, "random: 0 to 1") end end
check(not pcall(a, 3, 2), "random: empty interval")
print(string.format("DLL parts: %d passed, %d failed", good, bad)); os.exit(bad == 0)
