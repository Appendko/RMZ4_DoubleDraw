-- BizHawk bridge: lets a local client (tools/emu.py) drive EmuHawk over TCP.
-- Start:  python tools/emu.py launch bizhawk     (uses a private config under work/bizhawk/)
-- Same line protocol as tools/bridge/mgba_bridge.lua ("ok <payload>" / "err <message>"), plus:
--   speed <percent>           -> ok          emulation speed (100 = normal; uses client.speedmode)
--   watch w <addr> [len]      -> ok <id>     bus-write callback; hits carry the PC (R15) and value
--   bp <addr>                 -> ok <id>     execute callback at <addr>
-- Differences from mGBA: keys are applied per frame with joypad.set; screenshots use
-- client.screenshot; savestates use savestate.save/load (BizHawk format, not mGBA's).
-- Listens on 127.0.0.1 only; the port in use goes to tools/bridge/bizhawk_bridge.port.

local BRIDGE_PORT = 47810
local MAX_HITS = 2000

local SCRIPT_DIR = (debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\][^/\\]*$")) or "."
local BIZHAWK_DIR = os.getenv("Z4DD_BIZHAWK_DIR")   -- set by tools/emu.py (absolute Lua path needed)
if BIZHAWK_DIR and BIZHAWK_DIR ~= "" then
  local lua_dir = BIZHAWK_DIR .. "/Lua/"
  package.cpath = lua_dir .. "?/core.dll;" .. lua_dir .. "?.dll;" .. package.cpath
end
local socket = require("socket.core")

local KEYS = { A = "A", B = "B", SELECT = "Select", START = "Start", RIGHT = "Right", LEFT = "Left",
               UP = "Up", DOWN = "Down", R = "R", L = "L" }
local KEY_BITS = { A = 0, B = 1, SELECT = 2, START = 3, RIGHT = 4, LEFT = 5, UP = 6, DOWN = 7, R = 8, L = 9 }

local server, clients, next_id = nil, {}, 1
local held = 0
local waiters = {}
local hits = {}
local watch_ids = {}     -- id -> { guids = {...}, desc }
local next_watch = 1
local BUS = "System Bus"

local tape, tape_from = nil, 0   -- input tape: tape[i] = key mask for emu frame (tape_from + i - 1)

local function log(msg) console.log("[bridge] " .. msg) end

local function parse_num(s)
  if s == nil then return nil end
  return math.tointeger(tonumber(s))
end

local function parse_keys(s)
  if s == nil then return nil end
  local n = parse_num(s)
  if n then return n end
  local mask = 0
  for k in s:upper():gmatch("[^+]+") do
    local bit = KEY_BITS[k]
    if bit == nil then return nil, "unknown key " .. k end
    mask = mask | (1 << bit)
  end
  return mask
end

local function after(frames, fn) waiters[#waiters + 1] = { frames, fn } end

local function record_hit(kind, id, addr, val, flags)
  if #hits >= MAX_HITS then table.remove(hits, 1) end
  local r = emu.getregisters()
  hits[#hits + 1] = string.format(
    '{"kind":"%s","id":%d,"frame":%d,"addr":"0x%08X","value":"0x%X","flags":"0x%X","pc":"0x%08X","lr":"0x%08X","cpsr":"0x%08X"}',
    kind, id, emu.framecount(), (addr or 0) & 0xFFFFFFFF, (val or 0) & 0xFFFFFFFF, (flags or 0) & 0xFFFFFFFF,
    (r.R15 or 0) & 0xFFFFFFFF, (r.R14 or 0) & 0xFFFFFFFF, (r.CPSR or 0) & 0xFFFFFFFF)
end

local commands = {}

function commands.ping(a, reply) reply("ok pong " .. emu.framecount()) end
function commands.frame(a, reply) reply("ok " .. emu.framecount()) end
function commands.info(a, reply)
  local title = memory.read_bytes_as_array(0x080000A0, 12, BUS)
  local s = {}
  for i, b in ipairs(title) do s[i] = string.char(b) end
  local code = memory.read_bytes_as_array(0x080000AC, 4, BUS)
  local c = {}
  for i, b in ipairs(code) do c[i] = string.char(b) end
  reply(string.format("ok %s %s %d", table.concat(s), table.concat(c), emu.framecount()))
end

local READERS = { [8] = memory.read_u8, [16] = memory.read_u16_le, [32] = memory.read_u32_le }
local WRITERS = { [8] = memory.write_u8, [16] = memory.write_u16_le, [32] = memory.write_u32_le }
for w, rd in pairs(READERS) do
  commands["r" .. w] = function(a, reply)
    local addr = parse_num(a[1])
    if not addr then return reply("err address") end
    reply(string.format("ok 0x%X", rd(addr, BUS)))
  end
  commands["w" .. w] = function(a, reply)
    local addr, val = parse_num(a[1]), parse_num(a[2])
    if not addr or not val then return reply("err address value") end
    WRITERS[w](addr, val, BUS)
    reply("ok")
  end
end

function commands.rr(a, reply)
  local addr, len = parse_num(a[1]), parse_num(a[2])
  if not addr or not len or len < 1 or len > 0x10000 then return reply("err address length(1..65536)") end
  local t = memory.read_bytes_as_array(addr, len, BUS)
  local s = {}
  for i, b in ipairs(t) do s[i] = string.format("%02x", b) end
  reply("ok " .. table.concat(s))
end

function commands.reg(a, reply)
  local name = (a[1] or ""):upper()
  local alias = { PC = "R15", LR = "R14", SP = "R13" }
  local v = emu.getregisters()[alias[name] or name]
  if v == nil then return reply("err register") end
  reply(string.format("ok 0x%08X", v & 0xFFFFFFFF))
end

function commands.keys(a, reply)
  local m, e = parse_keys(a[1])
  if not m then return reply("err " .. (e or "keys")) end
  held = m
  reply("ok " .. held)
end

function commands.hold(a, reply)
  local m, e = parse_keys(a[1])
  local n = parse_num(a[2])
  if not m or not n then return reply("err " .. (e or "keys frames")) end
  held = held | m
  after(n, function() held = held & ~m; reply("ok " .. emu.framecount()) end)
end

function commands.press(a, reply)
  local m, e = parse_keys(a[1])
  if not m then return reply("err " .. (e or "keys")) end
  held = held | m
  after(10, function()
    held = held & ~m
    after(10, function() reply("ok " .. emu.framecount()) end)
  end)
end

function commands.wait(a, reply)
  local n = parse_num(a[1])
  if not n then return reply("err frames") end
  after(n, function() reply("ok " .. emu.framecount()) end)
end

function commands.speed(a, reply)
  local n = parse_num(a[1])
  if not n then return reply("err percent") end
  client.speedmode(n)
  reply("ok " .. n)
end

function commands.shot(a, reply)
  if not a[1] then return reply("err path") end
  client.screenshot(a[1])
  reply("ok " .. a[1])
end

function commands.save(a, reply)
  if not a[1] then return reply("err path") end
  savestate.save(a[1], true)
  reply("ok")
end

function commands.load(a, reply)
  if not a[1] then return reply("err path") end
  savestate.load(a[1], true)
  reply("ok")
end

function commands.watch(a, reply)
  local kind, addr, len = a[1], parse_num(a[2]), parse_num(a[3]) or 1
  if (kind ~= "w" and kind ~= "r") or not addr or len < 1 or len > 64 then
    return reply("err type(w|r) address [len 1..64]")
  end
  local id = next_watch
  next_watch = id + 1
  local guids = {}
  local reg = kind == "w" and event.on_bus_write or event.on_bus_read
  for i = 0, len - 1 do
    guids[#guids + 1] = reg(function(ad, v, f) record_hit("watch", id, ad, v, f) end,
                            addr + i, "z4dd_watch_" .. id)
  end
  watch_ids[id] = { guids = guids, desc = string.format("watch %s 0x%08X %d", kind, addr, len) }
  reply("ok " .. id)
end

function commands.bp(a, reply)
  local addr = parse_num(a[1])
  if not addr then return reply("err address") end
  local id = next_watch
  next_watch = id + 1
  local g = event.on_bus_exec(function(ad, v, f) record_hit("bp", id, ad, v, f) end, addr, "z4dd_bp_" .. id)
  watch_ids[id] = { guids = { g }, desc = string.format("bp 0x%08X", addr) }
  reply("ok " .. id)
end

local function unwatch(id)
  for _, g in ipairs(watch_ids[id].guids) do event.unregisterbyid(g) end
  watch_ids[id] = nil
end

function commands.unwatch(a, reply)
  if a[1] == "all" then
    for id in pairs(watch_ids) do unwatch(id) end
    return reply("ok")
  end
  local id = parse_num(a[1])
  if not id or not watch_ids[id] then return reply("err id") end
  unwatch(id)
  reply("ok")
end

function commands.hits(a, reply)
  local out = "[" .. table.concat(hits, ",") .. "]"
  if a[1] == "clear" then hits = {} end
  reply("ok " .. out)
end

function commands.lua(a, reply, rest)
  local f, err = load("return " .. rest)
  if not f then f, err = load(rest) end
  if not f then return reply("err " .. err) end
  local ok, res = pcall(f)
  if not ok then return reply("err " .. tostring(res)) end
  reply("ok " .. tostring(res))
end

local quitting = false
-- play <file> [reboot]: raw little-endian u16 key masks (VBM bit order = KEY_BITS), one per
-- frame. With "reboot", the core is rebooted and tape entry 1 is emulated frame 0; otherwise
-- entry 1 is the next frame. "play off" stops. "tape" reports the position.
function commands.play(a, reply)
  if a[1] == "off" then tape = nil; reply("ok off"); return end
  local f = io.open(a[1] or "", "rb")
  if not f then reply("err cannot open " .. tostring(a[1])); return end
  local data = f:read("a"); f:close()
  local t = {}
  for i = 1, #data - 1, 2 do t[#t + 1] = string.unpack("<I2", data, i) end
  if a[2] == "reboot" then client.reboot_core(); tape_from = parse_num(a[3]) or 0 else tape_from = emu.framecount() end
  tape = t
  reply("ok " .. #t .. " " .. emu.framecount())
end
function commands.tape(a, reply)
  if not tape then reply("ok off"); return end
  reply("ok " .. (emu.framecount() - tape_from + 1) .. " " .. #tape)
end

function commands.quit(a, reply)
  reply("ok")
  quitting = true
end

function commands.exit(a, reply)   -- close EmuHawk itself
  reply("ok")
  quitting = "exit"
end

local function handle_line(c, line)
  local function reply(s)
    c.sock:send(s:gsub("[\r\n]", " ") .. "\n")
  end
  local cmd, rest = line:match("^%s*(%S+)%s*(.-)%s*$")
  if not cmd then return end
  local args = {}
  for w in rest:gmatch("%S+") do args[#args + 1] = w end
  local fn = commands[cmd:lower()]
  if not fn then return reply("err unknown command " .. cmd) end
  local ok, err = pcall(fn, args, reply, rest)
  if not ok then reply("err " .. tostring(err)) end
end

local function poll()
  local s = server:accept()
  if s then
    s:settimeout(0)
    local id = next_id
    next_id = id + 1
    clients[id] = { sock = s, buf = "" }
    log("client " .. id .. " connected")
  end
  for id, c in pairs(clients) do
    local data, err, partial = c.sock:receive(65536)
    local got = data or partial
    if got and #got > 0 then
      c.buf = c.buf .. got
      while true do
        local line, tail = c.buf:match("^(.-)\r?\n(.*)$")
        if not line then break end
        c.buf = tail
        handle_line(c, line)
      end
    end
    if err == "closed" then
      c.sock:close()
      clients[id] = nil
      log("client " .. id .. " closed")
    end
  end
end

local function apply_keys()
  local m = held
  if tape then
    local v = tape[emu.framecount() - tape_from + 1]
    if v then m = m | (v & 0x3FF) end
  end
  if m == 0 then return end
  local t = {}
  for name, bit in pairs(KEY_BITS) do
    if m & (1 << bit) ~= 0 then t[KEYS[name]] = true end
  end
  joypad.set(t)
end

local function step_waiters()
  if #waiters == 0 then return end
  local due, keep = {}, {}
  for _, w in ipairs(waiters) do
    w[1] = w[1] - 1
    if w[1] <= 0 then due[#due + 1] = w[2] else keep[#keep + 1] = w end
  end
  waiters = keep
  for _, fn in ipairs(due) do fn() end
end

-- start the server
local port = BRIDGE_PORT
while not server and port < BRIDGE_PORT + 20 do
  local s = socket.tcp()
  s:setoption("reuseaddr", false)
  if s:bind("127.0.0.1", port) then
    s:listen(4)
    s:settimeout(0)
    server = s
  else
    s:close()
    port = port + 1
  end
end
if not server then error("bridge: no free port") end
local f = io.open(SCRIPT_DIR .. "/bizhawk_bridge.port", "w")
if f then f:write(tostring(port)); f:close() end
log("listening on 127.0.0.1:" .. port)

event.onexit(function()
  for _, c in pairs(clients) do c.sock:close() end
  if server then server:close() end
end, "z4dd_bridge_exit")

while not quitting do
  poll()
  apply_keys()
  emu.frameadvance()
  step_waiters()
end
for _, c in pairs(clients) do c.sock:close() end
server:close()
log("stopped")
if quitting == "exit" then client.exit() end
