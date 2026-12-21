-- mGBA bridge: lets a local client (tools/emu.py) drive the emulator over TCP.
-- Start:  mGBA.exe --script tools/bridge/mgba_bridge.lua "<rom>"
-- Listens on 127.0.0.1 only. Port: BRIDGE_PORT below (the next free port if taken); the port in
-- use is written to tools/bridge/mgba_bridge.port so the client can find it.
--
-- Protocol: one command per line, one reply per line: "ok <payload>" or "err <message>".
-- Commands that wait for frames (hold, wait, press) reply when the frames have run.
-- Numbers: decimal or 0x-hex. Keys: A B SELECT START RIGHT LEFT UP DOWN R L, joined with "+".
--
--   ping                      -> ok pong <frame>
--   info                      -> ok <title> <code> <frame>
--   frame                     -> ok <frame>
--   r8|r16|r32 <addr>         -> ok <hex value>
--   rr <addr> <len>           -> ok <hex bytes>
--   w8|w16|w32 <addr> <val>   -> ok
--   reg <name>                -> ok <hex>              (r0..r12 sp lr pc cpsr)
--   keys <K+K|0|mask>         -> ok <mask>            keys held until changed (0 = none)
--   hold <K+K> <frames>       -> ok <frame>           hold, wait, release
--   press <K+K>               -> ok <frame>           hold 10 frames, release, wait 10 frames
--   wait <frames>             -> ok <frame>
--   shot <path>               -> ok <path>            screenshot (PNG)
--   save <path>               -> ok                   savestate to file (flags: all)
--   load <path>               -> ok                   load savestate file (save data not touched)
--   watch <w|r|rw|wc> <addr> [len] -> ok <id>         record hits (see "hits")
--   bp <addr>                 -> ok <id>              breakpoint, recorded like a watch hit
--   unwatch <id|all>          -> ok
--   hits [clear]              -> ok <json list>       recorded hits (max 2000 kept)
--   lua <code>                -> ok <result>          run Lua here (development only)
--   quit                      -> ok                   close the server (the game keeps running)

local BRIDGE_PORT = 47800
local MAX_HITS = 2000

local KEYS = { A = 0, B = 1, SELECT = 2, START = 3, RIGHT = 4, LEFT = 5, UP = 6, DOWN = 7, R = 8, L = 9 }

local server = nil
local clients = {}       -- id -> { sock, buf }
local next_id = 1
local held = 0           -- keys the bridge holds (bitmask)
local waiters = {}       -- { frames_left, fn }
local hits = {}
local watch_ids = {}     -- id -> description

local function log(msg) console:log("[bridge] " .. msg) end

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
    local bit = KEYS[k]
    if bit == nil then return nil, "unknown key " .. k end
    mask = mask | (1 << bit)
  end
  return mask
end

local function json_str(s)
  return '"' .. tostring(s):gsub('[%c"\\]', function(c)
    return string.format("\\u%04x", c:byte())
  end) .. '"'
end

