-- The parts of Cheat Engine that lua/z4dd.lua uses, for the DLL (see z4dd_dll.c). It reads Z4DD\z4dd.lua, the same file the
-- emulators run, so the settings are at the top of that file. Returns a table for the offline tests (tests/test_dll.lua).
local api = Z4DD_DLL
local CE = {}

CE.defaults = { hotkey = "Ctrl+0", sound = "1", autostart = "1" }
function CE.settings(text)                             -- "Name=value" lines; ; and # start a comment
  local r = {}
  for k, v in pairs(CE.defaults) do r[k] = v end
  for line in ((text or ""):gsub("^\xEF\xBB\xBF", "") .. "\n"):gmatch("(.-)\r?\n") do
    local k, v = line:gsub("[;#].*", ""):match("^%s*(%w+)%s*=%s*(.-)%s*$")
    if k and r[k:lower()] then r[k:lower()] = v end
  end
  return r
end
function CE.hotkey(text)                               -- "Ctrl+A" -> list of key codes, or nil
  local codes, last = {}, false
  for w in text:upper():gmatch("[^%+%s]+") do
    local f = tonumber(w:match("^F(%d%d?)$"))
    local code = ({ CTRL = 0x11, SHIFT = 0x10, ALT = 0x12 })[w]
    if last then return nil end
    if not code then
      last = true; code = f and f >= 1 and f <= 12 and 0x6F + f or not f and w:match("^[%u%d]$") and w:byte() or nil
      if not code then return nil end
    end
    codes[#codes + 1] = code
  end
  return last and codes or nil
end

-- One line of the table: turning it on or off first asks (before = true; false means no), then tells.
function CE.new_record()
  local active = false
  return setmetatable({ Description = "" }, {
    __index = function(_, k) if k == "Active" then return active end end,
    __newindex = function(t, k, x)
      if k ~= "Active" then rawset(t, k, x); return end
      if active == x then return end
      local h = rawget(t, x and "OnActivate" or "OnDeactivate")
      if h and not h(t, true) then return end
      active = x
      if h then h(t, false) end
    end })
end

-- Timers and threads take turns in one real thread: sleep() in a thread lets the others run.
function CE.new_tasks(clock, failed)
  local T = { timers = {}, threads = {} }
  function T.timer(_, on) local t = { Interval = 1000, Enabled = on ~= false, last = clock() }; T.timers[#T.timers + 1] = t; return t end
  function T.thread(f) T.threads[#T.threads + 1] = { co = coroutine.create(f), due = 0, me = { Terminated = false } } end
  function T.sleep(ms) coroutine.yield(ms) end
  function T.run()
    for i = #T.threads, 1, -1 do
      local t = T.threads[i]
      if clock() >= t.due then
        local ok, ms = coroutine.resume(t.co, t.me)
        if not ok then failed(debug.traceback(t.co, tostring(ms))) end
        if coroutine.status(t.co) == "dead" then table.remove(T.threads, i) else t.due = clock() + (ms or 0) - 0.5 end
      end
    end
    for _, t in ipairs(T.timers) do
      if t.Enabled and t.OnTimer and clock() - t.last >= t.Interval then
        t.last = clock()
        local ok, why = xpcall(t.OnTimer, debug.traceback, t)
        if not ok then failed(why) end
      end
    end
  end
  return T
end

-- Lua 5.3 takes Windows' rand(): 15 bits, and the seed is only the second of the start. This is xorshift64*.
function CE.random(seed)
  local x = seed ~= 0 and seed or 1
  local function next53() x = x ~ x >> 12; x = x ~ x << 25; x = x ~ x >> 27; return (x * 0x2545F4914F6CDD1D) >> 11 end
  for _ = 1, 20 do next53() end
  return function(m, n)
    if not m then return next53() / 9007199254740992.0 end
    if not n then m, n = 1, m end
    assert(m <= n, "interval is empty")
    return m + next53() % (n - m + 1)
  end
end

if not api then return CE end

-- ---- inside the game ---------------------------------------------------------------------------
local folder   = api.folder .. "Z4DD\\"
local log_file = io.open(folder .. "z4dd_dll_log.txt", "w")
local began    = api.ms()
local function log(...)
  if log_file then log_file:write(string.format("%9.2f  ", (api.ms() - began) / 1000), string.format(...), "\n"); log_file:flush() end
end
local errors = 0
local function failed(why) errors = errors + 1; if errors <= 20 then log("ERROR %s", why) end end

local function main()
  local f = io.open(folder .. "Z4DD.ini", "r")
  local settings = CE.settings(f and f:read("a")); if f then f:close() end
  local keys = CE.hotkey(settings.hotkey)
  if not keys then log("Hotkey=%s is not understood, using Ctrl+0", settings.hotkey); keys = CE.hotkey("Ctrl+0") end
  log("Z4DD DLL, hotkey %s", settings.hotkey)

  readBytes, writeBytes, readInteger, getTickCount = api.readBytes, api.writeBytes, api.readInteger, function() return api.ms() // 1 end
  function getProcessIDFromProcessName() return 1 end    -- the game is this program
  function getOpenedProcessID() return 1 end
  function openProcess() end
  function getAddressSafe() end                          -- the 1 ms timer is already on
  local form = { SaveDialog1 = { Filename = folder .. "z4dd.lua" }, OpenDialog1 = { Filename = "" } }
  function getMainForm() return form end
  math.random, math.randomseed = CE.random(os.time() << 24 ~ math.floor(api.ms() * 1000)), function() end
  local tasks, record
  function createTimer(...) return tasks.timer(...) end
  function createThread(f) tasks.thread(f) end
  function sleep(ms) tasks.sleep(ms) end
  function getAddressList() return { getMemoryRecordByID = function() return record end } end

  local slowest, looks, since = 0, 0, api.ms()
  local function report()
    log("%.0f s: slowest step %.1f ms, %d looks, errors %d, memory %d KB", (api.ms() - since) / 1000, slowest, looks, errors, collectgarbage("count") // 1)
    slowest, looks, since = 0, 0, api.ms()
  end
  local function toggle()
    if record and record.Active then record.Active = false; report()
    else                                                 -- the script is read again each time: new settings count at once
      tasks, record = CE.new_tasks(api.ms, failed), CE.new_record()
      dofile(folder .. "z4dd.lua")
      record.Active = true
    end
    log(record.Active and "on" or "off")
    if settings.sound ~= "0" then api.beep(record.Active) end
  end
  local function try() local ok, why = xpcall(toggle, debug.traceback); if not ok then failed(why) end end

  if settings.autostart ~= "0" then try() end
  local held, text = false, nil
  while true do
    local t = api.ms()
    if tasks then tasks.run() end
    slowest, looks = math.max(slowest, api.ms() - t), looks + 1
    local down = api.in_front()
    for _, k in ipairs(keys) do down = down and api.key_down(k) end
    if down and not held then try() end
    held = down
    local now = record and record.Description:gsub("%d+ s", "")
    if now ~= text then text = now; if record.Active then log("%s", record.Description) end end
    if t - since > 60000 then report() end
    api.sleep(1)
  end
end
local ok, why = xpcall(main, debug.traceback)
if not ok then log("ERROR %s", why) end
if log_file then log_file:close() end