local function after(frames, fn)
  waiters[#waiters + 1] = { frames, fn }
end

-- frame counter of our own: frames fails in mGBA 0.11-9227 (docs/emu_api.md)
local frames = 0

-- Watchpoint callbacks get one table {width, address, segment, oldValue, newValue, accessType}.
-- CPU registers can't be read in 0.11-9227, so there is no PC here (use the BizHawk bridge).
local function record_hit(kind, id, t)
  if #hits >= MAX_HITS then table.remove(hits, 1) end
  if type(t) ~= "userdata" and type(t) ~= "table" then t = {} end
  hits[#hits + 1] = string.format('{"kind":"%s","id":%d,"frame":%d,"addr":"0x%08X","old":"0x%X","value":"0x%X","width":%d,"access":%d}',
    kind, id, frames, (t.address or 0) & 0xFFFFFFFF, (t.oldValue or 0) & 0xFFFFFFFF,
    (t.newValue or 0) & 0xFFFFFFFF, t.width or 0, t.accessType or 0)
end

-- mGBA 0.10.5 has no watchpoints (no C.WATCHPOINT_TYPE): watch then answers "err type"
local WT = C.WATCHPOINT_TYPE or {}
local WATCH_TYPES = { w = WT.WRITE, r = WT.READ, rw = WT.RW, wc = WT.WRITE_CHANGE }

local commands = {}

function commands.ping(a, reply) reply("ok pong " .. frames) end
function commands.frame(a, reply) reply("ok " .. frames) end
function commands.info(a, reply)
  -- emu:getGameTitle()/getGameCode() fail in 0.11-9227: read the ROM header instead
  reply(string.format("ok %s %s %d", emu:readRange(0x080000A0, 12), emu:readRange(0x080000AC, 4), frames))
end

for _, w in ipairs({ 8, 16, 32 }) do
  commands["r" .. w] = function(a, reply)
    local addr = parse_num(a[1])
    if not addr then return reply("err address") end
    reply(string.format("ok 0x%X", emu["read" .. w](emu, addr)))
  end
  commands["w" .. w] = function(a, reply)
    local addr, val = parse_num(a[1]), parse_num(a[2])
    if not addr or not val then return reply("err address value") end
    emu["write" .. w](emu, addr, val)
    reply("ok")
  end
end

function commands.rr(a, reply)
  local addr, len = parse_num(a[1]), parse_num(a[2])
  if not addr or not len or len < 1 or len > 0x10000 then return reply("err address length(1..65536)") end
  local s = emu:readRange(addr, len)
  reply("ok " .. s:gsub(".", function(c) return string.format("%02x", c:byte()) end))
end

function commands.reg(a, reply)
  local ok, v = pcall(emu.readRegister, emu, a[1] or "")
  if not ok then return reply("err readRegister unavailable in this mGBA build") end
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
  after(n, function() held = held & ~m; reply("ok " .. frames) end)
end

function commands.press(a, reply)
  local m, e = parse_keys(a[1])
  if not m then return reply("err " .. (e or "keys")) end
  held = held | m
  after(10, function()
    held = held & ~m
    after(10, function() reply("ok " .. frames) end)
  end)
end

function commands.wait(a, reply)
  local n = parse_num(a[1])
  if not n then return reply("err frames") end
  after(n, function() reply("ok " .. frames) end)
end

function commands.shot(a, reply)
  if not a[1] then return reply("err path") end
  emu:screenshot(a[1])
  reply("ok " .. a[1])
end

function commands.save(a, reply)
  if not a[1] then return reply("err path") end
  reply(emu:saveStateFile(a[1], C.SAVESTATE.ALL) and "ok" or "err save failed")
end

function commands.load(a, reply)
  if not a[1] then return reply("err path") end
  -- default load flags (29) = everything except SAVEDATA: the cartridge save is not replaced
  reply(emu:loadStateFile(a[1]) and "ok" or "err load failed")
end

function commands.watch(a, reply)
  local t, addr, len = WATCH_TYPES[a[1] or ""], parse_num(a[2]), parse_num(a[3]) or 1
  if not t or not addr then return reply("err type(w|r|rw|wc) address [len]") end
  local id
  local cb = function(t) record_hit("watch", id, t) end
  if len > 1 then
    id = emu:setRangeWatchpoint(cb, addr, addr + len, t)
  else
    id = emu:setWatchpoint(cb, addr, t)
  end
  watch_ids[id] = string.format("watch %s 0x%08X %d", a[1], addr, len)
  reply("ok " .. id)
end

function commands.bp(a, reply)
  local addr = parse_num(a[1])
  if not addr then return reply("err address") end
  local id
  id = emu:setBreakpoint(function(t) record_hit("bp", id, t) end, addr)
  watch_ids[id] = string.format("bp 0x%08X", addr)
  reply("ok " .. id)
end

function commands.unwatch(a, reply)
  if a[1] == "all" then
    for id in pairs(watch_ids) do emu:clearBreakpoint(id) end
    watch_ids = {}
    return reply("ok")
  end
  local id = parse_num(a[1])
  if not id or not watch_ids[id] then return reply("err id") end
  emu:clearBreakpoint(id)
  watch_ids[id] = nil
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

function commands.quit(a, reply)
  reply("ok")
  for _, c in pairs(clients) do c.sock:close() end
  clients = {}
  if server then server:close(); server = nil end
  log("stopped")
end

local function handle_line(id, line)
  local c = clients[id]
  local function reply(s)
    if clients[id] then clients[id].sock:send(s:gsub("[\r\n]", " ") .. "\n") end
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

local function on_received(id)
  local c = clients[id]
  if not c then return end
  while true do
    local data, err = c.sock:receive(4096)
    if data then
      c.buf = c.buf .. data
      while true do
        local line, tail = c.buf:match("^(.-)\r?\n(.*)$")
        if not line then break end
        c.buf = tail
        handle_line(id, line)
      end
    else
      if err ~= socket.ERRORS.AGAIN then
        c.sock:close()
        clients[id] = nil
        log("client " .. id .. " closed")
      end
      return
    end
  end
end

local function on_accept()
  local sock, err = server:accept()
  if not sock then log("accept: " .. tostring(err)); return end
  local id = next_id
  next_id = id + 1
  clients[id] = { sock = sock, buf = "" }
  sock:add("received", function() on_received(id) end)
  sock:add("error", function()
    if clients[id] then clients[id].sock:close(); clients[id] = nil end
  end)
  log("client " .. id .. " connected")
end

-- emu:addKeys fails in 0.11-9227: keys are tried once and the bridge reports the failure
local keys_broken = false
callbacks:add("keysRead", function()
  if held == 0 or keys_broken then return end
  if not pcall(emu.addKeys, emu, held) then
    keys_broken = true
    log("key input unavailable in this mGBA build (emu:addKeys fails)")
  end
end)

callbacks:add("frame", function()
  frames = frames + 1
  if #waiters == 0 then return end
  local due = {}
  local keep = {}
  for _, w in ipairs(waiters) do
    w[1] = w[1] - 1
    if w[1] <= 0 then due[#due + 1] = w[2] else keep[#keep + 1] = w end
  end
  waiters = keep
  for _, fn in ipairs(due) do fn() end
end)

local port = BRIDGE_PORT
while not server and port < BRIDGE_PORT + 20 do
  local s, err = socket.bind("127.0.0.1", port)
  if s then
    local ok, lerr = s:listen()
    if lerr then
      s:close()
      log("listen failed: " .. tostring(lerr))
      break
    end
    server = s
    server:add("received", on_accept)
  elseif err == socket.ERRORS.ADDRESS_IN_USE then
    port = port + 1
  else
    log("bind failed: " .. tostring(err))
    break
  end
end

if server then
  -- mGBA 0.10.5 has no `script` global: fall back to this file's own path
  local dir = (script and script.dir) or
    (debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\][^/\\]*$")) or "."
  local f = io.open(dir .. "/mgba_bridge.port", "w")
  if f then f:write(tostring(port)); f:close() end
  log("listening on 127.0.0.1:" .. port)
end
