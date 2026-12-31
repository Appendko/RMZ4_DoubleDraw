-- Offline tests of lua/z4dd.lua: fake mGBA / BizHawk APIs and fake GBA memory.
-- Run from the repo root:  lua tests/test_z4dd.lua
local SCRIPT = "lua/z4dd.lua"
local tmp = (os.getenv("TEMP") or os.getenv("TMPDIR") or "/tmp"):gsub("\\", "/") .. "/z4dd_test"
if package.config:sub(1, 1) == "\\" then
  os.execute('mkdir "' .. tmp:gsub("/", "\\") .. '\\overlay" 2>nul')
else
  os.execute('mkdir -p "' .. tmp .. '/overlay"')
end

local fails, passes = 0, 0
local function check(cond, msg)
  if cond then passes = passes + 1 else fails = fails + 1; print("FAIL " .. msg) end
end

---------------------------------------------------------------- fake memory
local mem = {}
local function r8(a) return mem[a] or 0 end
local function w8(a, v) mem[a] = v & 0xFF end
local function r32(a) return r8(a) | r8(a + 1) << 8 | r8(a + 2) << 16 | r8(a + 3) << 24 end
local function w32(a, v) for i = 0, 3 do w8(a + i, v >> (8 * i)) end end
local writes = {}       -- address -> number of writes (by the script)

local A = { IGT = 0x02035918, GMODE = 0x0202F610, ZMODE = 0x0203660C, STAGE = 0x0202E910,
  WTYPE = 0x020366C0, WSUB = 0x020366C1, WITEM = 0x020366C3, ATTACK = 0x020366DF,
  TYPEC = 0x020366E0, AMMO = 0x020366E6, WDISP = 0x020366FA, READY = 0x02036700,
  TANKS = 0x020366BC, RECIPES = 0x02035900, BOSS_INV = 0x0203A4D4, GAME = 0x080000AC }
local function set_game(code) for i = 1, 4 do w8(A.GAME + i - 1, code:byte(i)) end end

local function game_reset()
  mem, writes = {}, {}
  set_game("B4ZJ")
  w32(A.IGT, 200000)
  w32(A.GMODE, 0x00000400)                       -- 00 04 00 00 free play
  for i, v in ipairs({ 1, 0, 0, 1 }) do w8(A.ZMODE + i - 1, v) end
  w8(A.STAGE, 0x08)
  w8(A.WTYPE, 1); w8(A.WITEM, 0); w8(A.ATTACK, 1); w8(A.WDISP, 2)
  for i, v in ipairs({ 0xFF, 0xFF, 0x20, 0xFF }) do w8(A.TANKS + i - 1, v) end
  for i = 0, 6 do w8(A.RECIPES + i, 0x40) end
end

---------------------------------------------------------------- fake hosts
local frame_cb, stop_cb = nil, nil
local igt_running = true
local function step(n)
  for _ = 1, n or 1 do
    if igt_running then w32(A.IGT, r32(A.IGT) + 1) end
    frame_cb()
  end
end
local function seconds(s) step(math.floor(s * 60 + 0.5)) end

local function clear_hosts()
  emu, callbacks, console, script, memory, event, gui = nil, nil, nil, nil, nil, nil, nil
  Z4DD, Z4DD_OVERRIDES = nil, nil
end

local keys, blocked = 0, false
local function load_mgba(overrides)
  clear_hosts()
  frame_cb, stop_cb = nil, nil
  emu = {
    read8 = function(self, a) assert(not blocked, "invalid context"); return r8(a) end,
    read32 = function(self, a) assert(not blocked, "invalid context"); return r32(a) end,
    -- as the real one: after a read of the buttons, all other calls in that frame fail
    read16 = function(self, a) assert(a == 0x04000130 and not blocked); blocked = true; return ~keys & 0x3FF end,
    write8 = function(self, a, v) writes[a] = (writes[a] or 0) + 1; w8(a, v) end,
    write32 = function(self, a, v) writes[a] = (writes[a] or 0) + 1; w32(a, v) end,
    readRange = function(self, a, n) local t = {}; for i = 1, n do t[i] = string.char(r8(a + i - 1)) end; return table.concat(t) end,
  }
  callbacks = { add = function(self, name, fn)
    if name == "frame" then frame_cb = function() blocked = false; fn(); blocked = false end elseif name == "shutdown" then stop_cb = fn end
  end }
  console = { log = function(self, m) end,
    createBuffer = function(self, n) return { clear = function() end, print = function(_, t) end } end }
  script = { dir = tmp }
  overrides = overrides or {}; overrides.LOG_FILE = overrides.LOG_FILE or ""
  Z4DD_OVERRIDES = overrides
  dofile(SCRIPT)
end

local screen_lines = 0
local function load_bizhawk(overrides)
  clear_hosts()
  frame_cb, stop_cb = nil, nil
  memory = {
    read_u8 = function(a, d) assert(d == "System Bus"); return r8(a) end,
    read_u32_le = function(a, d) assert(d == "System Bus"); return r32(a) end,
    read_bytes_as_array = function(a, n, d) assert(d == "System Bus"); local t = {}; for i = 1, n do t[i] = r8(a + i - 1) end; return t end,
    write_u32_le = function(a, v, d) assert(d == "System Bus"); writes[a] = (writes[a] or 0) + 1; w32(a, v) end,
    write_u8 = function(a, v, d) assert(d == "System Bus"); writes[a] = (writes[a] or 0) + 1; w8(a, v) end,
  }
  event = { onframeend = function(fn) frame_cb = fn end, onexit = function(fn) stop_cb = fn end }
  gui = { text = function() screen_lines = screen_lines + 1 end }
  overrides = overrides or {}; overrides.LOG_FILE = overrides.LOG_FILE or ""
  Z4DD_OVERRIDES = overrides
  dofile(SCRIPT)
end

local function read_out(name)
  local f = io.open(tmp .. "/" .. name, "rb")
  if not f then return nil end
  local s = f:read("a"); f:close(); return s
end

local function holding(w) return r8(A.WTYPE) == w.type and r8(A.WITEM) == w.item end
local function same_pair(p, q) return p[1] == q[1] and p[2] == q[2] end

---------------------------------------------------------------- log file
do
  local LOG = "test_log.txt"
  local function count(text) local n = 0; for _ in (read_out(LOG) or ""):gmatch(text) do n = n + 1 end; return n end
  os.remove(tmp .. "/" .. LOG); os.remove(tmp .. "/test_log_old.txt")
  game_reset()
  w32(0x0202FE5C, 0x0202FE5C); w32(0x0202FE60, 0x0202FE5C); w8(0x0202FE50, 24); w8(0x0202FE52, 24)   -- no weapon objects
  load_mgba({ STREAM_FILE = "", LOG_FILE = LOG }); local S = Z4DD.state
  step(70)
  check(count("==== Z4DD") == 1 and count("draw 0: ") == 1 and count("in the hand: ") == 1 and count("play: stage 08") == 1, "log: start, draw, weapon, scene")
  check(count("draw 0: " .. S.pair[1].name:gsub("%p", "%%%0")) == 1, "log: name of the weapon")
  local size = #read_out(LOG); step(300); check(#read_out(LOG) == size, "log: nothing new, nothing written")
  keys = 0x380; step(59); check(count("MARK") == 0, "log: a mark needs a second")
  step(100); check(count("MARK 1") == 1 and count("  colors ") == 16 and count("weapon objects") == 1, "log: L + R + Down writes one mark with a snapshot")
  keys = 0; step(1); w8(A.STAGE, 0x07); w8(A.ZMODE + 1, 4); w8(A.ZMODE + 2, 2); step(61)
  check(count("death: stage 07") == 1, "log: a death, another stage")
  w8(A.ZMODE + 1, 0); w8(A.ZMODE + 2, 0); w32(0x0202FE5C, 0x02000000); step(5); w32(0x0202FE5C, 0x0202FE5C); step(61)
  check(count("LIST of weapon objects looks wrong") == 1 and count("right again after 5 frames") == 1, "log: a wrong list, once")
  stop_cb(); check(count("script stopped") == 1, "log: end written")
  local f = io.open(tmp .. "/" .. LOG, "w"); f:write(("x"):rep(1000001)); f:close()
  load_mgba({ STREAM_FILE = "", LOG_FILE = LOG }); stop_cb()
  check(#read_out("test_log_old.txt") == 1000001 and #read_out(LOG) < 5000, "log: a large one is put aside")
  os.remove(tmp .. "/" .. LOG); load_mgba({ STREAM_FILE = "", LOG_FILE = "" }); step(100)
  check(read_out(LOG) == nil and read_out("z4dd_log.txt") == nil, "log: off")
end

---------------------------------------------------------------- mGBA: randomizer
game_reset()
load_mgba({ STREAM_FILE = "overlay/z4_stream.js" })
math.randomseed(7)
local S = Z4DD.state
check(frame_cb ~= nil and stop_cb ~= nil, "mGBA: frame and shutdown callbacks registered")
check(#Z4DD.pool == 54, "54 weapons in the pool")
local p1 = S.pair
check(p1[1].type ~= p1[2].type, "first pair: two different types")

step(1)   -- first frame: IGT baseline ("jump"), nothing written
check(r8(A.WTYPE) == 1, "first frame: no write yet")
step(1)
check(holding(p1[1]), "first play frame: weapon 1 written")
check(r8(A.WSUB) == p1[1].type and r8(A.ATTACK) == 2 and r8(A.AMMO) == 0xFF, "sub = type, attack C, ammo full")
check(r8(A.WDISP) == p1[1].type, "display set from bare hand")
w8(0x020366F8, 1); w8(0x020366F9, 0); step(1); check(r8(0x020366F8) == 1 and r8(0x020366F9) == 0, "loaded weapon pictures: left alone")
w8(0x020366F8, 2); step(1); check(r8(0x020366F8) == 1 and r8(0x020366F9) == 2, "after the pause menu: the weapon goes back to its own colors")

-- countdown: 30 s of play then a new pair; types differ; nothing of the old pair repeats
seconds(29.9)
check(same_pair(S.pair, p1), "no roll before 30 s")
seconds(0.2)
local p2 = S.pair
check(not same_pair(p2, p1) and S.rolls == 1, "roll after 30 s")
check(holding(p2[1]), "new weapon 1 written at once")
local repeats, sametype = 0, 0
local prev = p2
for _ = 1, 60 do
  seconds(30)
  local p = S.pair
  for _, w in ipairs(p) do if w == prev[1] or w == prev[2] then repeats = repeats + 1 end end
  if p[1].type == p[2].type then sametype = sametype + 1 end
  prev = p
end
check(repeats == 0, "60 rolls: no weapon from the previous pair (" .. repeats .. ")")
check(sametype == 0, "60 rolls: always two types (" .. sametype .. ")")

-- pause: IGT stops -> no roll, no writes
local pp = S.pair
local rem = S.remaining
igt_running = false
w8(A.WTYPE, 2); w8(A.WITEM, 0)       -- even a "lost" weapon is left alone while paused
writes = {}
seconds(60)
check(same_pair(S.pair, pp) and S.remaining == rem, "pause (IGT stopped): countdown frozen")
check(next(writes) == nil, "pause: no writes at all")
check(S.scene == "stopped" and S.running == false, "pause: scene stopped, not running")
igt_running = true
step(1)
check(holding(pp[S.slot]), "unpause: weapon put back at once")

-- dialogue: IGT runs, game mode 00 04 02 01 -> no writes, countdown waits (PAUSE_IN_TALK)
rem = S.remaining
w32(A.GMODE, 0x01020400); writes = {}
seconds(10)
check(next(writes) == nil and S.remaining == rem, "dialogue: no writes, countdown waits")
check(S.scene == "talk", "dialogue: scene talk")
w32(A.GMODE, 0x00000400)
-- dying (Zero mode byte 1 = 0x04): no writes
w8(A.ZMODE + 1, 0x04); writes = {}
seconds(2)
check(next(writes) == nil, "dying: no writes")
w8(A.ZMODE + 1, 0x00)
step(2)

-- the game drops the weapon (SELECT): back after BUFFER (0.5 s), not before
local cur = S.pair[S.slot]
w8(A.WTYPE, 2); w8(A.WITEM, 0)
seconds(0.4)
check(r8(A.WTYPE) == 2, "dropped: not back before 0.5 s")
seconds(0.2)
check(holding(cur), "dropped: back after 0.5 s")

-- type C switch: R toggles 0x020366E0, followed after 0.1 s
w8(A.TYPEC, 1)
step(4)
check(S.slot == 1, "switch: not followed before 0.1 s")
step(4)
check(S.slot == 2 and holding(S.pair[2]), "switch: weapon 2 after 0.1 s")
w8(A.TYPEC, 0); step(8)
check(S.slot == 1 and holding(S.pair[1]), "switch back: weapon 1")
-- holding weapon 2 while slot 1 is active counts as a rolled weapon (no fight with the game)
w8(A.WTYPE, S.pair[2].type); w8(A.WITEM, S.pair[2].item); seconds(1)
check(holding(S.pair[2]), "the other rolled weapon is left alone")
w8(A.WTYPE, S.pair[1].type); w8(A.WITEM, S.pair[1].item)

-- switching in the middle of an attack (ready0 = 3) ends the attack for every type
for _, w in ipairs(Z4DD.pool) do
  if w.item == 1 then
    local keep = S.pair
    S.pair = { keep[1], w }
    w8(A.TYPEC, 0); step(8); w8(A.READY, 3); w8(A.TYPEC, 1); step(8)
    check(holding(w) and r8(A.READY) == 1, "switch mid-attack to type " .. w.type .. ": attack ended")
    w8(A.TYPEC, 0); step(8); S.pair = keep
  end
end

-- safety net: stuck in an attack
do
  local keep = S.pair
  S.pair = { Z4DD.pool[1], keep[2].type ~= 3 and keep[2] or keep[1] }
  w8(A.WTYPE, 3); w8(A.WITEM, S.pair[1].item); w8(A.TYPEC, 0); step(8)
  w8(A.READY, 3); w8(A.READY + 1, 3); w8(A.READY + 2, 0)
  step(100); check(r8(A.READY) == 3, "attack state: left alone for 100 frames")
  step(30); check(r8(A.READY) == 1, "stuck for 2 s: released")
  w8(A.READY, 3)
  for i = 1, 40 do w8(A.READY + 1, i % 2); step(10) end
  check(r8(A.READY) == 3, "a long attack that keeps changing is left alone")
  local shield; for _, w in ipairs(Z4DD.pool) do if w.type == 4 then shield = w end end
  S.pair = { shield, keep[2] }; w8(A.WTYPE, 4); w8(A.WITEM, shield.item)
  w8(A.READY, 3); step(300); check(r8(A.READY) == 3, "a held shield is not released")
  w8(A.READY, 1); S.pair = keep; w8(A.WTYPE, keep[1].type); w8(A.WITEM, keep[1].item); step(2)
end

-- savestate load: IGT jumps -> no roll, weapon re-applied on the next frame
pp = S.pair
w32(A.IGT, 100); w8(A.WTYPE, 1); w8(A.WITEM, 0)
step(1)
check(r8(A.WTYPE) == 1, "jump frame: nothing written")
step(1)
check(holding(pp[S.slot]) and same_pair(S.pair, pp), "after a savestate load: same pair, re-applied")

-- extras
check(r8(A.TANKS + 3) == 0xFF, "Ice Wolf sub-tank not given: its door is open")
Z4DD.settings.OPEN_CARD_DOOR = false; step(1); check(r8(A.TANKS + 3) ~= 0xFF, "Ice Wolf sub-tank given when its door stays locked"); Z4DD.settings.OPEN_CARD_DOOR = true
check(r8(A.TANKS) == 0xFF and r8(A.TANKS + 2) == 0x20, "no refill outside the base")
w8(A.TANKS + 2, 0x05); w8(A.TANKS + 3, 0x00); w8(A.STAGE, 0x11); step(1)
check(r8(A.TANKS) == 0xFF and r8(A.TANKS + 2) == 0x20 and r8(A.TANKS + 3) == 0x20,
  "base: owned sub-tanks filled, not-owned kept")
w8(0x020366A4, 16); w8(A.TANKS + 2, 5); w8(A.ZMODE + 1, 9); step(1); check(r8(A.TANKS + 2) == 0x20, "base: also during a dialogue"); w8(A.ZMODE + 1, 0)
do   -- the countdown goes on while Zero is hit and waits while he dies
  local HP, M1 = 0x020366A4, A.ZMODE + 1
  local function run(n) local r = S.remaining; step(n); return r - S.remaining end
  w8(HP, 16); w8(M1, 0); w8(M1 + 1, 0); igt_running = true; step(2); S.remaining = 900
  w8(HP, 12); w8(M1, 4); check(run(17) == 17 and S.running, "hit: the countdown goes on")
  local rolls = S.rolls; S.remaining = 5; w8(A.WTYPE, 2); writes = {}
  step(10); check(S.rolls == rolls and next(writes) == nil and S.remaining == -5, "hit at 0 s: no draw and no writes yet")
  w8(M1, 0); step(1); check(S.rolls == rolls + 1 and holding(S.pair[S.slot]), "hit is over: drawn and given at once")
  check(S.remaining == 60 * 30 - 6, "hit: the next draw comes on time")
  w8(HP, 0); w8(M1, 4); check(run(10) == 0 and not S.running, "killing hit: it waits")
  w8(HP, 16); w8(M1 + 1, 2); check(run(10) == 0, "dying: it waits")
  w8(M1, 0); w8(M1 + 1, 0); step(3)
end
do   -- a new stage, a death, a savestate
  local function use() w8(A.TANKS + 2, 5); w8(A.TANKS + 3, 0) end
  local function tanks() return r8(A.TANKS) == 0xFF and r8(A.TANKS + 2) == 0x20 and r8(A.TANKS + 3) == 0x20 end
  local function die() w8(0x020366A4, 0); w8(A.ZMODE + 1, 4); step(3); igt_running = false; step(5) end
  local function live() w8(0x020366A4, 16); w8(A.ZMODE + 1, 0); igt_running = true; step(2) end
  use(); w8(A.STAGE, 0x08); step(1); check(tanks(), "sub-tanks: full in a new stage")
  use(); step(50); check(r8(A.TANKS + 2) == 5, "sub-tanks: once only")
  w8(A.ZMODE + 1, 4); step(3); w8(A.ZMODE + 1, 0); step(3); check(r8(A.TANKS + 2) == 5, "sub-tanks: not after a hit")
  die(); check(r8(A.TANKS + 2) == 5, "sub-tanks: not while dying"); live(); check(tanks(), "sub-tanks: full after a death")
  use(); step(20); check(r8(A.TANKS + 2) == 5, "sub-tanks: once per death")
  die(); w8(0x020366A4, 64); w8(A.ZMODE + 1, 0); step(1); use(); step(1); use(); live()    -- the game puts the old values back while Zero appears
  check(tanks(), "sub-tanks: full after a death, also when the game writes them again")
  die(); w32(A.IGT, 100); live(); check(tanks(), "sub-tanks: full after a game over (the time jumps back)")
  use(); igt_running = false; step(5); check(r8(A.TANKS + 2) == 5, "sub-tanks: not in a pause")
  w32(A.GMODE, 0x300); w8(A.STAGE, 0x11); step(3); check(r8(A.TANKS + 2) == 5, "sub-tanks: not while the base loads")
  w32(A.GMODE, 0x400); w8(A.ZMODE + 1, 9); step(1); check(tanks(), "sub-tanks: full in the scene after a mission, before the game saves (the time stands still)")
  w8(A.ZMODE + 1, 0); igt_running = true; step(1)
  use(); w32(A.IGT, 9000); w8(A.STAGE, 0x05); step(5); check(r8(A.TANKS + 2) == 5, "sub-tanks: not by a savestate from another stage")
  w8(A.STAGE, 0x11); step(1)
end
check(r8(A.RECIPES) == 0xFF and r8(A.RECIPES + 6) == 0xFF and r8(A.RECIPES + 7) == 0,
  "recipes and parts: set on 7 bytes")
S.traits = { Z4DD.normal, Z4DD.normal }   -- (a Rapid weapon makes it 30)
w8(A.BOSS_INV, 90); step(1)
check(r8(A.BOSS_INV) == 60, "boss invincibility 90 -> 60")
w8(A.BOSS_INV, 200); step(1)
check(r8(A.BOSS_INV) == 200, "boss slot: a value above 90 is left alone")

-- outputs
local js = read_out("overlay/z4_stream.js")
check(js and js:match('^window%.rmState={"active":true,"weapons":%[{"id":"%x%x%x%x"') ~= nil,
  "stream file: " .. tostring(js and js:sub(1, 80)))
check(js and js:find('"interval":30000') ~= nil, "stream: interval 30000 ms")
-- throttle: same second -> no rewrite; next second -> rewritten
os.remove(tmp .. "/overlay/z4_stream.js"); step(1)
check(read_out("overlay/z4_stream.js") == nil, "stream file not rewritten within the same second")
step(60)
check(read_out("overlay/z4_stream.js") ~= nil, "stream file rewritten when the seconds change")
check(read_out("Z4R_Output.txt") == nil, "no other output file")
stop_cb()
check(read_out("overlay/z4_stream.js") == 'window.rmState={"active":false};', "stop: stream inactive")

-- JSON escaping
check(Z4DD.stream_text(true):find('\\"') == nil, "no stray quotes")

---------------------------------------------------------------- settings variants
game_reset()
load_mgba({ PAUSE_IN_TALK = false, STREAM_FILE = "", PERIOD = 2 })
S = Z4DD.state
step(2)
w32(A.GMODE, 0x01020400); writes = {}
seconds(2.5)
check(S.rolls == 1, "PAUSE_IN_TALK=false: countdown runs in dialogue")
check(next(writes) == nil, "...but the roll is not written during dialogue")
w32(A.GMODE, 0x00000400); step(1)
check(holding(S.pair[S.slot]), "...it is written on the next play frame")

game_reset()
load_mgba({ RANDOMIZE = false, FREE_PART = true, FREE_RECIPE = false, BOSS_INVINCIBILITY = 0,
            SUBTANK_REFILL = false, FREE_ICEWOLF_SUBTANK = false, STREAM_FILE = "" })
step(3); w8(A.BOSS_INV, 90); seconds(1)
check(r8(A.WTYPE) == 1, "RANDOMIZE=false: weapon untouched")
check(r8(A.RECIPES) == 0xF0 | 0x40, "FREE_PART only: high nibble set")
check(r8(A.BOSS_INV) == 90 and r8(A.TANKS + 3) == 0xFF, "boss clamp and free tank off")

-- cooldown boost: shot type, ready1 == 2 -> reset to 3
game_reset()
load_mgba({ COOLDOWN_BOOST = true, STREAM_FILE = "" })
S = Z4DD.state
step(2)
-- force a shot weapon active
for _, w in ipairs(Z4DD.pool) do if w.type == 3 then S.pair[1] = w; break end end
w8(A.TYPEC, 0); S.slot = 1
w8(A.WTYPE, S.pair[1].type); w8(A.WITEM, S.pair[1].item)
w8(A.READY + 1, 0x02); step(6)
check(r8(A.READY + 1) == 0x03, "cooldown boost: shot ready1 2 -> 3")

---------------------------------------------------------------- the Cyber-elf starts at level 5
local ELF, MODE_KIND = 0x020366F0, 0x020366C7        -- +0 level, +1-3 set, +4 capacity, +5 kind (FF: no elf yet); 1 = hard mode
local function elf_level(level, kind, hard, overrides, gmode)
  game_reset()
  w8(ELF, level); w8(ELF + 5, kind); w8(MODE_KIND, hard)
  if gmode then w32(A.GMODE, gmode) end
  overrides = overrides or {}; overrides.STREAM_FILE = ""
  load_mgba(overrides); step(5)
  local rest = 0
  for i = 1, 5 do rest = rest + (writes[ELF + i] or 0) end
  return r8(ELF), writes[ELF] or 0, rest
end
local level, count, rest = elf_level(0, 0xFF, 0)
check(level == 5 and count == 1 and rest == 0, "elf: new game, level 5, written once, nothing else")
check(select(2, elf_level(0, 3, 0)) == 0, "elf: a save that has the elf keeps level 0")
check(elf_level(3, 3, 0) == 3 and elf_level(7, 3, 0) == 7, "elf: levels in a save stay")
check(select(2, elf_level(0, 0xFF, 1)) == 0, "elf: not in hard mode, which has no levels")
check(select(2, elf_level(0, 0xFF, 0, nil, 0x01020400)) == 0, "elf: not in dialogue")
check(select(2, elf_level(0, 0xFF, 0, { START_ELF_LEVEL = 0 })) == 0, "elf: setting 0 = as in the game")
check(elf_level(0, 0xFF, 0, { START_ELF_LEVEL = 3 }) == 3, "elf: another level")
check(elf_level(0, 0xFF, 0, { START_ELF_LEVEL = 99 }) == 7, "elf: never above 7")
check(elf_level(0, 0xFF, 0, { RANDOMIZE = false }) == 5, "elf: also with the weapons off")

---------------------------------------------------------------- a new game starts with S-Crystals
local function crystals(have, kind, stage, overrides)
  game_reset(); w8(0x020358CA, have); w8(ELF + 5, kind); w8(A.STAGE, stage)
  overrides = overrides or {}; overrides.STREAM_FILE = ""
  load_mgba(overrides); step(5); return r8(0x020358CA)
end
check(crystals(0x30, 0xFF, 1) == 0x32, "S-Crystals: two in a new game, the part next to them stays")
check(crystals(0x05, 0xFF, 1) == 5, "S-Crystals: never fewer than before")
check(crystals(0x01, 0xFF, 0x11) == 1, "S-Crystals: none in the base, where they are spent")
check(crystals(0x00, 3, 1) == 0, "S-Crystals: none in a save that has the elf")
check(crystals(0x00, 0xFF, 1, { START_S_CRYSTALS = 0 }) == 0, "S-Crystals: setting 0 = none")
check(crystals(0x40, 0xFF, 1, { START_S_CRYSTALS = 99 }) == 0x4F, "S-Crystals: never above 15")

---------------------------------------------------------------- the result page: 100, 100, Z
do
  local PAGE, SCORE, REC, MAP = 0x020303DC, 0x0202E8E0, 0x02035910, 0x06001000
  local function cell(x, y) local a = MAP + (y * 32 + x) * 2; return r8(a) | r8(a + 1) << 8 end
  local function set(x, y, v) local a = MAP + (y * 32 + x) * 2; w8(a, v); w8(a + 1, v >> 8) end
  local function result(page, overrides, game, change)
    game_reset(); if game then set_game(game) end
    w8(PAGE, page); w32(SCORE, REC); w8(SCORE + 5, 72)
    for i = 0, 6 do w8(SCORE + 0x14 + i, 10 + i) end
    w8(REC + 1, 2); w8(REC + 2, 5); w8(REC + 4, 4); w8(REC + 0x0C, 150); w8(REC + 0x14, 3)
    set(16, 13, 0x501A); set(17, 13, 0x6100); set(18, 13, 0x501A)
    for x = 16, 28 do set(x, 14, 0x501A); set(x, 15, 0x501A) end
    for x = 0, 7 do set(17 + x, 14, 0xF338 + x); set(19 + x, 15, 0xF3E0 + x) end
    if change then change() end
    overrides = overrides or {}; overrides.STREAM_FILE = ""
    igt_running = false; load_mgba(overrides); step(3); igt_running = true
    return r8(SCORE + 5), r8(REC + 0x0C) | r8(REC + 0x0D) << 8, r8(REC + 1), cell(17, 13)
  end
  local total, sum, rank, level = result(2)
  check(total == 100 and sum == 300 and rank == 6, "result: total 100, sum 100 per mission, rank S")
  check(level == 0x61D3 and cell(16, 13) == 0x501A and cell(18, 13) == 0x501A, "result: the S is drawn as a Z, its neighbors stay")
  local items = 0
  for i = 0, 6 do if r8(SCORE + 0x14 + i) == 10 + i then items = items + 1 end end
  check(items == 7 and r8(REC + 2) == 5 and r8(REC + 4) == 4 and r8(REC + 0x14) == 3, "result: the seven items, the saved code name and the count stay")
  check(cell(17, 14) == 0x60CF and cell(21, 14) == 0x60C4 and cell(22, 14) == 0x501A, "result: first line of the name, the rest is empty")
  check(cell(18, 15) == 0x501A and cell(19, 15) == 0x60DB and cell(23, 15) == 0x61D4 and cell(27, 15) == 0x60D6 and cell(28, 15) == 0x501A, "result: second line up to the right edge")
  check(r32(0x06004000 + 0x1D3 * 32 + 4) == 0x96666669, "result: the Z's picture")
  local before = writes[0x060016A0]
  step(5); check(writes[0x060016A0] == before, "result: drawn once")
  total, sum, rank, level = result(1)
  check(total == 100 and sum == 300 and rank == 6 and level == 0x6100, "result: page not shown yet: values, no drawing")
  for _, page in ipairs({ 0, 8 }) do
    total, sum, rank, level = result(page)
    check(total == 72 and sum == 150 and rank == 2 and level == 0x6100, "result: nothing at step " .. page)
  end
  total, sum, rank, level = result(2, { RESULT_Z = false })
  check(total == 72 and sum == 150 and rank == 2 and level == 0x6100 and cell(17, 14) == 0xF338, "result: setting off = as in the game")
  check(result(2, nil, nil, function() w32(SCORE, 0) end) == 72, "result: not without a mission's record")
  check(result(2, nil, nil, function() w8(REC + 0x14, 0) end) == 72, "result: not before the first mission is counted")
  check(result(2, nil, nil, function() w32(A.GMODE, 0x100) end) == 72, "result: not in another part of the game")
  result(2, nil, "B4ZE")
  check(cell(17, 14) == 0x61D4 and cell(18, 14) == 0x6101 and cell(22, 14) == 0x61D7 and cell(23, 14) == 0x501A, "result, US: KAIJIN")
  check(cell(17, 15) == 0x501A and cell(18, 15) == 0x61D8 and cell(27, 15) == 0x61D8, "result, US: RANDOMIZER")
  local function menu(s, overrides, map)
    return function()
      w32(A.GMODE, 0x10201); set(12, 2, map or 0x20CA); set(12, 3, 0x20EA)
      w32(0x06004000 + 0xCA * 32 + 20, s); w32(0x06004000 + 0xEA * 32 + 4, 0x1ADFD312)
    end
  end
  local TOP = 0x06004000 + 0xCA * 32 + 20
  result(0, nil, nil, menu(0x13BDDB31)); check(r32(TOP) == 0x1FFFFFF1, "result: Z in the pause menu")
  result(0, nil, nil, menu(0x12345678)); check(r32(TOP) == 0x12345678, "result: another picture in that place stays")
  result(0, nil, nil, menu(0x13BDDB31, nil, 0x20CB)); check(r32(TOP) == 0x13BDDB31, "result: another level in the menu stays")
  result(0, { RESULT_Z = false }, nil, menu(0x13BDDB31)); check(r32(TOP) == 0x13BDDB31, "result: setting off, the menu stays")
end

---------------------------------------------------------------- traits
game_reset()
load_mgba({ STREAM_FILE = "" })
check(Z4DD.settings.TRAITS == true and Z4DD.settings.TRAIT_COLOR == true, "traits and their colors are on by default")
game_reset()
load_mgba({ TRAITS = false, STREAM_FILE = "", PERIOD = 0.1 })
S = Z4DD.state
for _ = 1, 20 do seconds(0.1) end
check(S.traits[1] == Z4DD.normal and S.traits[2] == Z4DD.normal, "TRAITS off: no traits")

game_reset()
load_mgba({ TRAITS = true, STREAM_FILE = "", PERIOD = 0.1 })
S = Z4DD.state
local seen = {}
for _ = 1, 600 do seconds(0.1); for i = 1, 2 do seen[S.traits[i].id] = true end end
for _, id in ipairs({ "", "heavy", "rapid", "wild", "fire", "ice", "thunder", "homing", "triple", "wave", "gemini", "spin", "giant", "orbit", "barrier", "reflect", "recoil", "carpet" }) do
  check(seen[id], "600 rolls: trait '" .. id .. "' seen")
end

game_reset()
load_mgba({ TRAITS = true, STREAM_FILE = "" })
S = Z4DD.state
local T = Z4DD.traits
local function weapon(id) for _, w in ipairs(Z4DD.pool) do if w.id == id then return w end end end
local function has(id, trait)
  for _ = 1, 40 do for _, t in ipairs(Z4DD.trait_choices(weapon(id))) do if t.id == trait then return true end end end
  return false
end
check(#Z4DD.trait_choices(weapon("0312")) == 0 and #Z4DD.trait_choices(weapon("0400")) == 0, "no-damage weapons: no trait")
check(has("0311", "fire") and has("0311", "swift") and has("0311", "rapid") and has("0311", "wild"), "shots: element, swift, rapid, wild")
check(has("0308", "wild") and has("030C", "wild") and has("0505", "wild"), "shots the game moves on one axis: wild too")
check(not has("0304", "fire") and has("0304", "ice"), "a fire weapon does not roll fire")
check(not has("0503", "fire") and has("0503", "heavy"), "Egg Bomb: no element trait")
for _, id in ipairs({ "0500", "0502", "0504", "0505", "0508", "050B", "050C", "050D" }) do
  check(not (has(id, "fire") or has(id, "ice") or has(id, "thunder")) and has(id, "wild"), id .. ": strong bomb, no element trait")
end
check(has("0506", "fire") and has("0311", "fire"), "Hive Bomb (weak) and shots: element traits")
check(not has("0700", "ice") and has("0700", "heavy") and has("0700", "rapid"), "blades: heavy and rapid only")
check(#Z4DD.trait_choices(weapon("060B")) == 1 and #Z4DD.trait_choices(weapon("0403")) == 1, "rods and shields: heavy only")
check(Z4DD.trait_choices(weapon("0307"))[1] == T.heavy2, "Ice Buster: heavy without the slower shot")
check(Z4DD.shown_power(weapon("0302"), T.heavy) == "10x4", "power: hits per shot kept")
check(Z4DD.shown_power(weapon("030A"), T.rapid) == "2/4", "power: both parts scaled")
check(Z4DD.shown_power(weapon("0310"), T.rapid) == "1", "power: never below 1")
local WOBJ, EOBJ, BOSSOBJ, DEFS = 0x020379B0 + 3 * 0xEC, 0x03004B80 + 5 * 0xC4, 0x0203A440, 0x08855000
local function use(id, trait)
  game_reset()
  S.pair = { weapon(id), weapon(id:sub(1, 2) == "07" and "0311" or "0700") }
  S.traits = { trait, Z4DD.normal }
  S.remaining, S.slot = 1800, 1
  step(2)
end
local function shot(uid, dmg, over, vx)
  w8(WOBJ + 0x08, 1); w8(WOBJ + 0x0A, 1); w8(WOBJ + 0x1C, uid); w32(WOBJ + 0x74, DEFS)
  w8(DEFS, 0); w8(DEFS + 1, 0); w8(DEFS + 3, dmg)
  w8(WOBJ + 0xAA, over or 0); w32(WOBJ + 0x5C, vx or 0); w32(WOBJ + 0x60, 0)
end
local function hp(o) return r8(o + 0xA4) | r8(o + 0xA5) << 8 end
local function set_hp(o, v) w8(o + 0xA4, v & 0xFF); w8(o + 0xA5, v >> 8) end

use("0311", T.heavy)
shot(9, 8, 0, 1000); step(1)
check(r8(WOBJ + 0xAB) == 16 and r8(WOBJ + 0xAA) == 1, "heavy: damage 8 -> 16, override flag set")
check(r32(WOBJ + 0x5C) == 500, "heavy: speed x0.5")
step(5)
check(r8(WOBJ + 0xAB) == 16 and r32(WOBJ + 0x5C) == 500, "heavy: applied once, not again every frame")
S.slot = 2; w8(A.TYPEC, 1); S.traits[2] = T.swift; S.pair[2] = weapon("0508"); step(3)
check(r8(WOBJ + 0xAB) == 16, "a shot in flight keeps its trait after a switch")
use("0311", T.swift)
shot(10, 8, 0, 0x100000000 - 1000); step(1)
check(r8(WOBJ + 0xAA) == 0 and r32(WOBJ + 0x5C) == 0x100000000 - 2000, "swift: normal damage, twice as fast to the left")
for i = 1, 3 do
  w8(WOBJ + 0x0A, 0); step(1); shot(10, 8, 0, 1000); step(3)
  check(r32(WOBJ + 0x5C) == 2000, "swift: shot " .. i + 1 .. " in the same slot is fast too")
end
use("030C", T.swift)
shot(20, 4, 0, 0); w32(WOBJ + 0x60, 0x100000000 - 512); step(1)
check(r32(WOBJ + 0x60) == 0x100000000 - 1024, "swift: Vertical Shot, up twice as fast")
use("0311", T.swift)
shot(21, 8, 0, 1000); w32(WOBJ + 0x60, 0x100000000 - 512); step(1)
check(r32(WOBJ + 0x5C) == 2000 and r32(WOBJ + 0x60) == 0x100000000 - 512, "swift: Cannon Buster keeps the height of its arc")
use("0311", T.wild)
local turned, bad = 0, 0
for i = 1, 60 do
  w8(WOBJ + 0x0A, 0); step(1); shot(23, 8, 0, 1000); step(1)   -- the slot is used again, with the same ID
  local x, y = r32(WOBJ + 0x5C), r32(WOBJ + 0x60)
  if y >= 0x80000000 then y = y - 0x100000000 end
  if math.abs(math.sqrt(x * x + y * y) - 1000) > 2 or math.abs(y) > x + 2 then bad = bad + 1 end
  if math.abs(y) > 250 then turned = turned + 1 end
  step(1); if r32(WOBJ + 0x5C) ~= x then bad = bad + 1 end
end
w8(WOBJ + 0x0A, 0); step(1)
check(r32(WOBJ + 0x5C) == 0 and r32(WOBJ + 0x60) == 0, "a finished wild shot leaves no speed behind")
check(bad == 0 and turned == 60, "wild: turned once, 15 to 45 degrees, same speed")
use("0308", T.wild)
local function pos(o) return r32(WOBJ + 0x54 + o) end
w32(WOBJ + 0x54, 50000); w32(WOBJ + 0x58, 30000); shot(90, 6, 0, 1536); step(1)
local vx, vy = r32(WOBJ + 0x5C), r32(WOBJ + 0x60); if vy >= 0x80000000 then vy = vy - 0x100000000 end
for i = 1, 5 do w32(WOBJ + 0x54, pos(0) + vx); step(1) end       -- the game moves x only
check(pos(4) == 30000 + 5 * vy and pos(0) == 50000 + 5 * vx, "wild Beam Shot: the missing vertical part is added")
step(5); check(pos(4) == 30000 + 5 * vy, "...not while the shot stands still")
w32(WOBJ + 0x54, pos(0) + vx); w32(WOBJ + 0x58, pos(4) + 77); step(1)
check(pos(4) == 30000 + 5 * vy + 77, "...and not when the game moves it itself")
local y1 = pos(4); w32(WOBJ + 0x60, 0); w32(WOBJ + 0x54, pos(0) + vx); step(1)
check(pos(4) == y1, "...and not after the game gave it a new direction")
use("030E", T.wild)
w32(WOBJ + 0x54, 50000); w32(WOBJ + 0x58, 30000); w32(WOBJ + 0xC0, 30000); shot(91, 6, 0, 1536); step(1)
vx, vy = r32(WOBJ + 0x5C), r32(WOBJ + 0x60); if vy >= 0x80000000 then vy = vy - 0x100000000 end
for i = 1, 5 do w32(WOBJ + 0x54, pos(0) + vx); w32(WOBJ + 0x58, r32(WOBJ + 0xC0)); step(1) end
check(r32(WOBJ + 0xC0) == 30000 + 5 * vy, "wild Bend Laser: its start height moves")
use("0302", T.heavy)
shot(11, 1, 1); w8(WOBJ + 0xAB, 5); step(1)
check(r8(WOBJ + 0xAB) == 10, "a damage the game set itself (Drill Shot 5) is the base")
use("0311", T.ice)
shot(12, 8); step(1)
check(r8(WOBJ + 0xAC) == 3 and r8(WOBJ + 0xAA) == 2, "ice: element written, damage left alone")

-- a new shot in the same slot where the game left our values of the last shot in place (seen on Steam)
local function reborn(times)
  for _ = 1, times or 1 do w8(WOBJ + 0x0A, 0); step(2); w8(WOBJ + 0x0A, 1); step(2) end
end
use("0311", T.heavy); shot(30, 8); step(1); reborn(4)
check(r8(WOBJ + 0xAB) == 16 and r8(WOBJ + 0xAA) == 1, "leftover damage: not doubled again")
S.traits = { Z4DD.normal, Z4DD.normal }; reborn()
check(r8(WOBJ + 0xAB) == 8 and r8(WOBJ + 0xAA) == 0, "leftover damage: a shot without a trait gets the normal value back")
use("0311", T.heavy); shot(31, 1, 9); w8(WOBJ + 0xAB, 2); step(1); reborn(3)
check(r8(WOBJ + 0xAB) == 4, "leftover damage: base is the value the game had set")
S.traits = { T.rapid, T.rapid }; reborn()
check(r8(WOBJ + 0xAB) == 1, "leftover damage: the next trait starts from the game's value")
S.traits = { Z4DD.normal, Z4DD.normal }; reborn()
check(r8(WOBJ + 0xAB) == 2 and r8(WOBJ + 0xAA) == 9, "leftover damage: the game's own setting is restored")
use("0311", T.fire); shot(32, 8); step(1); S.traits = { T.ice, T.ice }; reborn()
S.traits = { Z4DD.normal, Z4DD.normal }; reborn()
check(r8(WOBJ + 0xAA) == 0, "leftover element: a shot without a trait has none")

-- hits with the original damage: HP corrected; hits with ours: left alone
use("0700", T.heavy2)
set_hp(EOBJ, 300); set_hp(BOSSOBJ, 64); w32(EOBJ + 0x80, WOBJ + 0x74); w32(BOSSOBJ + 0x80, WOBJ + 0x74)
shot(13, 16); step(2)
w8(WOBJ + 0xAA, 0); set_hp(EOBJ, 284); set_hp(BOSSOBJ, 56); step(1)
check(hp(EOBJ) == 268, "blade hit: enemy loses 32 instead of 16")
check(hp(BOSSOBJ) == 48, "blade hit: boss (half damage) loses 16 instead of 8")
step(3); check(hp(EOBJ) == 268, "a hit is corrected only once")
set_hp(EOBJ, 268 - 32); step(1)
check(hp(EOBJ) == 236, "a hit that used our damage is not corrected again")
w8(WOBJ + 0xAA, 0); set_hp(BOSSOBJ, 2); step(1)
check(hp(BOSSOBJ) == 1, "a correction never kills")
w8(WOBJ + 0xAA, 0); set_hp(EOBJ, 0); step(1)
check(hp(EOBJ) == 0, "a defeated enemy stays defeated")
w32(EOBJ + 0x80, 0x02036674); set_hp(EOBJ, 100); step(1); set_hp(EOBJ, 90); step(1)
check(hp(EOBJ) == 90, "HP lost to something else is left alone")
-- an enemy that touches Zero in the frame of the hit names Zero, not the attack
local function touched(from, to, met, status)
  w8(WOBJ + 0xAA, 0); w32(WOBJ + 0x80, 0); w32(WOBJ + 0x8C, 0); set_hp(EOBJ, from); step(1)
  w8(WOBJ + 0xAA, 0); w32(WOBJ + 0x80, met); w32(WOBJ + 0x8C, status); set_hp(EOBJ, to); step(1)
end
touched(100, 84, EOBJ + 0x74, 5); check(hp(EOBJ) == 68, "hit while it touches Zero: the attack that met it counts")
touched(100, 84, EOBJ + 0x74, 0x120); check(hp(EOBJ) == 84, "...if it did so in this frame (else a copy hit, with our damage)")
touched(100, 84, BOSSOBJ + 0x74, 4); check(hp(EOBJ) == 68, "...or the attack that hit something in this frame")
touched(100, 84, BOSSOBJ + 0x74, 0); check(hp(EOBJ) == 84, "...but not one that hit nothing")
w32(WOBJ + 0x80, 0); w32(WOBJ + 0x8C, 0)

use("0700", T.rapid2); w8(A.BOSS_INV, 90); step(1)
check(r8(A.BOSS_INV) == 30, "rapid: boss invincibility 30")
w8(A.TYPEC, 1); step(9); w8(A.BOSS_INV, 90); step(1)
check(r8(A.BOSS_INV) == 60, "...only while that weapon is in use")
use("0311", T.rapid); w8(A.READY + 1, 2); step(6)
check(r8(A.READY + 1) == 3, "rapid: cooldown ended early")
check(Z4DD.stream_text(true):find('"power":"4","trait":"rapid"', 1, true) ~= nil, "stream: trait and changed power")
shot(14, 8); igt_running = false; writes = {}; step(5); igt_running = true
check(next(writes) == nil, "pause: traits write nothing")

-- colors: the weapon's palette takes the trait's color, and gets its own back
local PAL = 0x03002D00
local function pal(i) return r8(PAL + i * 2) | r8(PAL + i * 2 + 1) << 8 end
local function set_pal(i, v) w8(PAL + i * 2, v & 0xFF); w8(PAL + i * 2 + 1, v >> 8) end
use("0311", T.swift); set_pal(0, 0x7FFF); set_pal(1, 0x7FFF); set_pal(2, 0x001F); set_pal(3, 0); step(1)
local green = pal(1)
check(green == (9 | 31 << 5 | 13 << 10), "swift: white becomes green")
check(pal(2) > 0 and pal(2) < green and pal(3) == 0 and pal(0) == 0x7FFF, "darker colors stay darker, black and color 0 stay")
step(10); check(pal(1) == green, "color written once, not darker every frame")
set_pal(1, 0x1234); step(1); check(pal(1) ~= 0x1234 and pal(1) ~= green, "the game's new colors are tinted too")
w8(A.TYPEC, 1); step(9)
check(pal(1) == 0x1234 and pal(2) == 0x001F, "weapon without a trait: own colors back")
w8(A.TYPEC, 0); step(9); check(pal(1) ~= 0x1234, "...and tinted again after the switch back")
w8(A.ZMODE + 1, 0x09); step(1); check(pal(1) == 0x1234, "dialogue: own colors back")
use("0311", T.swift); Z4DD.settings.TRAIT_COLOR = false; set_pal(1, 0x7FFF); step(3)
check(pal(1) == 0x7FFF, "TRAIT_COLOR off: no color change")

use("0312", T.rgb)
local colors, rgb_seen = {}, 0
for _ = 1, 60 do
  set_pal(1, 31 | 31 << 5); set_pal(2, 0x7FFF); step(1)   -- yellow, white
  if pal(2) ~= 0x7FFF then check(false, "Lamp: the white core of the light stays white") end
  local want = ({ [31] = 2, [31 | 31 << 5] = 1, [31 << 5] = 1, [31 << 10] = 3 })[pal(1)]
  if want then check(T.rgb.element == want, "RGB: the element goes with the color") end
  if not colors[pal(1)] then colors[pal(1)] = true; rgb_seen = rgb_seen + 1 end
end
check(colors[31] and colors[31 << 5] and colors[31 << 10] and rgb_seen > 40, "RGB: red, green, blue and the colors between")

---------------------------------------------------------------- visible traits (GBA)
do
  local H, POOL0, Z, N = 0x0202FE48, 0x020379B0, 0x02036600, 24
  local NOP, FREE, GAMEFN, BOX = 0x080055C1, 0x080055A5, 0x08040001, 0x08855100
  local function r16(a) return r8(a) | r8(a + 1) << 8 end
  local function s32(a) local v = r32(a); return v >= 0x80000000 and v - 0x100000000 or v end
  local function w16(a, v) w8(a, v); w8(a + 1, v >> 8) end
  local function slot(i) return POOL0 + i * 0xEC end
  local function list_reset()
    w32(H + 0x14, H + 0x14); w32(H + 0x18, H + 0x14); w16(H + 8, N); w16(H + 10, N); w32(H + 0x10, slot(0))
    for i = 0, N - 1 do
      for k = 0, 0xE8, 4 do w32(slot(i) + k, 0) end
      w32(slot(i), i < N - 1 and slot(i + 1) or 0); w8(slot(i) + 0x1C, i + 1)
    end
  end
  local function live()
    local out, prev, a = {}, H + 0x14, r32(H + 0x14)
    while a ~= H + 0x14 do
      if r32(a + 4) ~= prev or #out > N then return nil end
      out[#out + 1] = a; prev, a = a, r32(a)
    end
    if r32(H + 0x18) ~= prev or #out + r16(H + 10) ~= N then return nil end
    return out
  end
  local function drop(a)                 -- the game frees an object
    w32(r32(a + 4), r32(a))
    if r32(a) == H + 0x14 then w32(H + 0x18, r32(a + 4)) else w32(r32(a) + 4, r32(a + 4)) end
    w32(a, r32(H + 0x10)); w32(H + 0x10, a); w16(H + 10, r16(H + 10) + 1)
    w8(a + 10, 0)
  end
  local function spawn(defs, x, y)
    local a = r32(H + 0x10)
    w32(H + 0x10, r32(a)); w16(H + 10, r16(H + 10) - 1)
    local last = r32(H + 0x18)
    w32(a, H + 0x14); w32(a + 4, last); w32(last, a); w32(H + 0x18, a)
    w8(a + 8, 1); w8(a + 9, 1); w8(a + 10, 0x15); w8(a + 11, 0); w8(a + 12, 1); w32(a + 0x14, GAMEFN)
    w32(a + 0x74, defs or DEFS); w32(a + 0x7C, a + 0x54); w32(a + 0x54, x or r32(Z + 0x54)); w32(a + 0x58, y or r32(Z + 0x58))
    w32(a + 0x48, 0x2060); w16(a + 0x50, 0x100); w16(a + 0x52, 0x100); w8(a + 0xAA, 0)
    return a
  end
  local ok_list = true
  local function game(n)                 -- game frames: free what wants to be freed, then the script
    for _ = 1, n or 1 do
      for _, a in ipairs(live() or {}) do if r32(a + 0x14) == FREE then drop(a) end end
      step(1)
      ok_list = ok_list and live() ~= nil
    end
  end
  local function ours() local t = {}; for _, a in ipairs(live() or {}) do if r32(a + 0x14) == NOP then t[#t + 1] = a end end; return t end
  local function begin(id, trait)
    use(id, trait)
    list_reset()
    w32(Z + 0x54, 0x20000); w32(Z + 0x58, 0x18000); w8(Z + 10, 0x15)
    w8(DEFS, 0); w8(DEFS + 1, 0); w8(DEFS + 3, 9); w8(DEFS + 11, 0)
    w8(BOX, 0); w8(BOX + 1, 0); w8(BOX + 3, 9); w8(BOX + 11, 1)
    for b = 0, 1 do for i, v in ipairs({ 0x1000, 0xF000, 0x2000, 0x1801 }) do w16(BOX + b * 24 + 14 + i * 2, v) end end
    w8(A.READY, 1); w8(A.ZMODE + 1, 9); step(1); w8(A.ZMODE + 1, 0); game(2)
  end
  local T = Z4DD.traits

  -- odds
  local function share(id, tid)
    local sum, own = 0, 0
    for _, o in ipairs(Z4DD.trait_odds(weapon(id))) do sum = sum + o[2]; if o[1].id == tid then own = own + o[2] end end
    return math.floor(own / sum * 100 + 0.5)
  end
  for _, id in ipairs({ "0700", "060B" }) do
    check(share(id, "wave") == 15 and share(id, "gemini") == 15 and share(id, "spin") == 15 and share(id, "giant") == 5
      and share(id, "orbit") == 10 and share(id, "rapid") == 15 and share(id, "heavy") == 15 and share(id, "") == 10, id .. ": odds")
  end
  check(share("0311", "homing") == 20 and share("0311", "triple") == 20 and share("0311", "orbit") == 10 and share("0311", "") == 10
    and share("0311", "swift") == 0, "shots: odds, no Swift")
  check(share("0304", "homing") == 0 and share("0304", "triple") == 0 and share("0304", "orbit") == 10 and share("0304", "") == 50, "Lamp Burner: Homing and Triple become no trait")
  check(share("0503", "homing") == 20 and share("0503", "") == 20, "Egg Bomb: the element's share becomes no trait")
  for _, id in ipairs({ "0400", "0403" }) do
    check(share(id, "reflect") == 25 and share(id, "recoil") == 25 and share(id, "barrier") == 15 and share(id, "carpet") == 15 and share(id, "orbit") == 10 and share(id, "giant") == 5
      and share(id, "") == 5 and share(id, "heavy") == 0, "shields: odds, no Heavy")
  end
  check(share("0312", "fire") == 15 and share("0312", "ice") == 15 and share("0312", "thunder") == 15 and share("0312", "gemini") == 15
    and share("0312", "rgb") == 15 and share("0312", "giant") == 5
    and share("0312", "orbit") == 10 and share("0312", "") == 10, "Lamp: odds of its own")
  for _, w in ipairs(Z4DD.pool) do
    local sum = 0
    for _, o in ipairs(Z4DD.trait_odds(w)) do sum = sum + o[2] end
    if sum ~= 100 then check(false, w.id .. ": shares add up to " .. sum) end
  end

  -- Triple
  begin("0311", T.triple); w8(A.READY, 3)
  local a = spawn(); game(1)
  check(#live() == 1, "Triple: no copy in the shot's first frame")
  w32(a + 0x54, r32(a + 0x54) + 1000); game(1)
  check(#live() == 3, "Triple: two copies")
  local l, y0 = live(), 0x18000
  check(s32(l[2] + 0x58) == y0 - 309 and s32(l[3] + 0x58) == y0 + 309 and s32(l[2] + 0x54) == 0x20000 + 951, "Triple: 18 degrees up and down")
  check(r32(l[2] + 0x7C) == l[2] + 0x54 and r8(l[2] + 0x1C) == 2 and r32(l[2] + 0x14) == GAMEFN, "Triple: a shot of its own")
  for _ = 1, 5 do for _, o in ipairs(live()) do w32(o + 0x54, r32(o + 0x54) + 1000) end; game(1) end
  check(#live() == 3 and s32(l[3] + 0x58) == y0 + 6 * 309 and s32(l[1] + 0x58) == y0, "Triple: paths stay apart, copies make no copies")
  begin("0311", T.triple); w8(A.READY, 3); w8(A.READY + 1, 1); game(2); w8(A.READY + 1, 3); game(30)
  w8(A.READY + 1, 1); a = spawn(); game(1); w32(a + 0x54, r32(a + 0x54) + 1000); game(1)
  check(#live() == 3, "Triple: also the next shot when B is mashed (the attack state never ends)")
  begin("0311", T.triple); w8(A.READY, 1); a = spawn(); game(1); w32(a + 0x54, r32(a + 0x54) + 1000); game(3)
  check(#live() == 1, "Triple: not for objects that appear without an attack")
  begin("0311", T.triple); w8(A.READY, 3); a = spawn(nil, 0x30000); game(1); w32(a + 0x54, 0x30400); game(3)
  check(#live() == 1, "Triple: not far from Zero (parts of a bomb)")
  begin("0311", T.triple); w8(A.READY, 3); a = spawn(); for _ = 1, 18 do spawn(0x08853BAC) end
  game(1); w32(a + 0x54, r32(a + 0x54) + 1000); game(1)
  check(#live() == 19, "Triple: no copy with fewer than 6 free slots")

  -- Homing
  begin("0311", T.homing); a = spawn(); set_hp(EOBJ, 10); w8(EOBJ + 10, 5); w32(EOBJ + 0x54, 0x20000 + 20000); w32(EOBJ + 0x58, 0x18000 + 4096 - 20000)
  game(1); w32(a + 0x54, 0x20000 + 1000); game(1)
  check(s32(a + 0x58) == 0x18000 - 139 and s32(a + 0x54) == 0x20000 + 990, "Homing: turns by 8 degrees, same step")
  set_hp(EOBJ, 0); local y = s32(a + 0x58); begin("0311", T.homing); a = spawn(); game(1); w32(a + 0x54, 0x20000 + 1000); game(1)
  check(s32(a + 0x58) == 0x18000, "Homing: straight on without an enemy")

  -- Wave
  local TILE = 0x06010000
  begin("0700", T.wave); w32(0x08933E80, 0x12345678); w8(A.READY, 3); a = spawn(); game(1)
  check(#ours() == 0, "Wave: waits for the picture"); game(2); check(#ours() == 0, "Wave: the crescent waits for the arc"); game(1)
  check(r8(ours()[1] + 0x25) == 0x14 and r8(a + 0x25) ~= 0x14, "Wave: behind the arc")
  local o = ours()[1]
  check(#ours() == 1 and r8(o + 0xAB) == 5 and r8(o + 0xAA) == 1 and r8(a + 0xAA) == 0, "Wave: half damage (9 -> 5), the swing keeps its own")
  local tile = r32(o + 0x48) & 0x3FF
  check(tile == 0x30 and r32(TILE + tile * 32) == 0x12345678 and r32(o + 0x3C) == 0x088ACB0C and r16(o + 0x4E) == 9, "Wave: the crescent's picture")
  local box, row = r32(o + 0x74), r32(o + 0x48) >> 12 & 15
  check(box == o + 0xC0 and r8(box + 3) == 9 and r8(box + 11) == 0 and r16(box + 20) == 40 * 256, "Wave: a hit box as large as the crescent")
  check(row == 3 and r16(0x03002D20 + 8) == 0x7FFD and s32(o + 0x58) == 0x18000 - 7 * 256, "Wave: its own color row")
  local x = r32(o + 0x54); game(3); check(r32(o + 0x54) == x + 3 * 1280 and #ours() == 3, "Wave: 5 px per frame, one per swing, a trail behind it"); game(2)
  local tr = ours(); check(#tr == 3 and r8(tr[2] + 10) & 4 == 0 and s32(tr[2] + 0x54) == s32(o + 0x54) - 2560 and s32(tr[3] + 0x54) == s32(o + 0x54) - 5120, "Wave: the trail is 2 and 4 frames behind and hits nothing")
  x = r32(o + 0x54) - 3 * 1280
  igt_running = false; writes = {}; game(5); igt_running = true; game(1)
  check(next(writes) == nil or r32(o + 0x54) == x + 4 * 1280, "Wave: a pause stops it")
  w32(o + 0x80, EOBJ); game(2); check(#ours() == 0 and #live() == 1, "Wave: gone at the first hit")
  begin("0700", T.wave); w8(A.READY, 3); a = spawn(); w8(Z + 10, 5); game(4); o = ours()[1]; x = r32(o + 0x54); game(1)
  check(r32(o + 0x48) & 0x100000 ~= 0 and r32(o + 0x54) == x - 1280, "Wave: to the left"); game(40); check(#ours() == 0, "Wave: ends after 36 frames")
  w8(a + 0x70, 1); game(4); check(#ours() == 1, "Wave: again with the next swing")
  w8(A.ZMODE + 1, 9); game(1); w8(A.ZMODE + 1, 0); game(1); check(#ours() == 0, "dialogue ends the copies")
  begin("0700", T.wave); w8(A.READY, 3); a = spawn(); game(2); w8(A.TYPEC, 1); game(9); check(#ours() == 0, "Wave: a swap ends a crescent that is not out yet"); w8(A.TYPEC, 0); w8(A.READY, 1); drop(a); game(9)
  begin("060B", T.wave); w8(A.READY, 3); a = spawn(); w8(a + 10, 0x55); game(2); check(#ours() == 0, "Wave: rods after 3 frames"); w32(TILE, 0xABCD); game(1); local g = ours()
  check(#g == 2 and r32(g[2] + 0x48) & 0x3FF == 0x60, "Wave: rods keep their picture")
  local zt = r32(g[1] + 0x48) & 0x3FF
  check(zt == 0x30 or zt == 0x90, "Wave: Zero flies with the rod, own tiles"); check(r32(TILE + zt * 32) == 0xABCD and r8(g[1] + 10) & 5 == 1 and r8(g[1] + 0xAA) & 1 == 0, "Wave: his picture; he hits nothing")
  w32(g[2] + 0x80, EOBJ); game(2); check(#ours() == 0, "Wave: rod and Zero end at the first hit")
  begin("060B", T.wave); w8(A.READY, 3); a = spawn(); game(6); check(#ours() == 0, "Wave: a spark waits for its rod")
  o = spawn(); w8(o + 10, 0x55); game(3); check(#ours() >= 2, "Wave: and flies with it")
  -- not enough free slots for all of it: only the part that hits, as before
  begin("060B", T.wave); for _ = 1, 16 do spawn(0x08853BAC) end; w8(A.READY, 3); a = spawn(); w8(a + 10, 0x55); game(3); check(#ours() == 1, "Wave: no room for Zero")
  begin("060B", T.wave); w8(A.READY, 3); a = spawn(); w8(a + 10, 0x55); game(3)
  w8(A.TYPEC, 1); game(9); check(#ours() == 0 and #live() == 1, "a swap ends the copies"); w8(A.TYPEC, 0)

  -- rods are thrust forward, up, up or down at an angle: Wave flies that way
  for _, d in ipairs({ { 0x00, 0x10, 1280, 0 }, { 0x40, 0x10, 0, -1280 }, { 0x20, 0x10, 905, -905 }, { 0xE0, 0x10, 905, 905 }, { 0x20, 0, -905, -905 }, { 0x40, 0, 0, -1280 } }) do
    begin("0604", T.wave); w8(A.READY, 3); a = spawn(); w8(a + 0x24, d[1]); w8(a + 10, 0x45 | d[2])
    local tip = spawn(); w8(tip + 0x24, 0x52); w8(tip + 10, 5)        -- its spark has no direction of its own
    if d[1] == 0x20 then w8(a + 10, r8(a + 10) & ~4 | 0x40); w32(a + 0x74, 0) end     -- (some rods: the first part hits nothing)
    if d[1] == 0x20 then local e = spawn(); w8(e + 10, 5) end
    game(3); local g = ours(); check(#g == (d[1] == 0x20 and 4 or 3), "Wave: Zero, rod and spark (" .. #g .. ")")
    local x, y = {}, {}; for i, c in ipairs(g) do x[i], y[i] = s32(c + 0x54), s32(c + 0x58) end
    game(2); for i, c in ipairs(g) do
      check(math.abs(s32(c + 0x54) - x[i] - 2 * d[3]) < 4 and math.abs(s32(c + 0x58) - y[i] - 2 * d[4]) < 4, string.format("Wave: rod at angle %02X, part %d", d[1], i))
    end
  end
  begin("0700", T.wave); w8(A.READY, 3); a = spawn(); w8(a + 0x24, 0x40); game(4); o = ours()[1]; x = r32(o + 0x54); game(1)
  check(math.abs(r32(o + 0x54) - x) == 1280, "Wave: blades always forward")

  -- the slot gets its old values back
  begin("060B", T.wave); w8(A.READY, 3); w8(slot(1) + 0xAB, 0x77); a = spawn(); w8(a + 10, 0x55); game(3); o = ours()[1]; check(o == slot(1), "the first free slot is taken")
  Z4DD.stop(); check(r32(o + 0x14) == FREE and r8(o + 0xAB) == 0x77, "script stop: copies freed, old values back")

  -- a savestate with a copy in it
  begin("0311", T.heavy); a = spawn(); w32(a + 0x14, NOP); w32(A.IGT, r32(A.IGT) + 500); game(3)
  check(#live() == 0, "a copy from a savestate is freed")

  -- a list that looks wrong
  begin("0700", T.wave); w8(A.READY, 3); a = spawn(); w32(a + 4, 0); step(5)
  check(r16(H + 10) == N - 1, "wrong list: no copies")
  w32(a + 4, H + 0x14); w8(A.READY, 1); game(1); w8(A.READY, 3); game(5)
  check(#ours() >= 1, "a list that was wrong for a moment: the traits work again at once")
  begin("0700", T.wave); for _ = 1, 17 do spawn(0x08853BAC) end; w8(A.READY, 3); a = spawn(); game(4)
  check(#ours() == 1, "18 of the 24 slots in use: the traits still work")

  -- the slots keep old hit data: the gun in Zero's hand can look like an attack
  begin("0311", T.triple); w8(A.READY, 3); a = spawn(); w8(a + 9, 3); game(1); w32(a + 0x54, r32(a + 0x54) + 1000); game(2)
  check(#live() == 1, "Triple: never the gun in Zero's hand")
  begin("0311", T.homing); a = spawn(); w8(a + 9, 3); set_hp(EOBJ, 10); w8(EOBJ + 10, 5); w32(EOBJ + 0x54, 0x20000 + 20000); w32(EOBJ + 0x58, 0x18000 - 20000)
  game(1); w32(a + 0x54, 0x20000 + 1000); game(1); check(s32(a + 0x58) == 0x18000, "Homing: never the gun in Zero's hand"); set_hp(EOBJ, 0)

  -- a bomb thrown before is still there when a blade is swung
  for _, t in ipairs({ T.spin, T.wave }) do
    begin("0702", t); o = spawn(); w8(o + 9, 0x0F); game(3); w8(A.READY, 3); a = spawn(); w8(a + 9, 0x15); game(t == T.wave and 4 or 2)
    check(#ours() == 1 and r8(ours()[1] + 9) == 0x15, t.id .. ": the blade, not an old bomb")
  end
  begin("0702", T.giant); o = spawn(BOX); w8(o + 9, 0x0F); w8(A.READY, 3); a = spawn(BOX); w8(a + 9, 0x15); game(2)
  check(r16(o + 0x50) == 0x100 and r16(a + 0x50) == 0x180, "giant: the blade, not an old bomb")
  begin("0702", T.gemini); o = spawn(); w8(o + 9, 0x0F); game(30); check(#ours() == 0, "gemini: not for an old bomb")
  begin("0702", T.heavy2); S.pair[2], S.traits[2] = weapon("0506"), Z4DD.normal; w8(A.TYPEC, 1); game(9)
  o = spawn(); w8(o + 9, 0x23); game(2); w8(A.TYPEC, 0); game(9)
  check(S.slot == 1 and r8(o + 0xAA) & 1 == 0, "an old bomb keeps its own trait")

  -- Lamp with an element
  begin("0312", T.ice2); w8(BOX + 3, 0xFF); a = spawn(BOX); w8(A.READY, 3)
  for i = 1, 6 do w8(a + 10, 0x14 | i & 1); game(1) end
  check(r8(a + 0xAB) == 1 and r8(a + 0xAC) == 3 and r8(a + 0xAA) == 3, "Lamp with Ice: the light does 1 damage and freezes")
  check(Z4DD.shown_power(weapon("0312"), T.ice2) == "1", "Lamp with Ice: power 1 on the card")
  S.traits[1] = Z4DD.normal; w8(a + 10, 0x14); game(1); w8(a + 10, 0x15); game(1)
  check(r8(a + 0xAA) == 0 and r8(a + 0xAB) == 0xFF, "Lamp without a trait: no damage again")

  -- Spin
  begin("0700", T.spin); w8(A.READY, 3); a = spawn(); game(2); o = ours()[1]; game(6)
  check(r8(o + 10) & 0x40 == 0x40 and r32(o + 0x38) == 0x08000409 and r8(o + 0xAB) == 5, "Spin: drawn turned, half damage")
  w32(Z + 0x54, 0x28000); game(8)          -- halfway round, Zero has moved
  check(math.abs(s32(o + 0x54) - 0x28000) < 2 and math.abs(s32(o + 0x58) - (0x18000 - 36 * 256)) < 2 and r8(o + 0x24) == 0x80, "Spin: above Zero after half a turn")
  game(17); check(#ours() == 0, "Spin: one turn")
  local seen = {}                          -- the game mirrors the angle itself: the same angle, x on the other side
  for i, flags in ipairs({ 0x15, 0x05 }) do
    begin("0700", T.spin); w8(A.READY, 3); a = spawn(); w8(a + 10, flags); game(2); o = ours()[1]; game(6)
    seen[i] = { r8(o + 0x24), s32(o + 0x54) - s32(Z + 0x54), s32(o + 0x58) }
  end
  check(seen[1][1] == seen[2][1] and seen[1][1] > 0x80 and seen[1][2] < -2560 and math.abs(seen[1][2] + seen[2][2]) < 2 and seen[1][3] == seen[2][3],
    "Spin: to the left the mirror image of to the right")

  -- a boss hit by a copy: the swing itself must still hit
  local BO = 0x0203A440
  local function boss_hit(x) w32(x + 0x80, EOBJ + 0x74); w32(x + 0x8C, 4);   -- (the last thing it touched may be another one)
    w8(BO + 0x94, 90); w8(BO + 0x96, 9) end
  for _, t in ipairs({ T.spin, T.wave, T.gemini }) do
    begin("0700", t); w8(BO + 0x94, 0); w8(A.READY, 3); a = spawn(); game(t.gemini and 26 or 8)
    o = ours()[t.wave and 1 or #ours()]; boss_hit(o); game(1)
    check(r8(BO + 0x94) == 0 and r8(BO + 0x96) == 0, t.id .. ": its hit does not protect the boss")
    if not t.wave then
      check(r8(o + 10) & 4 == 0, t.id .. ": the copy hits nothing for now"); game(3)
      check(r8(o + 10) & 4 == 0 and r8(a + 10) & 4 == 4, t.id .. ": only the copy")
    end
    boss_hit(a); game(1); check(r8(BO + 0x94) > 0, t.id .. ": the swing's own hit does"); w32(a + 0x8C, 0)
    w8(BO + 0x94, 59); game(2); check(r8(BO + 0x94) == 59, t.id .. ": and goes on")
    w8(BO + 0x94, 0); w8(A.READY, 1); drop(a); game(70); w8(A.READY, 3); a = spawn(); game(t.gemini and 26 or 8)
    o = ours()[t.wave and 1 or #ours()]; check(o and r8(o + 10) & 4 == 4, t.id .. ": copies hit again later"); drop(a); game(40)
  end

  -- Gemini
  begin("0700", T.gemini); w32(0x03002D24, 0x3333); w32(TILE, 0xABCD); w32(TILE + 0x60 * 32, 0x5555); w32(Z + 0x48, 0x0400); w8(A.READY, 3)
  a = spawn(); game(1); w32(TILE, 0); w32(TILE + 0x60 * 32, 0); w32(Z + 0x54, 0x30000); game(23)
  check(#ours() == 0, "Gemini: nothing before 24 frames"); game(1)
  local g = ours()
  check(#g == 2, "Gemini: a second Zero and the blade")
  check(s32(g[1] + 0x54) == 0x20000 and r8(g[1] + 10) & 4 == 0 and r32(g[1] + 0x48) & 0xF3FF == 0xC090 and r32(TILE + 0x90 * 32) == 0xABCD, "Gemini: body in the recorded place and picture")
  check(r32(g[2] + 0x48) & 0xF3FF == 0x3030 and r32(0x03002D24) ~= 0x3333 and r32(TILE + 0x30 * 32) == 0x5555 and r8(g[2] + 0xAB) == 5 and r8(g[2] + 0x25) == 0x18, "Gemini: blade in red, half damage, behind Zero")
  drop(a); game(26); check(#ours() == 0 and #live() == 0, "Gemini: gone with the end of the swing"); game(3); check(r32(0x03002D24) == 0x3333, "Gemini: the row's old colors come back")
  begin("0312", T.gemini); a = spawn(BOX); w8(BOX + 3, 0xFF); game(25); g = ours()
  check(#g == 2 and r8(g[2] + 0xAA) == 0 and r32(g[1] + 0x48) & 0x3FF == 0x90, "Lamp with Gemini: still no damage, clear of the Lamp's picture")

  -- Giant
  begin("060B", T.giant); w8(A.READY, 3); a = spawn(BOX); game(1)
  local b = r32(a + 0x74)
  check(r16(a + 0x50) == 0x180 and r32(a + 0x38) == 0x08002E69 and r8(a + 10) & 0x40 ~= 0, "Giant: drawn 1.5 times as large")
  check(b >> 24 == 2 and r8(b + 3) == 18 and r16(b + 16) == 0x1800 and r16(b + 18) == 0xE800 and r16(b + 24 + 22) == 0x2401, "Giant: every hit box 1.5 times as large, twice the damage")
  check(r8(a + 0xAB) == 18 and r8(a + 0xAA) & 1 == 1 and Z4DD.shown_power(weapon("060B"), T.giant) == "20", "Giant: twice the damage, also on the card")
  game(2); check(r32(a + 0x74) == b and #ours() == 1, "Giant: stays")
  w8(a + 12, 2); game(2); check(r16(a + 0x50) == 0x100 and r32(a + 0x74) == BOX and #ours() == 0, "Giant: the slot is as before afterwards")
  -- the game puts a new object (here: the held lamp) into the slot between two looks of the script
  begin("060B", T.giant); w8(A.READY, 3); a = spawn(BOX); game(2)
  w8(a + 9, 3); w32(a + 0x74, 0x08853BAC); w32(a + 0x38, 0x1111); w32(a + 0x44, 0x2222); w16(a + 0x50, 0x100); w8(a + 10, 0x15); game(2)
  check(r32(a + 0x38) == 0x1111 and r32(a + 0x44) == 0x2222 and r16(a + 0x50) == 0x100 and r32(a + 0x74) == 0x08853BAC and #ours() == 0,
    "Giant: not for a new object in the same slot")
  begin("0312", T.giant2); a = spawn(BOX); w8(a + 9, 3); w8(A.READY, 3); game(2)   -- in its first frame: still the last weapon's data
  check(r16(a + 0x50) == 0x100 and #ours() == 0, "Lamp with Giant: never the lamp itself")
  begin("0700", T.giant); w8(A.READY, 3); a = spawn(BOX); w8(a + 0x24, 7); game(1)
  check(r32(a + 0x74) == BOX and r8(a + 0x24) == 0 and #ours() == 2, "Giant: blades keep their data, a second object hits")
  g = ours()[2]; check(r8(g + 10) & 5 == 4 and r32(g + 0x74) >> 24 == 2, "Giant: ...which is not seen")
  check(r8(r32(g + 0x74) + 3) == 18 and (r8(g + 0xAA) & 1 == 0 or r8(g + 0xAB) == 18), "Giant: ...and hits twice as hard")
  drop(a); game(2); check(#live() == 0, "Giant: all gone")

  begin("0312", T.giant2); w8(BOX + 3, 0xFF); a = spawn(BOX); w8(a + 9, 0x2F); w32(a + 0x3C, 0x08856000); w8(A.READY, 3)
  w32(0x08856000, 0x00010004); w32(0x08856004, 0x00C82800); w32(TILE + 0x60 * 32, 0x11112222); game(1); g = ours()
  local shown = g[2]
  check(#g == 2 and r16(shown + 0x50) == 0x200 and r32(a + 0x44) & 0x300 == 0x200, "Lamp with Giant: a copy twice as large, the light itself hidden")
  local list = r32(shown + 0x3C)
  check(list >> 24 == 2 and r32(list) == 0x00010004 and r32(list + 4) == 0x00C82030 and r32(TILE + (0x90 + 12) * 32 + 28) == 0x11112222, "Lamp with Giant: mirrored picture instead of a mirrored part")
  drop(a); game(2); check(#live() == 0, "Lamp with Giant: all gone")

  -- Orbit
  local function thrown() local t = spawn(); w8(t + 9, 10); w32(t + 0x14, 0x08040D55); return t end
  begin("0403", T.heavy2); a = thrown(); game(3); check(r32(a + 0x14) == 0x08040D55, "no Orbit without the trait")
  begin("0403", T.orbit); a = thrown(); w8(A.WTYPE, 0); game(10)
  check(r32(a + 0x14) == NOP and math.abs(s32(a + 0x54) - 0x20000) < 9 and math.abs(s32(a + 0x58) - (0x18000 + 14 * 256)) < 9, "Orbit: a quarter round after 10 frames")
  local second = thrown(); game(1); check(r32(second + 0x14) == 0x08040D55, "Orbit: one at a time"); drop(second)
  game(60); check(r32(a + 0x14) == NOP and holding(S.pair[1]), "Orbit goes on when the weapon is back")
  game(10); check(r32(a + 0x14) == 0x08040D9D and r8(a + 12) == 2, "Orbit: disappears after two rounds")

  -- Barrier: the shield is the second weapon and floats while Zero uses the first
  begin("0311", Z4DD.normal); w32(0x08959BFC + 4, 0x1234); w16(0x07000004, 0x3000); w32(0x03002CE0, 0x1111); w32(0x03002CE4, 0x1112); w32(0x03002DA4, 0x7777); S.pair[2] = weapon("0403"); S.traits[2] = T.barrier; game(1); a = live()[1]
  check(#live() == 1 and r32(a + 0x14) ~= NOP and r32(a + 0x14) >> 24 == 8 and r8(a + 9) == 2, "Barrier: the game starts a shield")
  game(1); game(2); check(#ours() == 1 and r32(a + 0x54) == 0x20000 + 17 * 256 and r8(a + 10) == 0x1F and r32(a + 0xB4) == Z, "Barrier: floats in front of Zero")
  check(holding(S.pair[1]), "Barrier: Zero holds the other weapon")
  check(r32(a + 0x48) >> 12 & 15 == 1, "Barrier: drawn with its own color row")
  check(r32(0x03002CE4) == 0x1234, "Barrier: own colors in a row that is not on the screen")
  w32(0x03002CE4, 0x4321); game(1); check(r8(a + 0x22) == 7 and r32(0x03002DA4) == 0x1234, "Barrier: next row when the game takes this one"); game(3)
  check(r32(0x03002CE4) == 0x4321 and r32(0x03002CE0) == 0x1111, "Barrier: the game's new colors stay, its other ones come back")
  w8(Z + 10, 5); w32(Z + 0x54, 0x28000); game(1); check(r32(a + 0x54) == 0x28000 - 17 * 256 and r8(a + 10) == 0x0F, "Barrier: follows him and turns")
  w8(A.TYPEC, 1); game(20); check(holding(S.pair[1]) and S.slot == 1 and #ours() == 1, "Barrier: R does not switch to the shield")
  w8(A.WTYPE, 0); game(5); check(#ours() == 1, "Barrier: stays when the other weapon is thrown away")
  do local keep = { S.pair[2], S.traits[2] }; S.pair[2], S.traits[2] = weapon("0506"), Z4DD.normal; S.rolls = S.rolls + 1; game(1); check(r32(0x03002DA4) == 0x1234, "Barrier: its colors stay while the game still draws it"); game(3)
    check(r32(0x03002DA4) == 0x7777, "Barrier: the row's old colors come back when the shield is gone")
    S.pair[2], S.traits[2] = keep[1], keep[2]; S.rolls = S.rolls + 1; game(6); a = ours()[1] end
  -- hit: 04 with 00 or 01 after it; dying: 04 with 02
  w8(A.TYPEC, 0); S.traits[1] = T.homing; Z4DD.settings.TRAIT_COLOR = true; game(5); set_pal(1, 0x1234); step(1)
  local mine = pal(1)
  w8(A.ZMODE + 1, 4); w8(A.ZMODE + 2, 0); game(1); w8(A.ZMODE + 2, 1); game(5)
  check(#ours() == 1 and mine ~= 0x1234 and pal(1) == mine, "Zero is hit: the copies and the trait's color stay")
  writes = {}; w8(A.WTYPE, 0); game(10); check(r8(A.WTYPE) == 0, "Zero is hit: no weapon written")
  w8(A.ZMODE + 2, 2); game(1); check(#ours() == 0 and pal(1) == 0x1234, "Zero dies: the copies end")
  w8(A.ZMODE + 1, 0); w8(A.ZMODE + 2, 0); Z4DD.settings.TRAIT_COLOR = false; game(3)
  local order, both = true, 0
  for _ = 1, 400 do
    S.pair = { weapon("0403"), weapon("0311") }; Z4DD.draw_traits()
    if S.traits[2].barrier then both = both + 1; order = order and S.pair[2].id == "0403" end
    order = order and not S.traits[1].barrier
  end
  local g2 = 0
  for _ = 1, 400 do S.pair = { weapon("0403"), weapon("0700") }; Z4DD.draw_traits(); if S.traits[2].barrier and S.traits[1].gemini then g2 = g2 + 1 end end
  check(g2 == 0, "Barrier: no blade with Gemini beside it")
  check(order and both > 200 and both < 280, "Barrier: the shield is always the second weapon")

  -- Recoil: an unseen object at the shield hits, and what it hits is pushed away
  local EN, BODYOFF = 0x03004B80 + 2 * 0xC4, 0x74
  local function shield_with(t)
    begin("0311", Z4DD.normal); S.pair[2] = weapon("0400"); S.traits[2] = t; game(5)
    local s, h = nil, nil
    for _, o in ipairs(ours()) do if r8(o + 9) == 2 then s = o else h = o end end
    return s, h
  end
  -- Carpet
  local SH, SP = 0x0202FF10, 0x02038FD0
  local function solid(i) return SP + i * 0xC4 end
  local function solid_reset()
    w32(SH + 0x14, SH + 0x14); w32(SH + 0x18, SH + 0x14); w16(SH + 8, 22); w16(SH + 10, 22); w32(SH + 0x10, solid(0))
    for i = 0, 21 do
      for k = 0, 0xC0, 4 do w32(solid(i) + k, 0) end
      w32(solid(i), i < 21 and solid(i + 1) or 0); w8(solid(i) + 0x1C, 60 + i); w8(solid(i) + 8, 6); w8(solid(i) + 0x40, 0x55)
    end
  end
  local function floor_of() local a = r32(SH + 0x14); return a ~= SH + 0x14 and r32(a + 0x14) == NOP and a or nil end
  local function press() w8(A.TYPEC, 1 - r8(A.TYPEC)); game(1) end
  local function carpet_begin()
    w8(A.TYPEC, 0)
    begin("0311", Z4DD.normal); S.pair[2] = weapon("0401"); S.traits[2] = T.carpet; w8(Z + 10, 0x15); solid_reset(); game(5)
    return ours()[1]
  end
  local cs = carpet_begin()
  local x0, y0c = s32(Z + 0x54), s32(Z + 0x58)
  local draw = r32(cs + 0x38)
  check(not floor_of() and s32(cs + 0x54) == x0 + 17 * 256, "Carpet: floats like Barrier at first")
  press(); local fl = floor_of()
  check(fl and r8(fl + 11) == 8 and r8(fl + 10) == 0 and s32(fl + 0x54) == x0 + 30 * 256 and s32(fl + 0x58) == y0c - 14 * 256, "Carpet: R puts a floor in front of Zero")
  check(s32(cs + 0x54) == x0 + 30 * 256 and r8(cs + 0x24) == 64 and S.slot == 1, "Carpet: the shield lies there, no switch")
  game(20); check(s32(fl + 0x54) == x0 + 30 * 256, "Carpet: waits")
  w32(Z + 0x54, s32(fl + 0x54)); w32(Z + 0x58, s32(fl + 0x58))
  local function ride(n) for _ = 1, n do local b = s32(fl + 0x54); game(1); w32(Z + 0x54, s32(Z + 0x54) + s32(fl + 0x54) - b) end end
  local x1 = s32(fl + 0x54); ride(60); check(s32(fl + 0x54) - x1 > 100 * 256 and s32(cs + 0x54) == s32(fl + 0x54), "Carpet: flies with Zero on it")
  ride(530); check(floor_of() == fl, "Carpet: still flies after 9 seconds"); ride(20); check(not floor_of() and r32(fl + 0x14) == FREE and r8(fl + 11) == 0 and r8(fl + 0x40) == 0x55, "Carpet: ends after 10 seconds, the slot is given back")
  check(r32(cs + 0x38) == draw and s32(cs + 0x54) == s32(Z + 0x54) + 17 * 256, "Carpet: floats again")
  carpet_begin(); press(); fl = floor_of(); w32(A.GMODE, 0x00000500); game(1); w32(A.GMODE, 0x00010101); game(2); igt_running = false; game(30); igt_running = true
  w32(A.GMODE, 0x01000600); game(2); w32(A.GMODE, 0x00000400); game(8)
  check(floor_of() == fl and ours()[1] and r8(ours()[1] + 0x24) == 64 and s32(ours()[1] + 0x54) == s32(fl + 0x54) and #ours() == 1, "Carpet: still there after a pause")
  local before = r32(ours()[1] + 0x38); press(); check(not floor_of() and before == 0x08002E69 and r32(ours()[1] + 0x38) ~= before, "Carpet: and floats again as usual")
  carpet_begin(); press(); fl = floor_of(); w32(Z + 0x54, s32(fl + 0x54)); w32(Z + 0x58, s32(fl + 0x58)); ride(60); w8(A.ZMODE + 1, 1); game(50); w8(A.ZMODE + 1, 0)
  w32(Z + 0x54, s32(fl + 0x54)); ride(60); check(floor_of() == fl, "Carpet: a jump on it does not end the flight")
  w8(A.ZMODE + 1, 1); game(85); check(floor_of() == fl, "Carpet: flies on for a moment without Zero"); game(10); check(not floor_of(), "Carpet: gone 1.5 seconds after he left it"); w8(A.ZMODE + 1, 0)
  -- shadows and dust
  local FH, FP = 0x0202FEE8, 0x03005950
  local function effects(free)
    w32(FH + 0x14, FH + 0x14); w32(FH + 0x18, FH + 0x14); w16(FH + 8, 64); w16(FH + 10, free); w32(FH + 0x10, FP)
    for i = 0, 63 do for k = 0, 0x80, 4 do w32(FP + i * 0x84 + k, 0) end; w32(FP + i * 0x84, i < 63 and FP + (i + 1) * 0x84 or 0); w8(FP + i * 0x84 + 0x1C, 100 + i) end
  end
  local function start_ride(free) carpet_begin(); effects(free); if free == 63 then w32(FH + 0x10, FP + 2) end; press(); fl = floor_of(); w32(Z + 0x54, s32(fl + 0x54)); w32(Z + 0x58, s32(fl + 0x58)) end
  local function dusts() local n, a = 0, r32(FH + 0x14); while a ~= FH + 0x14 and n < 70 do n = n + 1; a = r32(a) end; return n end
  start_ride(64); ride(10); check(#ours() == 1 and dusts() == 0, "Carpet: no shadows or dust while slow")
  ride(40); check(#ours() == 5, "Carpet: three shadows and what hits"); local shown = 0
  for _, a in ipairs(ours()) do if r8(a + 0x22) == 12 then shown = shown + 1; check(r8(a + 10) & 4 == 0 and s32(a + 0x54) < s32(fl + 0x54), "Carpet: a shadow is behind and touches nothing") end end
  check(shown == 3, "Carpet: shadows are red")
  local d = r32(FH + 0x14); check(dusts() >= 5 and r32(d + 0x14) == 0x080D1DD1 and r8(d + 0x1C) >= 100 and r32(d + 4) == FH + 0x14 and r16(FH + 10) == 64 - dusts(), "Carpet: dust, the effect list is right")
  press(); game(1); check(#ours() == 1 and not floor_of(), "Carpet: shadows end with it")
  -- it hurts what it flies into
  local function hitter() for _, a in ipairs(ours()) do if r32(a + 0x74) == a + 0xC0 then return a end end end
  start_ride(64); ride(10); check(not hitter(), "Carpet: hits nothing while slow"); ride(30); local h = hitter()
  check(h and r8(r32(h + 0x74) + 3) == T.carpet.ram and r8(h + 10) == 4 and s32(h + 0x54) == s32(fl + 0x54) + 6 * 256 and s32(h + 0x58) == s32(fl + 0x58), "Carpet: an unseen object that hits, a little ahead")
  w32(h + 0x80, 0x03004B80 + 0x74); ride(1); check(not hitter() and r32(h + 0x14) == FREE, "Carpet: one hit")
  ride(28); check(not hitter(), "Carpet: then none for 30 frames"); ride(2); h = hitter(); check(h, "Carpet: and again")
  w8(A.BOSS_INV, 0); game(1); w8(h + 0x8C, 4); w8(A.BOSS_INV, 60); ride(1); check(r8(A.BOSS_INV) == 0, "Carpet: its hit does not protect a boss from Zero's weapon"); w8(h + 0x8C, 0)
  ride(1); press(); game(1); check(not hitter() and #ours() == 1, "Carpet: what hits ends with it")
  start_ride(64); T.carpet.ram, h = nil, T.carpet.ram; ride(40); check(#ours() == 4 and not hitter(), "Carpet: no damage without ram"); T.carpet.ram = h
  check(Z4DD.shown_power(weapon("0401"), T.carpet) == tostring(h), "Carpet: the overlay shows its damage")
  start_ride(20); ride(50); check(dusts() == 0, "Carpet: no dust when the game needs its effects")
  start_ride(63); ride(50); check(dusts() == 0, "Carpet: no dust when the list looks wrong")

  -- up, down, momentum: a stage 60 blocks wide; block 1 is solid
  local KIND, TILE = 0x08700000, 0x02001290
  local function stage_reset() w16(TILE, 60); w32(0x02000C68, KIND); w16(KIND, 0); w16(KIND + 2, 1); w16(KIND + 4, 0x8001); for i = 0, 60 * 60 do w16(TILE + 4 + 2 * i, 0) end; w32(0x02000C7C, 0x18000) end
  local function row(ty, v) for i = 0, 59 do w16(TILE + 4 + 2 * (60 * ty + i), v) end end
  local function fly() carpet_begin(); stage_reset(); w32(Z + 0x58, 0x18000); press(); fl = floor_of(); w32(Z + 0x54, s32(fl + 0x54)); w32(Z + 0x58, s32(fl + 0x58)); ride(40) end
  local function hold(keys, n) w16(0x0202E914, keys); for _ = 1, n do local b = s32(fl + 0x58); ride(1); w32(Z + 0x58, s32(Z + 0x58) + s32(fl + 0x58) - b) end; w16(0x0202E914, 0) end
  fly(); local fy = s32(fl + 0x58); hold(0x40, 10); check(s32(fl + 0x58) == fy - 10 * 256, "Carpet: up, 1 pixel per frame")
  hold(0x80, 4); check(s32(fl + 0x58) == fy - 6 * 256, "Carpet: down"); hold(0xC0, 4); check(s32(fl + 0x58) == fy - 6 * 256, "Carpet: both buttons, nothing")
  fly(); row(20, 1); hold(0x40, 60); check(s32(Z + 0x58) - 30 * 256 > 21 * 4096 and s32(fl + 0x58) < fy, "Carpet: stops below a ceiling")
  fly(); w16(KIND + 4, 0x000F); row(20, 2); row(25, 2); w32(0x02000C7C, 0x16000); hold(0x40, 40); check(s32(fl + 0x58) == fy - 40 * 256, "Carpet: a bar to hang from is no ceiling")
  fly(); w16(KIND + 4, 0x000F); row(24, 2); hold(0x80, 30); check(s32(fl + 0x58) == fy + 30 * 256, "Carpet: and no floor")
  carpet_begin(); stage_reset(); w32(Z + 0x54, s32(Z + 0x54) + 0x3C000000); w32(Z + 0x58, 0x18000); press(); fl = floor_of(); w32(Z + 0x54, s32(fl + 0x54)); w32(Z + 0x58, s32(fl + 0x58)); ride(40); fy = s32(fl + 0x58)
  hold(0x40, 10); check(s32(fl + 0x58) == fy - 10 * 256, "Carpet: climbs in the truck stage (x + 0x3C0000)"); row(19, 1); hold(0x40, 30); check(s32(fl + 0x58) > fy - 20 * 256, "Carpet: and sees its ceilings")
  fly(); row(24, 2); hold(0x80, 60); check(s32(Z + 0x58) < 24 * 4096 and s32(Z + 0x58) >= 24 * 4096 - 4 * 256, "Carpet: stops above a floor")
  fly(); w32(0x02000C7C, s32(Z + 0x58) + 40 * 256); hold(0x40, 60); check(s32(Z + 0x58) - 34 * 256 <= r32(0x02000C7C) - 80 * 256 and s32(Z + 0x58) - 30 * 256 >= r32(0x02000C7C) - 80 * 256, "Carpet: stops at the top of the screen")
  fly(); w32(0x02000C68, 0); fy = s32(fl + 0x58); hold(0x40, 10); check(s32(fl + 0x58) == fy, "Carpet: no climbing when the stage can't be read")
  fly(); w8(A.ZMODE + 1, 1); local gap = s32(fl + 0x54) - s32(Z + 0x54); game(30); check(math.abs(s32(fl + 0x54) - s32(Z + 0x54) - gap) <= 4 * 256, "Carpet: Zero keeps its speed in a jump")
  local zx0 = s32(Z + 0x54); w32(Z + 0x54, zx0 - 256); game(1); check(s32(Z + 0x54) == zx0 - 256, "Carpet: not when he holds back")
  for ty = 0, 59 do w16(TILE + 4 + 2 * (60 * ty + (s32(Z + 0x54) >> 12) + 1), 1) end
  game(20); check((s32(Z + 0x54) + 10 * 256) >> 12 <= (zx0 - 256 >> 12) + 1 and s32(Z + 0x54) - zx0 < 16 * 256, "Carpet: stops at a wall in a jump"); w8(A.ZMODE + 1, 0); stage_reset(); w16(TILE, 0)
  carpet_begin(); press(); fl = floor_of(); w32(Z + 0x54, s32(fl + 0x54) - 23 * 256); w32(Z + 0x58, s32(fl + 0x58)); local ex = s32(fl + 0x54); game(10); check(s32(fl + 0x54) ~= ex, "Carpet: flies with Zero on its very edge")
  carpet_begin(); press(); press(); check(not floor_of(), "Carpet: R again takes it back")
  carpet_begin(); w8(A.ZMODE + 1, 1); press(); fl = floor_of(); check(fl and s32(fl + 0x58) == s32(Z + 0x58) + 16 * 256, "Carpet: in the air under Zero")
  game(100); check(not floor_of(), "Carpet: gone when nobody gets on")
  solid_reset(); press(); check(not floor_of(), "Carpet: one for each jump")
  w8(A.ZMODE + 1, 0); game(1); press(); check(floor_of(), "Carpet: again after the ground")
  fl = floor_of(); w32(Z + 0x54, s32(fl + 0x54)); w32(Z + 0x58, s32(fl + 0x58)); game(30); local x2 = s32(fl + 0x54); game(5)
  check(s32(fl + 0x54) == x2, "Carpet: stops when Zero is at a wall")
  local seen = {}; for _ = 1, 16 do game(1); seen[r8(ours()[1] + 10)] = true end
  check(seen[0x5E] and seen[0x5F], "Carpet: blinks there"); game(12); check(floor_of(), "Carpet: stays a moment at the wall")
  game(20); check(not floor_of(), "Carpet: gone after 1 second at the wall")
  w32(Z + 0x58, 0x18000); game(2); solid_reset(); press(); fl = floor_of()
  w8(A.ZMODE + 1, 9); game(1); w8(A.ZMODE + 1, 0); check(r32(fl + 0x14) == FREE, "Carpet: dialogue ends it")
  carpet_begin(); press(); fl = floor_of(); w32(A.IGT, r32(A.IGT) + 500); game(3); check(r32(fl + 0x14) == FREE, "Carpet: a floor from a savestate is freed")
  carpet_begin(); press(); fl = floor_of(); w32(fl + 4, 0); game(3); check(r8(fl + 9) == 0xFF, "Carpet: a wrong list is left alone")
  carpet_begin(); press(); fl = floor_of(); S.traits[2] = T.barrier; S.rolls = S.rolls + 1; game(2); check(r32(fl + 0x14) == FREE, "Carpet: a new draw ends it")
  solid_reset(); w8(A.TYPEC, 0)

  -- Card Key: the shuffle
  local function thrust()                          -- the game's thrust: 4 frames out, then its timer runs to 5; Zero's arm follows
    local c, n = spawn(BOX), 0
    w8(c + 9, 0x30); w32(c + 0x3C, 0x088AED78); w8(c + 0x0C, 1); w8(c + 0x0D, 0); w8(c + 0x12, 0); w8(A.READY, 3); w16(Z + 0x70, 0x0502); w16(Z + 0x72, 2)
    return function()                              -- one frame; false when it is over
      n = n + 1
      local t = r8(c + 0x12) + 1; w8(c + 0x12, t); w16(Z + 0x72, math.max(1, r16(Z + 0x72) - 1))
      if r8(c + 0x0D) == 0 and t == 5 then w8(c + 0x0D, 1); w8(c + 0x12, 0); t = 0 end
      if r8(c + 0x0D) == 1 and t == 5 then drop(c); w8(A.READY, 1); game(1); return false, n end
      game(1); return true, n
    end, c
  end
  local function things() local t, e = {}, r32(FH + 0x14); while e ~= FH + 0x14 and #t < 70 do t[#t + 1] = e; e = r32(e) end; return t end
  local function card_begin(trait, other, t2) begin("0608", trait or Z4DD.normal); effects(64); w32(0x8948140, 0x13572468); w32(0x8948740, 0x0BCD1234); S.pair[2] = weapon(other or "0311"); S.traits[2] = t2 or Z4DD.normal; S.shuffles = 0; for row = 0, 15 do if row ~= 2 then w32(0x03002CC0 + row * 32, 0x1000 + row) end end; game(1) end
  local function rows_right() for row = 0, 15 do if row ~= 2 and r32(0x03002CC0 + row * 32) ~= 0x1000 + row then return false end end; return true end
  Z4DD.shuffle_pick = function() return weapon("0505") end
  card_begin(); local frame, c = thrust(); w8(c + 10, 0x15)
  for _ = 1, 8 do frame() end
  check(S.shuffles == 0 and S.pair[2].id == "0311" and r8(c + 10) & 1 == 1 and #things() == 0, "Card Key: first the card")
  frame(); local e = things()
  check(S.shuffles == 1 and S.pair[2].id == "0505" and S.pair[1].id == "0608" and S.slot == 1, "Card Key: a new weapon in the other slot, the card stays")
  check(#e == 2 and r32(e[1] + 0x3C) == 0x08C1C3E0 and r16(e[1] + 0x4E) == 5 and r8(e[1] + 10) & 1 == 1 and r8(c + 10) & 1 == 0, "Card Key: the card explodes")
  check(r32(e[2] + 0x3C) == 0x088ADEE4 and r16(e[2] + 0x4E) == 0x46 and r8(e[2] + 10) & 1 == 0, "Card Key: the weapon is not to be seen yet")
  local at = (r32(e[2] + 0x48) & 0x3FF) + 0; local color = r32(e[2] + 0x48) >> 12 & 15
  check(at >= 0x90 and at + 16 <= 0xB8 and r32(0x06010000 + at * 32) == 0x13572468 and r32(0x03002D00 + (color - 2) * 32) == 0x0BCD1234, "Card Key: the weapon's picture and colors")
  for _ = 1, 4 do frame() end
  check(r8(e[2] + 10) & 1 == 1 and s32(e[2] + 0x54) > s32(Z + 0x54), "Card Key: after 5 frames the weapon is in his hand")
  local on, n = true, 0; while on and n < 40 do on, n = frame() end
  check(n == 18, "Card Key: the arm stays out 8 frames longer (" .. n .. ")")
  check(r32(e[1] + 0x14) == FREE, "Card Key: the explosion is over"); game(3)
  check(r32(e[2] + 0x14) == NOP and s32(e[2] + 0x54) < s32(Z + 0x54) + 30 * 256, "Card Key: the weapon comes back with the arm"); game(1)
  check(r32(e[2] + 0x14) == FREE and S.shuffles == 1, "Card Key: then it is gone, one weapon for each thrust"); game(3); check(rows_right(), "Card Key: the row's old colors come back")
  card_begin(T.gemini); frame = thrust(); for _ = 1, 10 do frame() end; e = things()
  check(r32(0x06010000 + 0x30 * 32) == 0x13572468, "Card Key with Gemini: another place for the picture")
  card_begin(nil, "0400", T.barrier); local rolls = S.rolls; frame = thrust(); for _ = 1, 10 do frame() end
  check(S.pair[2].id == "0505" and not S.traits[2].barrier and S.rolls == rolls, "Card Key: replaces a floating shield, not a new draw"); game(3)
  card_begin(); frame = thrust(); for _ = 1, 12 do frame() end; e = things(); w8(A.ZMODE + 1, 9); game(1); w8(A.ZMODE + 1, 0)
  check(#e == 2 and r32(e[1] + 0x14) == FREE and r32(e[2] + 0x14) == FREE, "Card Key: dialogue ends the pictures"); w8(A.ZMODE + 1, 9); game(3); w8(A.ZMODE + 1, 0); check(rows_right(), "Card Key: and gives the row back")
  card_begin(); effects(20); frame = thrust(); for _ = 1, 12 do frame() end; check(S.shuffles == 1 and #things() == 0, "Card Key: no pictures when the game needs its effects")
  card_begin(); S.pair[1] = weapon("0607"); frame = thrust(); for _ = 1, 9 do frame() end; check(S.shuffles == 0, "other rods do not shuffle")
  Z4DD.shuffle_pick = nil; local kinds2, same = {}, 0
  for _ = 1, 40 do card_begin(); frame = thrust(); for _ = 1, 9 do frame() end; kinds2[S.pair[2].id] = true; if S.pair[2].type == 6 or S.pair[2].id == "0311" or S.traits[2].barrier then same = same + 1 end end
  local many = 0; for _ in pairs(kinds2) do many = many + 1 end; check(many > 15 and same == 0, "Card Key: never a rod, never the same again (" .. many .. " weapons)")
  Z4DD.settings.CARD_SHUFFLE = false; card_begin(); frame = thrust(); on, n = true, 0; while on and n < 40 do on, n = frame() end
  check(S.shuffles == 0 and n == 10 and S.pair[2].id == "0311", "CARD_SHUFFLE = false: the normal Card Key"); Z4DD.settings.CARD_SHUFFLE = true

  -- Switches and vines: any attack works
  local STAGE, L1, L2 = 0x0202E910, 0x0202E8B4, 0x02035880
  local function put(id, no, dx)                   -- one object of the game, dx pixels to the right of Zero
    begin("0308", Z4DD.normal); S.pair[2] = weapon("0704"); S.traits[2] = Z4DD.normal; solid_reset()
    w8(STAGE, id == 0x45 and 0x0E or 0x06); w8(Z + 10, 0x15); w8(A.READY, 1); w8(L1 + 9, 0); w8(L2 + 9, 0x80)
    local o = solid(0)
    w32(SH + 0x10, r32(o)); w16(SH + 10, 21); w32(SH + 0x14, o); w32(SH + 0x18, o); w32(o, SH + 0x14); w32(o + 4, SH + 0x14)
    w8(o + 8, 6); w8(o + 9, id); w8(o + 0x0C, 1); w8(o + 0x0D, 2); w8(o + 0x0E, 3); w8(o + 0x11, no or 0); w8(o + 0xA4, 0xFF); w8(o + 0xA5, 0)
    w32(o + 0x54, s32(Z + 0x54) + dx * 256); w32(o + 0x58, s32(Z + 0x58))
    return o
  end
  local o = put(0x45, 2, 100); game(5)
  check(r8(o + 0xB4) == 0 and r8(L1 + 9) == 0, "Switch: nothing by itself")
  w8(A.READY, 3); game(2); check(r8(o + 0xB4) == 0, "Switch: an attack far away does nothing")
  w32(o + 0x88, 4); game(2); check(r8(o + 0xB4) == 0, "Switch: the old mark of Zero's touch does nothing")
  w32(o + 0x88, 8); game(1)
  check(r8(o + 0xB4) == 1 and r8(L1 + 9) == 0x10 and r8(L2 + 9) == 0x90, "Switch: a hit pulls it, both lists get its bit")
  w8(o + 0xB4, 0); game(2); check(r8(o + 0xB4) == 0, "Switch: only once")
  o = put(0x45, 3, 100); w32(o + 0x88, 0x20008); game(2); check(r8(o + 0xB4) == 0, "Switch: the Z-Knuckle's pull is left to the game")
  o = put(0x45, 3, 30); game(2); check(r8(o + 0xB4) == 0, "Switch: standing there does nothing")
  w8(A.READY, 3); game(1); check(r8(o + 0xB4) == 1 and r8(L1 + 9) == 0x20, "Switch: an attack right in front of it pulls it")
  o = put(0x45, 0, -30); w8(A.READY, 3); game(2); check(r8(o + 0xB4) == 0, "Switch: not when Zero looks away")
  o = put(0x45, 0, 30); w8(STAGE, 5); w8(A.READY, 3); game(2); check(r8(o + 0xB4) == 0, "Switch: only in its stage")
  o = put(0x2E, 0, 100); w32(o + 0x88, 1); game(2); check(r8(o + 0x10) == 0, "Vine: a hit without damage does nothing")
  w8(o + 0xA4, 0xFE); game(1); check(r8(o + 0x10) == 4 and r8(o + 0x0D) == 0 and r8(o + 0x0E) == 0, "Vine: damage removes it")
  o = put(0x2E, 0, 20); w8(A.READY, 3); game(1); check(r8(o + 0x10) == 4, "Vine: an attack right in front of it, too")
  o = put(0x2E, 0, 20); w8(o + 0x0C, 0); S.pair[1] = weapon("0312"); w8(A.WITEM, 0x12); game(3); w8(o + 0x0C, 1); w8(A.READY, 3); game(1); check(r8(A.WITEM) == 0x12 and r8(o + 0x10) == 0, "Vine: the Lamp's light does not cut")
  Z4DD.settings.ANY_ATTACK = false
  o = put(0x45, 0, 30); w32(o + 0x88, 8); w8(A.READY, 3); game(2); check(r8(o + 0xB4) == 0, "ANY_ATTACK = false: switches as in the game")
  o = put(0x2E, 0, 20); w8(o + 0xA4, 0xF0); w8(A.READY, 3); game(2); check(r8(o + 0x10) == 0, "ANY_ATTACK = false: vines as in the game")
  Z4DD.settings.ANY_ATTACK = true; solid_reset(); w8(STAGE, 0); w8(A.READY, 0)

  -- The Card Key's door is open from the start
  local DOOR = 0x0202DADB
  local function door(stage, kind, step)
    local d = put(0x04, 0, 60); w8(STAGE, stage); w8(DOOR, 0); w8(d + 0x10, kind); w8(d + 0x0D, step); w8(d + 0x0E, 1); w8(d + 0x0F, 1); return d
  end
  local d = door(8, 7, 3); game(1)
  check(r8(DOOR) == 1 and r8(d + 0x0D) == 0 and r8(d + 0x0E) == 0 and r8(d + 0x0F) == 0, "Card door: open from the start")
  d = door(8, 0, 3); game(1); check(r8(d + 0x0D) == 3, "Card door: other doors stay as they are")
  d = door(8, 7, 1); game(1); check(r8(d + 0x0D) == 1 and r8(d + 0x0E) == 1, "Card door: a door in use is left alone")
  d = door(5, 7, 3); game(2); check(r8(DOOR) == 0 and r8(d + 0x0D) == 3, "Card door: only in the ice stage")
  Z4DD.settings.OPEN_CARD_DOOR = false; d = door(8, 7, 3); game(2)
  check(r8(DOOR) == 0 and r8(d + 0x0D) == 3, "OPEN_CARD_DOOR = false: locked as in the game")
  Z4DD.settings.OPEN_CARD_DOOR = true; solid_reset(); w8(STAGE, 0); w8(DOOR, 0)
  Z4DD.settings.TRAITS = false; card_begin(); frame = thrust(); for _ = 1, 9 do frame() end; check(S.shuffles == 1, "Card Key: also without traits"); Z4DD.settings.TRAITS = true
  begin("0311", Z4DD.normal); game(5)

  local s, h
  local function held(up)                          -- the game's shield, up while B is held
    if up then a = spawn(BOX); w8(a + 9, 2); w8(a + 10, 0x1F); return a end
    drop(a)
  end
  begin("0400", T.recoil); game(5); check(#live() == 0, "Recoil: does not float")
  s = held(true); game(2); h = ours()[1]
  check(#ours() == 1 and r32(h + 0x54) == r32(s + 0x54) and r8(h + 10) == 4 and r8(r32(h + 0x74) + 3) == 8 and r8(r32(h + 0x74)) == 0, "Recoil: an unseen object that hits for 8 at the shield")
  w8(EN + 10, 5); w8(EN + 9, 7); w16(EN + 0xA4, 50); w32(EN + 0x54, 0x24000); w32(h + 0x80, EN + BODYOFF); game(1)
  check(s32(EN + 0x54) == 0x24000 + 5 * 256, "Recoil: the enemy is pushed away from Zero")
  game(28); local x1 = s32(EN + 0x54); check(x1 > 0x24000 + 25 * 256 and x1 < 0x24000 + 35 * 256, "Recoil: about 30 pixels")
  game(20); check(#ours() == 0, "Recoil: once, holding the shield up only blocks")
  local function parry() held(false); game(2); s = held(true); game(2); h = ours()[1]; return h end
  parry(); check(#ours() == 1, "Recoil: again when it is raised again"); game(12); check(#ours() == 0, "Recoil: only the first 10 frames")
  parry(); w8(EN + 10, 5); w32(EN + 0x54, 0x18000); w32(h + 0x80, EN + BODYOFF); game(3); check(s32(EN + 0x54) < 0x18000, "Recoil: to the left on his left side")
  check(#ours() == 0 and not parry(), "Recoil: not twice within 30 frames")
  game(30); parry(); w32(s + 0x80, EN + BODYOFF); w8(EN + BODYOFF + 0x18, 1); w8(EN + BODYOFF + 0x22, 1); game(1)
  check(r8(EN + BODYOFF + 0x22) == 0 and r8(EN + BODYOFF + 0x18) == 1, "Recoil: the shield's own small hit does not stop the real one")
  w8(EN + 10, 0); x1 = s32(EN + 0x54); game(3); check(s32(EN + 0x54) == x1, "Recoil: not an enemy that is gone")
  game(30); parry(); w32(h + 0x80, 0x0203A440 + BODYOFF); w32(0x0203A440 + 0x54, 0x24000); game(3); check(s32(0x0203A440 + 0x54) == 0x24000, "Recoil: a boss is not pushed")
  game(40); parry(); w32(s + 0x80, 0x0203A440 + BODYOFF); w8(s + 0x8C, 4); w8(A.BOSS_INV, 60); game(1); check(r8(A.BOSS_INV) == 0, "Recoil: nor on a boss")
  w8(s + 0x8C, 0); w8(A.BOSS_INV, 60); game(1); check(r8(A.BOSS_INV) ~= 0, "Recoil: a boss hit by something else stays protected")
  game(30); parry(); w8(A.ZMODE + 1, 9); game(2); w8(A.ZMODE + 1, 0); check(#ours() == 0, "Recoil: gone in a dialogue")

  -- Giant shield: twice as large, and so are its two areas
  begin("0311", Z4DD.normal); S.pair[2] = weapon("0400"); S.traits[2] = T.giant3; game(1); a = live()[1]
  for i, v in ipairs({ 2, 0xFFFFFFFF, 0x010001FF, 0, 0x0100FE00, 0x14000C00 }) do w32(BOX + i * 4 - 4, v); w32(BOX + i * 4 + 20, v) end
  w32(a + 0x74, BOX); w32(a + 0x78, BOX + 24); game(5)
  b = r32(a + 0x74)
  check(b >> 24 == 2 and r32(b) == 2 and r32(b + 16) == 0x0200FC00 and r32(b + 20) == 0x28001800 and r32(r32(a + 0x78) + 20) == 0x28001800, "Giant shield: areas twice as large")
  check(r16(a + 0x50) == 0x200 and r32(a + 0x38) == 0x08002E69 and r32(a + 0x54) == 0x20000 + 27 * 256 and #ours() == 2, "Giant shield: drawn twice as large, further out")
  game(3); check(r32(a + 0x74) == b and r32(b + 20) == 0x28001800, "Giant shield: stays that size")
  S.rolls = S.rolls + 1; S.traits[2] = Z4DD.normal; game(3); check(#live() == 0, "Giant shield: gone with the next draw")

  -- Reflect: the enemies' shots are a list of their own
  local EL, ES, EDEF = 0x0202FEC0, 0x03003920, 0x08864F64
  local function shot(x, y)
    w32(EL + 0x14, ES); w32(EL + 0x18, ES); w32(ES, EL + 0x14); w32(ES + 4, EL + 0x14)
    w8(ES + 8, 4); w8(ES + 10, 0x0F); w32(ES + 0x14, GAMEFN); w32(ES + 0x74, EDEF); w32(ES + 0x54, x); w32(ES + 0x58, y)
  end
  w32(EL + 0x14, EL + 0x14)
  s, h = shield_with(T.reflect); check(s and not h, "Reflect: only the shield at first")
  for i, v in ipairs({ 0x03000100, 0, 0, 1, 0, 0x0A000A00 }) do w32(EDEF + i * 4 - 4, v) end
  local sx, sy = s32(s + 0x54), s32(s + 0x58)
  local function hitters() local n, o = 0, nil; for _, v in ipairs(ours()) do if r8(v + 9) == 0x20 then n = n + 1; o = v end end return n, o end
  shot(sx + 40 * 256, sy); for _ = 1, 3 do game(1); w32(ES + 0x54, s32(ES + 0x54) - 512) end
  check(hitters() == 0 and r8(ES + 10) == 0x0F, "Reflect: nothing while the shot is far")
  for _ = 1, 12 do if hitters() == 0 then w32(ES + 0x54, s32(ES + 0x54) - 512); game(1) end end
  local n, o = hitters()
  check(n == 1 and r8(ES + 10) == 0x1B and s32(ES + 0x5C) == 768, "Reflect: turned around, faster, harmless for Zero")
  check(o and r32(o + 0x54) == r32(ES + 0x54) and r8(r32(o + 0x74) + 3) == 8, "Reflect: something that hits flies with it")
  x1 = s32(ES + 0x54); game(4); check(s32(ES + 0x54) == x1 + 4 * 768, "Reflect: flies back")
  w32(o + 0x80, EN + BODYOFF); game(1); check(r32(ES + 0x14) == FREE and hitters() == 0, "Reflect: gone after a hit")
  shot(sx + 4 * 256, sy); game(1); w32(ES + 0x54, s32(ES + 0x54) + 512); game(1); check(hitters() == 0, "Reflect: not a shot that flies away")
  shot(sx + 8 * 256, sy); w8(ES + 9, 0x22); game(1); w32(ES + 0x54, s32(ES + 0x54) - 512); game(1); check(hitters() == 0 and r8(ES + 10) == 0x0F, "Reflect: not a turret's linked laser"); w8(ES + 9, 0)
  w8(EDEF + 1, 0); shot(sx + 8 * 256, sy); game(1); w32(ES + 0x54, s32(ES + 0x54) - 512); game(1); check(hitters() == 0, "Reflect: only what hurts Zero")
  w32(EL + 0x14, 0x03001234); game(2); check(#ours() == 1, "Reflect: a strange list: nothing")
  w32(EL + 0x14, EL + 0x14)

  -- Rapid rods
  begin("060B", T.rapid3); w8(A.READY, 3); game(12); check(r8(A.READY) == 3, "rapid rod: not before 13 frames")
  game(1); check(r8(A.READY) == 1, "rapid rod: thrust cut after 13 frames")
  check(ok_list, "the list was right in every frame")
end

---------------------------------------------------------------- BizHawk host
game_reset()
load_bizhawk({ STREAM_FILE = "" })
S = Z4DD.state
check(frame_cb ~= nil and stop_cb ~= nil, "BizHawk: onframeend and onexit registered")
step(2)
check(holding(S.pair[1]), "BizHawk: weapon written over the System Bus")
check(screen_lines == 0, "BizHawk: nothing drawn on the game screen")
check(Z4DD.dir == "lua", "BizHawk: script folder from debug.getinfo (" .. tostring(Z4DD.dir) .. ")")

---------------------------------------------------------------- DS: Zero Collection (BizHawk)
-- Same layout as in work on the real game (docs/memory_map.md); US = J - 0x1D00 except the colors.
local function load_ds(code, d, overrides)
  clear_hosts()
  mem, writes = {}, {}
  frame_cb, stop_cb = nil, nil
  local function bus(name) assert(name == "ARM9 System Bus", "DS memory needs the ARM9 bus") end
  memory = {
    read_u8 = function(a, n) bus(n); return r8(a) end,
    read_u32_le = function(a, n) bus(n); return r32(a) end,
    write_u8 = function(a, v, n) bus(n); assert(a >> 24 ~= 6, "single bytes do not reach the video memory")
      writes[a] = (writes[a] or 0) + 1; w8(a, v) end,
    write_u32_le = function(a, v, n) bus(n); w32(a, v) end,
    read_bytes_as_array = function(a, n, b) bus(b); local t = {}; for i = 1, n do t[i] = r8(a + i - 1) end; return t end,
  }
  event = { onframeend = function(fn) frame_cb = fn end, onexit = function(fn) stop_cb = fn end }
  emu = { getsystemid = function() return "NDS" end }
  for i = 1, 4 do w8(0x027FFE0C + i - 1, code:byte(i)) end
  local z = 0x0214E7C4 - d
  local D = { Z = z, IGT = 0x02149F44 - d, GMODE = 0x02147094 - d, W = 0x0215211C - d, E = 0x02149FF8 - d,
    BOSS = 0x0214EE78 - d, STAGE = 0x021452E8 - d, RECIPES = 0x02149F2C - d, PAL = 0x020349F4 }
  D.zero4 = function(on)
    w8(D.W + 8, on and 1 or 7); w8(D.W + 0x20, 1); w8(D.E + 8, 3); w8(D.E + 0x20, 30)
    w8(D.BOSS + 8, 2); w8(D.BOSS + 0x20, 29)
  end
  D.zero4(true)
  w32(D.IGT, 90000); w32(D.GMODE, 0x400)
  for i, v in ipairs({ 1, 0, 0, 1 }) do w8(z + 0x10 + i - 1, v) end
  for i, v in ipairs({ 0xFF, 0xFF, 0x20, 0xFF }) do w8(z + 0xCC + i - 1, v) end
  w8(z + 0xD0, 1); w8(z + 0xEF, 1); w8(z + 0x10A, 2)
  D.step = function(n) for _ = 1, n or 1 do w32(D.IGT, r32(D.IGT) + 1); frame_cb() end end
  D.holding = function(w) return r8(z + 0xD0) == w.type and r8(z + 0xD3) == w.item end
  overrides = overrides or {}; overrides.LOG_FILE = overrides.LOG_FILE or ""
  Z4DD_OVERRIDES = overrides
  dofile(SCRIPT)
  return D
end

-- The buttons of the console read 0 there (all pressed): the mark must come from the game's own word.
for code, d in pairs({ B6ZJ = 0, B6ZE = 0x1D00 }) do
  local LOG = "test_log.txt"
  local D = load_ds(code, d, { STREAM_FILE = "", LOG_FILE = ((tmp .. "/" .. LOG):gsub("\\", "/")) })
  local function marks() local _, n = (read_out(LOG) or ""):gsub("MARK", ""); return n end
  D.step(200); check(marks() == 0, code .. ": no mark without buttons")
  w8(0x020335B4, 0x80); w8(0x020335B5, 0x03); D.step(100); check(marks() == 1, code .. ": L + R + Down marks once")
  stop_cb(); os.remove(tmp .. "/" .. LOG)
end

for code, d in pairs({ B6ZJ = 0, B6ZE = 0x1D00 }) do
  local D = load_ds(code, d, { STREAM_FILE = "", PERIOD = 2, TRAITS = true })
  local S, Z = Z4DD.state, D.Z
  local function w(id) for _, x in ipairs(Z4DD.pool) do if x.id == id then return x end end end
  D.step(3)
  check(D.holding(S.pair[1]), code .. ": weapon written")
  check(r8(Z + 0xD1) == S.pair[1].type and r8(Z + 0xEF) == 2 and r8(Z + 0xF6) == 0xFF, code .. ": sub weapon, attack C, ammo")
  check(r8(Z + 0xCF) == 0 and r8(D.RECIPES) == 0xFF, code .. ": free sub-tank and recipes")
  S.traits = { Z4DD.normal, Z4DD.normal }          -- R does not switch to a floating shield
  w8(Z + 0xF0, 1); D.step(10)
  check(S.slot == 2 and D.holding(S.pair[2]), code .. ": R switches")
  D.step(120); check(S.rolls == 1, code .. ": new draw after PERIOD")
  w32(D.GMODE, 0x00010200); local left = S.remaining; D.step(30)
  check(S.remaining == left and S.scene == "talk", code .. ": countdown waits in menus")
  w32(D.GMODE, 0x400)
  -- traits on a shot in the last slot
  local function shot(trait)
    S.pair = { w("0308"), w("0308") }; S.traits = { trait, trait }; S.remaining = 9999
    local a = D.W + 23 * 0xFC
    w8(a + 0x0A, 0); D.step(1)
    w8(a + 8, 1); w32(a + 0x84, 0x02191D04); w8(0x02191D04 + 3, 6); w8(a + 0xBA, 0)
    w32(a + 0x68, 0x600); w32(a + 0x6C, 0); w8(a + 0x0A, 1); D.step(1)
    return a
  end
  local a = shot(Z4DD.traits.swift); check(r32(a + 0x68) == 0xC00, code .. ": swift shot")
  a = shot(Z4DD.traits.heavy)
  check(r8(a + 0xBB) == 12 and r8(a + 0xBA) & 1 == 1 and r32(a + 0x68) == 0x300, code .. ": heavy shot")
  a = shot(Z4DD.traits.ice); check(r8(a + 0xBC) == 3 and r8(a + 0xBA) & 2 == 2, code .. ": ice shot")
  w8(D.PAL + 2, 0xFF); w8(D.PAL + 3, 0x7F); D.step(1)
  check((r8(D.PAL + 2) | r8(D.PAL + 3) << 8) ~= 0x7FFF, code .. ": weapon takes the trait's color")
  check(r32(0x05000240) == r32(D.PAL) and r32(0x05000240) ~= 0, code .. ": ... and so do the colors on the screen, in the same frame")
  w8(D.BOSS + 0xA4, 90); D.step(1); check(r8(D.BOSS + 0xA4) == 60, code .. ": boss invincibility 60")
  w8(Z + 0xCC, 5); D.step(3); check(r8(Z + 0xCC) == 5, code .. ": no sub-tank refill in a stage")
  w8(D.STAGE, 0x11); D.step(3)
  check(r8(Z + 0xCC) == 0x20 and r8(Z + 0xCD) == 0xFF, code .. ": base refills owned sub-tanks only")
  -- the visible traits: the same draw as on GBA, and a floating shield with a picture slot of its own
  local kinds = {}
  math.randomseed(4)
  for _ = 1, 600 do Z4DD.draw_traits(); for i = 1, 2 do kinds[S.traits[i].id] = true end; S.pair = { w("0700"), w("0400") } end
  check(kinds.wave and kinds.gemini and kinds.spin and kinds.orbit and kinds.reflect and kinds.carpet and not kinds.swift,
    code .. ": visible traits are drawn")
  do
    local H, SZ, V = 0x021480D0 - d, 0xFC, 0x06400000
    w32(H + 8, 24); w8(H + 0xA, 24); w32(H + 0x10, D.W); w32(H + 0x14, H + 0x14); w32(H + 0x18, H + 0x14)
    for i = 0, 23 do local a = D.W + i * SZ; for k = 0, SZ - 4, 4 do w32(a + k, 0) end
      w32(a, i < 23 and a + SZ or 0); w8(a + 8, 1); w8(a + 0x20, i + 1) end
    w8(D.STAGE, 1); w32(V + 0x2B * 128, 0x11111111); w32(V + 0x3A0 * 128, 0)
    S.pair = { w("0308"), w("0400") }; S.traits = { Z4DD.normal, Z4DD.traits.barrier }; S.rolls = S.rolls + 1; S.remaining = 9999
    w8(Z + 0xF0, 0); w32(D.GMODE, 0x300); D.step(1); w32(D.GMODE, 0x400); D.step(1)
    local o = r32(H + 0x14)
    check(o == D.W and r32(o + 0x18) == 0x02186801 and r32(o + 0xC4) == 0x021901AC and r8(o + 0x0B) == 4 and r8(o + 0x26) == 0x81 and r8(o + 0x27) == 1,
      code .. ": the game's own start function makes the floating shield")
    w32(V + 0x13 * 128, 0x22222222)                -- it loads the shield's picture there
    w32(o + 0x54, 0x2813); w32(o + 0x84, 0x02191A98); D.step(2)
    check(r32(V + 0x13 * 128) == 0x22222222 and r32(V + 0x2B * 128) == 0x11111111 and r32(o + 0x54) & 0x3FF == 0x13,
      code .. ": the shield's picture stays in its slot, the blade's is left alone")
    w8(Z + 0x108, 2); w8(Z + 0x109, 0); D.step(1)
    check(r8(Z + 0x108) == 1 and r8(Z + 0x109) == 2, code .. ": after the menu the weapon goes back to its own colors and slot")
    check(r32(o + 0x18) == 0x0200E8DB and r32(o + 0xC4) == Z, code .. ": the shield follows Zero")
    S.traits = { Z4DD.normal, Z4DD.normal }; S.rolls = S.rolls + 1; D.step(1)
    check(r32(o + 0x18) == 0x0200E8B9 and r8(o + 0x0A) & 7 == 0, code .. ": a new draw gives the slot back")
    -- Gemini: a blade's picture is in one of two places, its object says which
    for _, at in ipairs({ 0x13, 0x2B }) do
      local b = D.W                                -- the list: one swing
      w8(H + 0xA, 23); w32(H + 0x10, b + SZ); w32(H + 0x14, b); w32(H + 0x18, b); w32(b, H + 0x14); w32(b + 4, H + 0x14)
      w32(b + 0x18, 0x02180001); w8(b + 8, 1); w8(b + 9, 0x15); w8(b + 0x0A, 0x15); w32(b + 0x54, 0x1800 | at); w32(b + 0x84, 0x02191A98)
      S.pair = { w("0700"), w("0308") }; S.traits = { Z4DD.traits.gemini, Z4DD.normal }; S.rolls = S.rolls + 1
      w32(V + 0x3A0 * 128, 0); D.step(26)
      check(r32(V + 0x3A0 * 128) == (at == 0x13 and 0x22222222 or 0x11111111), string.format("%s: Gemini copies the blade's picture from place %02X", code, at))
      S.traits = { Z4DD.normal, Z4DD.normal }; S.rolls = S.rolls + 1; D.step(1)
      for k = 0, 23 do local a = b + k * SZ; w32(a, k < 23 and a + SZ or 0); w32(a + 0x18, 0) end
      w8(H + 0xA, 24); w32(H + 0x10, b); w32(H + 0x14, H + 0x14); w32(H + 0x18, H + 0x14)
    end
    S.pair = { w("0308"), w("0400") }               -- what the game holds
  end
  -- Zero 1-3 or the collection's menu: the same memory holds something else
  D.zero4(false); writes = {}; D.step(200)
  check(next(writes) == nil and S.scene == "waiting" and not S.running, code .. ": nothing written while Zero 4 isn't running")
  D.zero4(true); D.step(3); check(D.holding(S.pair[S.slot]), code .. ": back in Zero 4: runs again")
end
clear_hosts()

---------------------------------------------------------------- damage numbers
-- One test for all versions. c: addresses and offsets, tick(n, frames): the script looks n times, frames of the game apart
local function test_numbers(name, c, tick)
  local wide = c.UNIT == 8
  local function rp(a) return wide and r32(a) | r32(a + 4) << 32 or r32(a) end
  local function wp(a, v) w32(a, v & 0xFFFFFFFF); if wide then w32(a + 4, v >> 32) end end
  local function r16(a) return r8(a) | r8(a + 1) << 8 end
  local function w16(a, v) w8(a, v & 0xFF); w8(a + 1, v >> 8 & 0xFF) end
  local F, P, N, S = c.LIST, c.POOL, Z4DD.numbers, Z4DD.state
  local HEAD, LAST, FIRST, FREE = F + c.HEAD, F + c.HEAD + c.UNIT, F + c.HEAD - c.UNIT, F + (wide and 0xE or 0xA)
  local function new_list()
    wp(HEAD, HEAD); wp(LAST, HEAD); wp(FIRST, P); w16(FREE, 64)
    for i = 0, 63 do
      for k = 0, c.SIZE - 1 do w8(P + i * c.SIZE + k, 0x55) end
      wp(P + i * c.SIZE, i < 63 and P + (i + 1) * c.SIZE or 0); w8(P + i * c.SIZE + c.UID, i + 7)
    end
  end
  local function linked()                            -- objects in the list, -1: broken
    local a, p, n = rp(HEAD), HEAD, 0
    while a ~= HEAD and n < 70 do if rp(a + c.UNIT) ~= p then return -1 end; p, a, n = a, rp(a), n + 1 end
    return rp(LAST) == p and n + r16(FREE) == 64 and n or -1
  end
  S.traits = { Z4DD.normal, Z4DD.normal }; S.remaining = 9999; new_list()
  for i = 1, 15 do w16(c.COLORS + i * 2, i * 0x421 * 2) end
  for k = 0, 8 do for e, v in ipairs({ 4, 8, 2, 9 }) do w32(c.WEAK + k * 16 + e * 4 - 4, v) end end
  local E, W, ARMOR = c.ENEMY, c.ATTACK, c.ARMOR
  w8(ARMOR, 1); w8(ARMOR + 1, 1); w8(ARMOR + 2, 0); w8(ARMOR + 8, 3); w8(ARMOR + 9, 0); w8(ARMOR + 11, 0)
  w8(E + c.FLAGS, 5); wp(E + c.BODY, ARMOR); w8(E + c.DAMAGE + 4, 0); w32(E + c.X, 5000); w32(E + c.X + 4, 0x9000); w32(c.CAMERA_Y, 0x9000)
  w8(W + c.FLAGS, 5); wp(W + c.BODY, 0); w8(W + c.DAMAGE, 10); w8(W + c.DAMAGE + 1, 1)
  local hits = {}
  N.log = function(_, lost, full, left) hits[#hits + 1] = lost .. "/" .. tostring(full) .. "/" .. left end
  local function newest() local best; for _, n in pairs(N.shown) do if not best or n.age < best.age then best = n end end return best end
  local function hit(from, to, frames)
    w32(E + c.STATUS, 0); w16(E + c.HP, from); tick(1); w32(E + c.STATUS, 1); wp(E + c.OPPONENT, W + c.BODY); w16(E + c.HP, to)
    tick(1, frames); w32(E + c.STATUS, 0); return hits[#hits]
  end
  tick(2); check(#hits == 0 and linked() == 0, name .. " numbers: no hit, no number")
  check(hit(50, 30) == "20/20/30" and linked() == 1, name .. " numbers: a hit of 20 (" .. tostring(hits[1]) .. ")")
  local n = newest(); local o = n and n.o or P
  check(n and n.number == 20 and rp(o + c.UPDATE) == c.NOP and rp(o + c.SPRITES) == o + c.SIZE - 8 and rp(o + c.DRAW_AT) == o + c.X
    and rp(o + c.DRAW) == c.DRAW_FN and r8(o + c.UID) == 7 and r32(o + c.SHAPE) == 0x1000 and r32(o + c.SHAPE + 4) == n.tile
    and r32(o + c.SIZE - 8) == 0x10004 and r32(o + c.SIZE - 4) == 0xFCF84000, name .. " numbers: the object")
  local colors, pic = {}, c.PICTURES + (n and n.tile or 0) * c.TILE
  for i = 0, 63 do colors[r8(pic + i) & 15] = true; colors[r8(pic + i) >> 4] = true end
  check(colors[0] and colors[1] and colors[15] and not colors[2] and not colors[14], name .. " numbers: light digits, dark edge")
  local y = r32(o + c.X + 4); tick(4); check(r32(o + c.X + 4) < y, name .. " numbers: moves up")
  check(hit(12, 0) == "12/20/0" and newest().number == 20, name .. " numbers: the last hit shows its full damage")
  w8(ARMOR + 2, 1); w8(c.RULES, 4); check(hit(50, 40) == "10/10/40", name .. " numbers: the rule for half damage"); w8(ARMOR + 2, 0); w8(c.RULES, 0)
  w8(E + c.DAMAGE + 4, 0x80); check(hit(90, 50) == "40/40/50", name .. " numbers: double damage"); w8(E + c.DAMAGE + 4, 0)
  w32(E + c.STATUS, 0); w16(E + c.HP, 50); tick(1); wp(E + c.OPPONENT, c.ZERO + c.BODY); w32(W + c.STATUS, 4); wp(W + c.OPPONENT, E + c.BODY)
  w32(E + c.STATUS, 1); w16(E + c.HP, 30); tick(1); check(hits[#hits] == "20/20/30", name .. " numbers: a hit while it touches Zero")
  w32(W + c.STATUS, 0); w32(E + c.STATUS, 0)
  local before = #hits; w16(E + c.HP, 20); tick(1); check(#hits == before, name .. " numbers: HP lost without a hit shows nothing")
  w8(E + c.FLAGS - 1, 0x77); w16(E + c.HP, 5); w32(E + c.STATUS, 1); tick(1); check(#hits == before, name .. " numbers: a new enemy in the same place is no hit")
  w32(E + c.STATUS, 0); w16(E + c.HP, 50); tick(1); wp(E + c.OPPONENT, P + c.BODY); w32(E + c.STATUS, 1); w16(E + c.HP, 45); tick(1)
  check(#hits == before, name .. " numbers: damage by a stage object shows nothing")
  w8(E + c.FLAGS, 0xDE); w8(E + c.FLAGS - 1, 0x78); check(hit(12, 0) == "12/20/0", name .. " numbers: a boss without flag bit 0"); w8(E + c.FLAGS, 5)
  w32(E + c.STATUS, 0); check(linked() > 0, name .. " numbers: list right")
  if wide then
    tick(1); hit(50, 30); n = newest(); local age = n.age; tick(1, 3); check(n.age == age + 3, name .. " numbers: missed frames count")
    tick(1, 0); check(n.age == age + 3, name .. " numbers: the same frame counts once")
    w16(E + c.HP, 30); tick(1); w16(E + c.HP, 10); tick(1, 3); check(hits[#hits]:find("^20/"), name .. " numbers: a hit in a missed frame is shown")
  end
  hit(50, 30); n = newest(); w32(c.GMODE, 0x205); tick(1)
  check(next(N.shown) == nil and rp(n.o + c.UPDATE) == c.FREE_FN and r8(n.o + c.FLAGS) & 1 == 0, name .. " numbers: a menu opens: given back to the game")
  w32(c.GMODE, 0x400); new_list(); tick(1); hit(50, 30); w8(c.MESSAGE + 0x0C, 1); tick(1); check(next(N.shown) == nil, name .. " numbers: a text box opens: gone")
  w8(c.MESSAGE + 0x0C, 0); new_list(); tick(1); hit(50, 30); tick(40); check(next(N.shown) == nil, name .. " numbers: gone after half a second")
  new_list(); w16(FREE, 20); before = N.skipped; hit(50, 30); check(N.skipped == before + 1 and rp(HEAD) == HEAD, name .. " numbers: not when the game's list is nearly full")
  new_list(); wp(FIRST, P + 2); hit(50, 30); check(rp(HEAD) == HEAD, name .. " numbers: a strange list is left alone")
  new_list(); hit(50, 30); check(next(N.shown) ~= nil, name .. " numbers: shown again")
  N.log = nil; w8(E + c.FLAGS, 0); w8(W + c.FLAGS, 0)
end

local GBA_N = { UNIT = 4, LIST = 0x0202FEE8, POOL = 0x03005950, SIZE = 0x84, HEAD = 0x14, UID = 0x1C, COLORS = 0x05000200, WEAK = 0x0882B044,
  ENEMY = 0x03004B80 + 3 * 0xC4, ATTACK = 0x020379B0 + 5 * 0xEC, ARMOR = 0x08700000, ZERO = 0x02036600, RULES = 0x0202E8B4, CAMERA_Y = 0x02000C7C, GMODE = 0x0202F610, MESSAGE = 0x0202F388,
  FLAGS = 0x0A, BODY = 0x74, OPPONENT = 0x80, STATUS = 0x8C, HP = 0xA4, DAMAGE = 0xAB, X = 0x54, UPDATE = 0x14, DRAW = 0x38, SPRITES = 0x3C, DRAW_AT = 0x40, SHAPE = 0x44,
  NOP = 0x080055C1, FREE_FN = 0x080055A5, DRAW_FN = 0x0800033D, PICTURES = 0x06010000, TILE = 32 }
for _, h in ipairs({ { "mGBA", load_mgba }, { "BizHawk", load_bizhawk } }) do
  game_reset(); h[2]({ STREAM_FILE = "", PERIOD = 9999 }); step(3)
  for i = 0, 127 do w32(0x07000000 + i * 8, 0x200) end
  test_numbers(h[1], GBA_N, function(n) step(n) end)
  -- on the GBA a number shares its tiles: it leaves when the screen shows something else there, and puts the old picture back
  local N, n = Z4DD.numbers, nil
  for _, x in pairs(N.shown) do n = x end
  local old, at = n.tile, 0x06010000 + n.tile * 32
  w32(0x07000000, 0x80000000); w32(0x07000004, old & ~7); step(1)      -- a sprite of 32 x 32 pixels
  check(n.tile ~= old and n.tile & ~15 ~= old & ~15 and r32(n.o + 0x48) == n.tile and r32(at) == n.words[1], h[1] .. " numbers: moves to other tiles, the old ones stay for one frame")
  step(1); check(r32(at) == 0 and r32(0x06010000 + n.tile * 32 + 8) == n.words[3], h[1] .. " numbers: the old picture is back")
  local o = n.o; stop_cb(); check(next(N.shown) == nil and r32(o + 0x14) == 0x080055A5, h[1] .. " numbers: gone when the script stops")
end
do
  game_reset(); load_mgba({ STREAM_FILE = "", PERIOD = 9999, DAMAGE_NUMBERS = false }); step(3)
  local E = GBA_N.ENEMY; w8(E + 0x0A, 5); w8(E + 0xA4, 50); step(1); w8(E + 0x8C, 1); w8(E + 0xA4, 30); step(1)
  check(Z4DD.numbers.count == 0, "DAMAGE_NUMBERS = false: no numbers")
end
for code, d in pairs({ B6ZJ = 0, B6ZE = 0x1D00 }) do
  local D = load_ds(code, d, { STREAM_FILE = "", PERIOD = 9999 }); D.step(3)
  test_numbers(code, { UNIT = 4, LIST = 0x02148180 - d, POOL = 0x0214C2C0 - d, SIZE = 0x94, HEAD = 0x14, UID = 0x20, COLORS = 0x05000200, WEAK = d == 0 and 0x020F9E54 or 0x020F6454,
    ENEMY = D.E + 3 * 0xD4, ATTACK = D.W + 5 * 0xFC, ARMOR = 0x02190000, ZERO = D.Z, RULES = 0x02145260 - d, CAMERA_Y = 0x02117E28 - d, GMODE = D.GMODE, MESSAGE = 0x0214649C - d,
    FLAGS = 0x0A, BODY = 0x84, OPPONENT = 0x90, STATUS = 0x9C, HP = 0xB4, DAMAGE = 0xBB, X = 0x60, UPDATE = 0x18, DRAW = 0x44, SPRITES = 0x48, DRAW_AT = 0x4C, SHAPE = 0x50,
    NOP = 0x0200E8DB, FREE_FN = 0x0200E8B9, DRAW_FN = 0x0200AD9D, PICTURES = 0x06400000, TILE = 128 }, D.step)
  for _, n in pairs(Z4DD.numbers.shown) do check(n.tile >= 0x3FC and n.tile <= 0x3FF, code .. " numbers: their own tiles") end
end
clear_hosts()

---------------------------------------------------------------- Steam version (Cheat Engine)
do
  local Z, W, BOSS, IGT, GM = 0x142541100, 0x142541460, 0x1425440C0, 0x14252166C, 0x14251DEF0
  local STAGE, SLOTS, SPR = 0x1423FE6C0, 0x1426342F0, 0x07ED3708
  local now, pid, rec, wrote = 0, 99, {}, {}
  local function w64(a, v) w32(a, v & 0xFFFFFFFF); w32(a + 4, v >> 32) end
  clear_hosts(); mem = {}
  readBytes = function(a, n, tab)
    if not tab then return r8(a) end
    local t = {}; for i = 1, n do t[i] = r8(a + i - 1) end; return t
  end
  writeBytes = function(a, t)
    if type(t) ~= "table" then t = { t } end
    wrote[a] = #t; writes[a] = (writes[a] or 0) + 1
    for i, v in ipairs(t) do w8(a + i - 1, v) end
  end
  readInteger = r32
  readSmallInteger = function(a) return r8(a) | r8(a + 1) << 8 end
  local worker, opened, from_worker = false, 0, false      -- Z4DD.frame runs in the worker thread
  local function window_only() if worker then from_worker = true end end
  getProcessIDFromProcessName = function() window_only(); return pid end
  getOpenedProcessID = function() return opened end
  openProcess = function(p) window_only(); opened = p end
  getTickCount = function() return now end
  getAddressSafe = function() end
  getMainForm = function() return { SaveDialog1 = { Filename = "" }, OpenDialog1 = { Filename = tmp .. "/x.CT" } } end
  getAddressList = function() return { getMemoryRecordByID = function() return rec end } end
  local timer = {}
  createTimer = function() return timer end
  createThread = function() end
  w8(0x140000000, 0x4D); w8(0x140000001, 0x5A); w32(0x140000178, 0x650A33FF); w32(0x1400001C0, 0x3DFF000)
  w8(W + 0x10, 1); w8(W + 0x30, 1); w8(0x142564A50 + 0x10, 3); w8(0x142564A50 + 0x30, 30)
  w8(BOSS + 0x10, 2); w8(BOSS + 0x30, 29)
  w32(IGT, 5000); w32(GM, 0x400); w8(Z + 0x19, 0); w8(Z + 0x16E, 2); w8(STAGE, 1)
  for i, v in ipairs({ 5, 0xFF, 0xFF, 0xFF }) do w8(Z + 0x130 + i - 1, v) end
  Z4DD_OVERRIDES = { STREAM_FILE = "overlay/z4_stream.js", PERIOD = 2, LOG_FILE = "test_log_ce.txt" }
  dofile(SCRIPT)
  check(read_out("test_log_ce.txt") == nil and Z4DD.state.pair == nil, "Steam: nothing starts before the box is ticked")
  rec.OnActivate(rec, false)
  local S = Z4DD.state
  local function st(n, d) for _ = 1, n do w32(IGT, r32(IGT) + (d or 1)); now = now + 17
    if timer.Enabled then timer.OnTimer(timer) end; worker = true; Z4DD.frame(); Z4DD.flush(); worker = false end end
  local function holding(w) return r8(Z + 0x134) == w.type and r8(Z + 0x137) == w.item end
  local function weapon(id) for _, x in ipairs(Z4DD.pool) do if x.id == id then return x end end end
  w32(0x140000178, 0x660A33FF); now = now + 5000; wrote = {}; st(3)
  check(next(wrote) == nil, "Steam: another build of the game: nothing written")
  w32(0x140000178, 0x650A33FF); now = now + 5000
  st(3)
  check(holding(S.pair[1]) and r8(Z + 0x135) == S.pair[1].type and r8(Z + 0x15A) == 0xFF, "Steam: weapon, sub weapon, ammo")
  check(wrote[Z + 0x134] == 4, "Steam: weapon type and item in one write")
  check(r8(0x142521654) == 0xFF and r8(Z + 0x133) == 0 and r8(Z + 0x130) == 5, "Steam: recipes, free sub-tank, no refill in a stage")
  check(weapon("0505") == nil and #Z4DD.pool == 53, "Steam: Gear Bomb left out")
  S.pair, S.traits = { weapon("0308"), weapon("0700") }, { Z4DD.normal, Z4DD.normal }; S.remaining = 9999; st(1)
  w8(Z + 0x154, 1); st(10); check(S.slot == 2 and holding(S.pair[2]), "Steam: R switches")
  do
    local function count(p) local _, n = (read_out("test_log_ce.txt") or ""):gsub(p, ""); return n end
    st(61); check(count("==== Z4DD") == 1 and count("draw 0: ") == 1 and count("play: stage 01") >= 1, "Steam log: start, draw, scene, in the table's folder")
    S.remaining = 9999; Z4DD.flush(true); local before = count("  colors ")
    w32(0x14256DDC0, 0x380); st(59); Z4DD.flush(true); check(count("MARK") == 0, "Steam log: a mark needs a second")
    st(70); check(count("MARK 1") == 1 and count("  colors ") == before + 16 and count("buffer: ") == 0, "Steam log: L + R + Down writes one mark with a snapshot")
    w32(0x14256DDC0, 0); st(5); w32(0x14256DDC0, 0x380); st(2); for _ = 1, 11 do now = now + 100; st(1, 0) end; Z4DD.flush(true)
    check(count("MARK") == 2, "Steam log: one second also in a pause, with 10 looks per second")
    w32(0x14256DDC0, 0); st(5); S.remaining = 9999
  end
  do                                               -- hold Start in a scene
    local RUN, BOX, CMD, TEXT, PAD = 0x1423FE6D0, 0x1426377F0, 0x141BF8BE0, 0x141D4AEC7, 0x14256DDC0
    local function scene(step, n) w8(RUN + 2, 1); w64(RUN + 0x10, CMD); w32(CMD, 0x0217); w32(RUN + 0x13C, 60); w32(RUN + 0x1CC, 0x8000)
      w32(BOX + 0x0C, 1 | step << 8); w32(BOX + 0x10, n); w64(BOX + 0x20, TEXT); w64(BOX + 0x28, TEXT + 3) end
    for i, c in ipairs({ 1, 2, 0xFE, 3, 0xFF }) do w8(TEXT + i - 1, c) end
    w32(PAD, 0); scene(3, 0); st(2); check(r32(RUN + 0x13C) == 60 and r8(BOX + 0x0D) == 3, "Steam scene: Start not held, nothing changed")
    w32(PAD, 8); st(4); scene(3, 0); st(1); check(r32(RUN + 0x13C) == 1 and r8(BOX + 0x0D) == 5, "Steam scene: Start held, a shorter wait, the message closes")
    check(r32(BOX + 0x28) == 0 and r32(BOX + 0x2C) == 0, "Steam scene: no more pages, the whole pointer cleared")
    scene(3, 0); w64(BOX + 0x28, TEXT - 0x1000); st(1); check(r32(BOX + 0x28) == (TEXT - 0x1000) & 0xFFFFFFFF, "Steam scene: another message waiting as the next page stays")
    w32(RUN + 0x13C, 60); w32(RUN + 0x1CC, 0x8010); st(5); check(r32(RUN + 0x13C) == 60, "Steam scene: full waits while the scene presses buttons for Zero")
    scene(4, 0); w8(TEXT + 1, 0xF6); w64(BOX + 0x20, TEXT + 1); st(1); check(r8(BOX + 0x0D) == 4, "Steam scene: a question waits for the player")
    w8(TEXT + 1, 2); w32(PAD, 0); w8(RUN + 2, 0); w32(BOX + 0x0C, 0); st(1)
  end
  local left = S.remaining; st(5, 2); check(S.remaining == left - 10, "Steam: skipped frames count")
  left = S.remaining; w32(IGT, r32(IGT) - 3000); w8(Z + 0x134, 1); st(3)
  check(S.remaining >= left - 4 and holding(S.pair[2]), "Steam: clock put back by a death: weapon back, countdown goes on")
  do                                               -- a hit counts, dying waits
    local M1, HP = Z + 0x19, Z + 0x118
    local r, hp = S.remaining, r8(HP); w8(M1, 4); w8(M1 + 1, 1); w8(HP, 9)
    st(5); check(S.remaining == r - 5 and S.running, "Steam: hit, the countdown goes on")
    w8(M1 + 1, 2); w8(HP, 0); r = S.remaining; st(5); check(S.remaining == r and not S.running, "Steam: dying, it waits")
    w8(M1, 0); w8(M1 + 1, 0); w8(HP, hp); st(2)
  end
  -- traits
  local N = Z4DD.normal
  local a = W + 5 * 0x198
  local function shot(id, trait)
    S.pair = { weapon(id), weapon(id) }; S.traits = { trait, trait }; S.remaining = 9999
    w8(a + 0x12, 0); st(40)
    w8(a + 0x10, 1); w8(a + 0x11, 0x0B); w64(a + 0xC8, 0x141D214B0); w8(0x141D214B0 + 3, 6)
    w8(a + 0x11E, 0); w32(a + 0xA8, 0x600); w32(a + 0xAC, 0); w8(a + 0x12, 1); st(1)
  end
  shot("0308", Z4DD.traits.heavy)
  check(r8(a + 0x11F) == 12 and r8(a + 0x11E) & 1 == 1 and r32(a + 0xA8) == 0x300, "Steam: heavy shot")
  shot("0308", Z4DD.traits.ice); check(r8(a + 0x120) == 3, "Steam: ice shot")
  w8(BOSS + 0xFC, 90); st(1); check(r8(BOSS + 0xFC) == 60, "Steam: boss invincibility 60")
  -- visible traits: the game's lists, with 8-byte pointers. {} = no list yet, so the traits above made no copies
  do
    local T, NOP, FREE = Z4DD.traits, 0x140507A3B, 0x140507A10
    local function r64(x) return r32(x) | r32(x + 4) << 32 end
    local function s32(x) local v = r32(x); return v >= 1 << 31 and v - (1 << 32) or v end
    local function r16(x) return r8(x) | r8(x + 1) << 8 end
    local function w16(x, v) w8(x, v & 0xFF); w8(x + 1, v >> 8 & 0xFF) end
    local WL, EL, SL = 0x14251EF40, 0x14251F000, 0x14251F080
    local LISTS = { { WL, W, 0x198, 24, 1 }, { EL, 0x142566280, 0x148, 24, 4 }, { SL, 0x142544250, 0x168, 22, 6 } }
    local function new_lists()
      for _, l in ipairs(LISTS) do
        local h, pool, size, n = l[1], l[2], l[3], l[4]
        for i = 0, n - 1 do
          for k = 0, size - 1 do w8(pool + i * size + k, 0) end
          w64(pool + i * size, i < n - 1 and pool + (i + 1) * size or 0)
          w8(pool + i * size + 0x10, l[5]); w8(pool + i * size + 0x30, i + 1)
        end
        w16(h + 0xC, n); w16(h + 0xE, n); w64(h + 0x18, pool); w64(h + 0x20, h + 0x20); w64(h + 0x28, h + 0x20)
      end
    end
    local function all(h)
      local t, x = {}, r64(h + 0x20)
      while x ~= h + 0x20 and #t < 40 do t[#t + 1] = x; x = r64(x) end
      return t
    end
    local function make(h)                              -- the game makes an object
      local o, last = r64(h + 0x18), r64(h + 0x28)
      w64(h + 0x18, r64(o)); w16(h + 0xE, r16(h + 0xE) - 1)
      w64(o, h + 0x20); w64(o + 8, last); w64(last, o); w64(h + 0x28, o); return o
    end
    local bad, over = nil, 0
    local function game(n)                              -- n frames: the game frees and moves, then the script looks
      for _ = 1, n or 1 do
        for _, l in ipairs(LISTS) do
          for _, o in ipairs(all(l[1])) do
            local fn = r64(o + 0x20)
            if fn == FREE then
              local nx, pv = r64(o), r64(o + 8)
              w64(pv, nx); w64(nx + 8, pv); w64(o, r64(l[1] + 0x18)); w64(l[1] + 0x18, o); w16(l[1] + 0xE, r16(l[1] + 0xE) + 1)
            elseif fn == 0x14045CD20 then w32(o + 0xA0, s32(o + 0xA0) + s32(o + 0xA8))
            elseif fn == 0x140450A80 then                -- a shield starts: which one does its owner hold?
              w64(o + 0x20, 0x140450B70); w64(o + 0xC8, 0x141D1E370); w8(o + 0x1F, r8(r64(o + 0x128) + 0x137)); w8(o + 0x3B, 1)
              local k, own = r8(o + 0x1F), r64(o + 0x128)
              if r8(own + 0x18) > 1 or r8(own + 0x1CA) > 3 then bad = "the game crashes: shield " .. k end
              w32(SLOTS + 32, over > 0 and 0x41203A19 or ({ [0] = 0x11150000, 0x400B0000, 0x29204A49, 0x2460621F, 0x332C0000 })[k])
              for i = 4, 28, 4 do w32(SLOTS + 32 + i, over > 0 and 0x11111111 or 0x01010101 * (k + 1)) end
              over = over - 1                            -- over: the weapon in the hand loads its own colors into this row
            end
          end
        end
        st(1)
        for _, l in ipairs(LISTS) do                     -- forwards, backwards, free ones: all there?
          local t, x, back, free = all(l[1]), r64(l[1] + 0x28), 0, 0
          while x ~= l[1] + 0x20 and back < 40 do back = back + 1; if r64(r64(x + 8)) ~= x then bad = "link" end; x = r64(x + 8) end
          x = r64(l[1] + 0x18); while x ~= 0 and free < 40 do free = free + 1; x = r64(x) end
          if back ~= #t or free ~= r16(l[1] + 0xE) or free + #t ~= l[4] then bad = string.format("list %X: %d %d %d", l[1], #t, back, free) end
        end
      end
    end
    local function draw(w1, t1, w2, t2)
      S.pair, S.traits = { weapon(w1), weapon(w2) }, { t1, t2 }; S.rolls = S.rolls + 1; S.slot = 1; S.remaining = 9999; w8(Z + 0x154, 0)
      w8(Z + 0x174, 1); game(4)
    end
    local function fire()
      w8(Z + 0x174, 3); local o = make(WL)
      w8(o + 0x11, 0x0B); w8(o + 0x12, 0x1F); w8(o + 0x18, 1); w64(o + 0x20, 0x14045CD20); w64(o + 0x78, o + 0xA0); w64(o + 0xC8, 0x141D214B0)
      w32(o + 0xA0, s32(Z + 0xA0) + 0x1000); w32(o + 0xA4, s32(Z + 0xA4) - 0x1200); w32(o + 0xA8, 0x600); return o
    end
    w64(Z, 0x14251EF20); w32(Z + 0xA0, 0x40000); w32(Z + 0xA4, 0x20000); w8(Z + 0x12, 0x1B); w8(Z + 0x18, 1); w8(Z + 0x19, 0)
    new_lists(); w32(GM, 0x402); st(5); w32(GM, 0x400); st(80)      -- a scene change: the lists are looked at again
    -- Triple
    draw("0308", T.triple, "0700", N); local o = fire(); game(12)
    local t = all(WL); check(#t == 3, "Steam: Triple: three shots (" .. #t .. ")")
    local ys, xs = {}, {}
    for _, x in ipairs(t) do ys[#ys + 1] = s32(x + 0xA4) - s32(o + 0xA4); xs[#xs + 1] = r64(x + 0x78) == x + 0xA0 end
    table.sort(ys); check(#ys == 3 and ys[1] < -0x800 and ys[2] == 0 and ys[3] > 0x800, "Steam: Triple: they spread")
    check(xs[1] and xs[2] and xs[3], "Steam: Triple: each has its own position pointer")
    local ids = {}; for _, x in ipairs(t) do ids[r8(x + 0x30)] = true; w64(x + 0x20, FREE) end
    local n = 0; for _ in pairs(ids) do n = n + 1 end; check(n == 3, "Steam: Triple: the slots keep their IDs")
    game(3); check(#all(WL) == 0 and not bad, "Steam: Triple: the game frees them, lists right: " .. tostring(bad))
    -- the game's next frame has begun: hands off the lists
    draw("0308", T.triple, "0700", N); o = fire(); game(1)
    local real, looks = readInteger, 0
    readInteger = function(x) if x == IGT then looks = looks + 1; if looks > 1 then return real(x) + 1 end end; return real(x) end
    w32(o + 0xA0, s32(o + 0xA0) + 0x600); st(1); readInteger = real; check(#all(WL) == 1, "Steam: late in a frame: no copies"); w64(o + 0x20, FREE); game(2)
    -- Homing
    local e = 0x142564A50 + 2 * 0x158
    draw("0308", T.homing, "0700", N); w8(e + 0x12, 5); w8(e + 0x118, 50); w32(e + 0xA0, s32(Z + 0xA0) + 90 * 256); w32(e + 0xA4, s32(Z + 0xA4) - 60 * 256)
    o = fire(); local y0 = s32(o + 0xA4); game(10); check(s32(o + 0xA4) < y0 - 0x800, "Steam: Homing: turns to the enemy"); w8(e + 0x12, 0); w64(o + 0x20, FREE); game(2)
    for k, x in pairs({ [0] = 0x141CA04A0, 0x141CA06F8, 0x141CA038C, 0x141CA87F8, 0x141CA1D58 }) do w8(x + 0x137, k); w8(x + 0x1CA, k & 1) end
    w8(0x141CA0274 + 0x1CA, 15)                          -- also holds shield 0, but crashes the game
    -- Floating shields. The weapon's colors come over the shield's: not taken, loaded again
    over = 2; draw("0308", N, "0403", T.barrier); game(10)
    local sh = all(WL)[1]; check(#all(WL) == 1 and sh and r32(SLOTS + 32 * r8(sh + 0x3B)) == 0x2460621F, "Steam: a shield's own colors, not the weapon's")
    over = 99; draw("0701", N, "0403", T.barrier); game(10); sh = all(WL)[1]
    check(#all(WL) == 1 and r32(SLOTS + 32 * r8(sh + 0x3B)) == 0x2460621F, "Steam: a shield's colors are remembered")
    draw("0701", N, "0402", T.barrier); game(30); check(#all(WL) == 1 and not bad, "Steam: colors never right: a shield all the same"); over = 0
    draw("0308", N, "0308", N); game(40)
    local foe = make(EL); w64(foe + 0x20, 0); w8(foe + 0x3B, 9)
    draw("0308", N, "0402", T.barrier); game(10); sh = all(WL)[1]
    check(sh and r8(sh + 0x3B) == 14, "Steam: a shield keeps away from the colors of what is on the screen")
    w64(foe + 0x20, FREE); draw("0308", N, "0308", N); game(40); draw("0308", N, "0402", T.barrier); game(10); sh = all(WL)[1]
    check(sh and r8(sh + 0x3B) == 9, "Steam: else its usual color row")
    for item = 0, 4 do
      draw("0308", N, "040" .. item, T.barrier); game(6); t = all(WL)
      check(#t == 1 and r8(t[1] + 0x1F) == item or #t == 1 and r8(t[1] + 0x18) == 1, "Steam: Barrier: one object for shield " .. item)
      check(r64(t[1] + 0x20) == NOP and r64(t[1] + 0x128) == Z and r16(t[1] + 0x36) == 0x181 and r8(t[1] + 0x13) & 4 == 4, "Steam: Barrier: held by the script " .. item)
      check(s32(t[1] + 0xA0) == s32(Z + 0xA0) + 17 * 256, "Steam: Barrier: in front of Zero")
    end
    draw("0308", N, "0700", N); game(3); check(#all(WL) == 0 and not bad, "Steam: Barrier: a new draw ends it: " .. tostring(bad))
    -- Carpet: 200 x 100 empty blocks
    local KINDS = 0x07F7164C
    w16(0x1425E8E20, 200); for i = 0, 20000 do w16(0x1425E8E24 + 2 * i, 0) end; w32(KINDS, 0); w64(0x1425E87E0, KINDS); w32(0x1425E8804, 0x18000)
    draw("0308", N, "0402", T.carpet); game(6); w8(Z + 0x154, 1); game(2)
    local fl = all(SL)[1]; check(fl and r8(fl + 0x11) == 0xFF and r16(fl + 0x40) == 0x8001 and r8(fl + 0x13) == 0x10 and r64(fl + 0x58) == fl + 0x140, "Steam: Carpet: R makes a floor")
    if fl then
      local function ride(k) for _ = 1, k do w32(Z + 0xA0, r32(fl + 0xA0)); w32(Z + 0xA4, r32(fl + 0xA4)); game(1) end end
      local x0, h0 = s32(fl + 0xA0), nil; ride(40); check(s32(fl + 0xA0) > x0 + 60 * 256, "Steam: Carpet: flies")
      h0 = s32(fl + 0xA4); w16(Z + 0x250, 0x40); ride(10); check(s32(fl + 0xA4) == h0 - 10 * 256, "Steam: Carpet: up")
      h0 = s32(fl + 0xA4); w16(Z + 0x250, 0x80); ride(10); check(s32(fl + 0xA4) == h0 + 10 * 256, "Steam: Carpet: down"); w16(Z + 0x250, 0)
      check(r64(all(WL)[1] + 0x68) == 0x140506E40, "Steam: Carpet: the shield lies on it, drawn turned")
      w8(Z + 0x154, 0); game(3); check(#all(SL) == 0, "Steam: Carpet: R takes it back")
    end
    -- Recoil
    draw("0402", T.recoil, "0308", N); w8(Z + 0x174, 3); o = make(WL); w8(o + 0x11, 2); w8(o + 0x12, 0x1F); w8(o + 0x18, 1); w64(o + 0x20, 0x140450B70); w64(o + 0xC8, 0x141D1E370)
    game(3); t = all(WL); check(#t == 2 and r32(t[2] + 0x150) == 0x08010000 and r64(t[2] + 0xC8) == t[2] + 0x150, "Steam: Recoil: a parry object")
    game(12); check(#all(WL) == 1, "Steam: Recoil: gone after the first frames"); w64(o + 0x20, FREE); game(3)
    -- R turns off, box off: nothing of ours stays
    draw("0308", N, "0400", T.barrier); game(5); rec.OnDeactivate(rec, false)
    check(r64(all(WL)[1] + 0x20) == FREE, "Steam: switched off: the shield goes"); rec.OnActivate(rec, false); game(3)
    check(not bad, "Steam: visible traits: the lists are right in every frame: " .. tostring(bad))
    -- Traits with pictures and sizes. Picture memory: the owner's pointer at +50, sprites 400000 further
    local VR = 0x30400000
    w64(0x142A00A40, 0x37B9A6D0); w64(0x37B9A6D0 + 0x50, 0x30000000)
    local function picture(tile, v) for i = 0, 0xBFC, 4 do w32(VR + tile * 128 + i, v + i) end end
    local function has(tile, v) for i = 0, 0xBFC, 4 do if r32(VR + tile * 128 + i) ~= v + i then return false end end return true end
    local DEFS = 0x141D21400; w32(DEFS, 0x08010000); for i = 0, 6, 2 do w16(DEFS + 16 + i, ({ [0] = 0x1000, 0, 0xF000, 0, 0x2000, 0, 0x1800 })[i]) end
    local function swing(kind)
      w8(Z + 0x174, 3); w8(Z + 0x12, 0x1B); local x = make(WL)
      w8(x + 0x10, 1); w8(x + 0x11, 0x15); w8(x + 0x12, 0x1F); w8(x + 0x18, 1); w64(x + 0x20, 0x140463770); w64(x + 0x78, x + 0xA0); w64(x + 0xC8, DEFS)
      w32(x + 0x80, 0x1000); w32(x + 0x84, 0x10282B); w64(x + 0x68, 0x140505AB0); w8(x + 0x3A, 1); w8(x + 0x3B, 1); w8(x + 0xC0, kind); w16(x + 0x8A, kind)
      w32(x + 0xA0, r32(Z + 0xA0)); w32(x + 0xA4, r32(Z + 0xA4)); w16(x + 0x11E, 0); return x
    end
    local function over_with(x) w64(x + 0x20, FREE); w8(Z + 0x174, 1); game(40) end
    picture(0, 0x1000); picture(0x2B, 0x5000)
    draw("0701", T.wave, "0308", N); o = swing(5); game(6); t = all(WL)
    check(#t == 2 and r64(t[2] + 0x20) == 0x140507A3B, "Steam: Wave: a copy of the slash (" .. #t .. ")")
    local wt = r32(t[2] + 0x84) & 0x3FF
    check((wt == 0x3A0 or wt == 0x3CB) and has(wt, 0x5000), "Steam: Wave: with its own picture")
    local wx = s32(t[2] + 0xA0); game(3); check(s32(t[2] + 0xA0) == wx + 3 * 5 * 256, "Steam: Wave: flies")
    check(r8(t[2] + 0x11F) == 4 and r8(t[2] + 0x11E) == 1, "Steam: Wave: half the damage"); over_with(o); check(#all(WL) == 0, "Steam: Wave: gone")
    -- with the sheets the game has: the crescent and the flying Zero
    local MOVE = 0x9B2E0000
    w32(0x02233624 + MOVE, 0x00010038); w32(0x02233628 + MOVE, 0x0102003C); w32(0x022329F8 + MOVE, 0x87654321)
    draw("0701", T.wave, "0308", N); o = swing(5); w64(o + 0x70, 0x0225D2D4 + MOVE); game(6); t = all(WL)
    check(#t >= 2 and r64(t[2] + 0x70) == 0x02233624 + MOVE and r16(t[2] + 0x8A) == 9 and r32(VR + (r32(t[2] + 0x84) & 0x3FF) * 128) == 0x87654321 and r8(t[2] + 0x3D) == 0x14, "Steam: Wave: the crescent")
    check(r64(t[2] + 0xC8) == t[2] + 0x150 and r16(t[2] + 0x150 + 22) == 46 * 256 and r8(t[2] + 0x11F) == 4, "Steam: Wave: its hit area, half the damage")
    over_with(o); check(#all(WL) == 0, "Steam: Wave: the crescent is gone")
    draw("0600", T.wave, "0308", N); o = swing(5); w8(o + 0x12, 0x5F); game(6); t = all(WL)
    check(#t == 3 and r8(t[2] + 0x12) & 5 == 1 and r64(t[2] + 0x20) == 0x140507A3B, "Steam: Wave: rod and Zero fly (" .. #t .. ")")
    local z1, z2 = t[2], t[3]; w64(z1 + 0xE0, 0x142564A50); w64(z2 + 0xE0, 0x142564A50); game(1)
    check(r64(z2 + 0x20) ~= 0x140507A3B and r64(z1 + 0x68) ~= 0 and r64(z2 + 0x68) ~= 0, "Steam: an ended copy in a slot never used before keeps a draw function (0 stops the game)")
    over_with(o); check(#all(WL) == 0 and not bad, "Steam: Wave: gone, lists right")
    draw("0701", T.spin, "0308", N); o = swing(6); game(8); t = all(WL)
    check(#t == 2 and r64(t[2] + 0x68) == 0x140506E40 and r8(t[2] + 0x12) & 0x40 ~= 0 and r8(t[2] + 0x13) & 1 == 1 and r16(t[2] + 0x8C) == 0x100 and r8(t[2] + 0x3C) ~= 0, "Steam: Spin: drawn turned")
    over_with(o); check(#all(WL) == 0, "Steam: Spin: gone")
    draw("0701", T.giant, "0308", N); o = swing(7); game(4)
    check(r64(o + 0x68) == 0x140506E40 and r16(o + 0x8C) == 384 and r16(o + 0x8E) == 384 and r32(o + 0x80) == 0x1300, "Steam: Giant: drawn larger")
    local big = nil; for _, x in ipairs(all(WL)) do local d = r64(x + 0xC8); if x ~= o and d ~= DEFS then big = d end end
    check(big and r32(big) == 0x10010000 and r16(big + 20) == 0x3000 and r16(big + 16) == 0x1800, "Steam: Giant: larger hit area")
    w8(o + 0x18, 2); game(2); check(r64(o + 0x68) == 0x140505AB0 and r32(o + 0x80) == 0x1000, "Steam: Giant: the slot as it was"); over_with(o); check(#all(WL) == 0, "Steam: Giant: gone")
    draw("0701", T.gemini, "0308", N); w32(SLOTS + 32 + 4, 0x7FFF0010); o = swing(8); game(27); t = all(WL)
    check(#t == 3, "Steam: Gemini: Zero and the weapon again (" .. #t .. ")")
    if #t == 3 then
      local z, b = t[2], t[3]; if r8(z + 0x3A) == 4 then z, b = b, z end
      check(r32(z + 0x84) & 0x3FF == 0x3CB and has(0x3CB, 0x1000) and r8(z + 0x3A) == 6 and r8(z + 0x12) & 4 == 0, "Steam: Gemini: Zero's picture in the shadow's color")
      check(r32(b + 0x84) & 0x3FF == 0x3A0 and has(0x3A0, 0x5000) and r8(b + 0x3A) == 9 and r64(b + 0x78) == b + 0xA0 and r8(b + 0x11F) == 4, "Steam: Gemini: the weapon in red, half the damage")
      check(r16(SLOTS + 9 * 32 + 6) & 31 > 20, "Steam: Gemini: its red colors")
    end
    over_with(o); game(10); check(#all(WL) == 0 and not bad, "Steam: Gemini: gone, lists right: " .. tostring(bad))
    draw("0308", N, "0402", T.giant3); game(8); t = all(WL); local g3 = nil
    for _, x in ipairs(t) do if r8(x + 0x12) & 1 == 1 then g3 = x end end
    check(#t == 2 and g3 and r16(g3 + 0x8C) == 512 and r64(g3 + 0xC8) >> 16 == 0x14254 and r8(g3 + 0x12) & 0x40 ~= 0, "Steam: Giant shield"); draw("0308", N, "0308", N); game(3)
    -- Carpet at full speed: shadows and dust
    local FL, FP = 0x14251F040, 0x142568140
    local function effects() local n, x = {}, r64(FL + 0x20); while x ~= FL + 0x20 and #n < 70 do n[#n + 1] = x; x = r64(x) end return n end
    w64(FL, FP); w16(FL + 8, 5); w16(FL + 0xA, 0xE8); w16(FL + 0xC, 64); w16(FL + 0xE, 63); w64(FL + 0x18, FP + 0xE8); w64(FL + 0x20, FP); w64(FL + 0x28, FP)
    for i = 1, 63 do w64(FP + i * 0xE8, i < 63 and FP + (i + 1) * 0xE8 or 0); w8(FP + i * 0xE8 + 0x30, 0x40 + i) end
    w64(FP, FL + 0x20); w64(FP + 8, FL + 0x20); w64(FP + 0x20, 0x140125780); w64(FP + 0x70, 0x7EFCAC0); w64(FP + 0xB8, 0x7EFD024)
    w8(Z + 0x154, 0); draw("0308", N, "0402", T.carpet); game(8); w8(Z + 0x154, 1); game(2); fl = all(SL)[1]
    check(fl ~= nil, "Steam: Carpet again")
    if fl then
      for _ = 1, 60 do w32(Z + 0xA0, r32(fl + 0xA0)); w32(Z + 0xA4, r32(fl + 0xA4)); game(1) end
      check(#all(WL) == 5, "Steam: Carpet: three shadows and what hits (" .. #all(WL) .. ")")
      local e = effects(); local d = e[2]
      check(d and r64(d + 0x20) == 0x1401287D0 and r64(d + 0x70) == 0x7EFCAC0 and r64(d + 0xB8) == 0x7EFD024 and r64(d + 0x78) == d + 0xA0
        and r8(d + 0x30) > 0x40 and r8(d + 0x1C) == 1 and r32(d + 0x84) == 0x10889F and r8(d + 0x3B) == 8 and r8(d + 0x3D) == 1, "Steam: Carpet: dust as the game makes it")
      w8(Z + 0x154, 0); game(4); check(#all(SL) == 0 and #all(WL) == 1 and not bad, "Steam: Carpet: shadows gone")
    end
    -- Card Key: the pictures lie as on the DS, 5C8C4A0 further
    draw("0608", N, "0700", N); Z4DD.shuffle_pick = function() return weapon("0312") end; S.shuffles = 0
    w32(0x224E368 + 0x5C8C4A0, 0x24681357); w32(0x224E6A8 + 0x5C8C4A0, 0x12340BCD)
    w8(Z + 0x174, 3); w16(Z + 0xC2, 2); o = make(WL); w8(o + 0x10, 1); w8(o + 0x11, 0x30); w8(o + 0x12, 0x1F); w8(o + 0x18, 1); w8(o + 0x19, 1); w64(o + 0x20, 0x140463000); w64(o + 0x70, 0x0225FC8C + 0x5C8C4A0)
    local n0 = #effects(); game(14); local ef = effects(); local hd = ef[#ef]
    check(S.shuffles == 1 and S.pair[2].id == "0312" and #ef == n0 + 2, "Steam: Card Key: a new weapon, two pictures")
    check(hd and r64(hd + 0x70) == 0x0225D2D4 + 0x5C8C4A0 and r16(hd + 0x8A) == 0x4F and r8(hd + 0x12) & 1 == 1 and r64(hd + 0x78) == hd + 0xA0, "Steam: Card Key: the weapon in his hand")
    check(r32(VR + ((r32(hd + 0x84) & 0x3FF) + 7) * 128) == 0x24681357 and r32(SLOTS + 32 * (r32(hd + 0x84) >> 12 & 15)) == 0x12340BCD, "Steam: Card Key: its picture and colors")
    w64(o + 0x20, FREE); w8(Z + 0x174, 1); game(8); check(r64(hd + 0x20) == FREE and not bad, "Steam: Card Key: gone with the arm"); Z4DD.shuffle_pick = nil
    -- which traits
    local ok = { wave = 1, gemini = 1, spin = 1, giant = 1, rgb = 1, homing = 1, triple = 1, orbit = 1, reflect = 1, recoil = 1, barrier = 1, carpet = 1, heavy = 1, rapid = 1, wild = 1, thunder = 1, fire = 1, ice = 1, [""] = 1 }
    local wrong = nil
    for _, w in ipairs(Z4DD.pool) do local sum = 0
      for _, q in ipairs(Z4DD.trait_odds(w)) do sum = sum + q[2]; if q[2] > 0 and not ok[q[1].id] then wrong = w.id .. " " .. q[1].id end end
      if sum ~= 100 then wrong = w.id .. " sum " .. sum end end
    check(not wrong, "Steam: all visible traits: " .. tostring(wrong))
    S = Z4DD.state; draw("0308", N, "0308", N); w64(WL + 0x20, 0); w8(Z + 0x174, 1); shot("0308", T.ice)      -- the tests below use the slots without a list
  end
  -- colors: every copy in the sprite data changes, and changes back
  local own = {}; for i = 1, 30 do own[i] = i % 2 == 1 and 0x40 + i or 0x21 end
  local copies = { SPR - 0x15000, SPR - 0x2C }
  local function put(b) for i, v in ipairs(own) do w8(b + i - 1, v) end end
  local function same(b) for i, v in ipairs(own) do if r8(b + i - 1) ~= v then return false end end return true end
  for _, c in ipairs(copies) do put(c) end
  put(SLOTS + 2 * 32 + 2)
  w8(a + 0x3B, 2); w64(a + 0x70, SPR)
  st(1); check(same(copies[1]), "Steam: colors are searched only during an attack")
  w8(Z + 0x174, 3); st(8)
  check(not same(copies[1]) and not same(copies[2]), "Steam: all color copies tinted")
  check(r32(SLOTS + 2 * 32 + 4) == r32(copies[1] + 2) and r32(copies[1] + 2) ~= 0x00214321, "Steam: the first attack with a weapon is tinted too")
  S.traits = { N, N }; st(1)
  check(same(copies[1]) and same(copies[2]), "Steam: own colors back without a trait")
  check(same(SLOTS + 2 * 32 + 2), "Steam: own colors back on the screen too")
  S.traits = { Z4DD.traits.fire, Z4DD.traits.fire }; st(1)
  check(not same(copies[1]), "Steam: a known weapon is tinted at once")
  S.traits = { Z4DD.traits.rgb, Z4DD.traits.rgb }; st(4)      -- the picture stays: its colors on the screen must change too
  local colors, last = 0, nil
  for _ = 1, 30 do
    st(2); local c = r32(SLOTS + 2 * 32 + 4); if c ~= last then colors, last = colors + 1, c end
  end
  check(colors >= 12 and r32(SLOTS + 2 * 32 + 4) == r32(copies[1] + 2), "Steam: RGB: the colors on the screen change (" .. colors .. ")")
  S.traits = { Z4DD.traits.fire, Z4DD.traits.fire }; st(1)
  w8(copies[2], 0x99)                                 -- other data was loaded there
  rec.OnDeactivate(rec, false)
  check(same(copies[1]) and r8(copies[2]) == 0x99, "Steam: switched off: own colors back, other data untouched")
  rec.OnActivate(rec, false)
  w8(STAGE, 0x11); st(3); check(r8(Z + 0x130) == 0x20, "Steam: base refill")
  w64(0x142A00A40, 0x150000000); w64(0x150000050, 0x160000000)
  test_numbers("Steam", { UNIT = 8, LIST = 0x14251F040, POOL = 0x142568140, SIZE = 0xE8, HEAD = 0x20, UID = 0x30, COLORS = SLOTS, WEAK = 0x141C9BCA0,
    ENEMY = 0x142564A50 + 3 * 0x158, ATTACK = W + 7 * 0x198, ARMOR = 0x141800000, ZERO = Z, RULES = 0x1423FEDDC, CAMERA_Y = 0x1425E8804, GMODE = GM, MESSAGE = 0x1426377F0,
    FLAGS = 0x12, BODY = 0xC8, OPPONENT = 0xE0, STATUS = 0xF4, HP = 0x118, DAMAGE = 0x11F, X = 0xA0, UPDATE = 0x20, DRAW = 0x68, SPRITES = 0x70, DRAW_AT = 0x78, SHAPE = 0x80,
    NOP = 0x140507A3B, FREE_FN = 0x140507A10, DRAW_FN = 0x140505AB0, PICTURES = 0x160400000, TILE = 128 }, st)
  rec.OnDeactivate(rec, false); check(next(Z4DD.numbers.shown) == nil, "Steam numbers: gone when the box is unticked"); rec.OnActivate(rec, false); st(3)
  -- another game of the collection, or no game
  w8(W + 0x10, 0); writes = {}; st(50); check(next(writes) == nil and S.scene == "waiting", "Steam: Zero 1-3: nothing written")
  pid = 0; now = now + 2000; st(2); check(next(writes) == nil, "Steam: game closed: nothing written")
  pid = 98; now = now + 2000; w8(W + 0x10, 1); st(3)
  check(opened == 98 and next(writes) ~= nil, "Steam: game started again: goes on")
  check(not from_worker, "Steam: the game is opened from Cheat Engine's window thread only")
  for _, n in ipairs({ "readBytes", "writeBytes", "readInteger", "readSmallInteger", "getProcessIDFromProcessName",
    "getOpenedProcessID", "openProcess", "getTickCount", "getAddressSafe", "getMainForm", "getAddressList",
    "createTimer", "createThread" }) do _G[n] = nil end
end
os.remove(tmp .. "/test_log_ce.txt")
clear_hosts()

---------------------------------------------------------------- other ROMs
game_reset()
set_game("B4ZP")                                 -- e.g. the European Mega Man Zero 4
load_mgba({ STREAM_FILE = "" })
writes = {}
step(10)
check(next(writes) == nil, "other game code: nothing written")
set_game("B4ZJ"); step(2)
check(holding(Z4DD.state.pair[Z4DD.state.slot]), "right game code again: randomizer runs")

game_reset()
set_game("B4ZE")                                 -- US Mega Man Zero 4: same addresses
load_mgba({ STREAM_FILE = "" })
step(3)
check(holding(Z4DD.state.pair[Z4DD.state.slot]), "US game code B4ZE: randomizer runs")

---------------------------------------------------------------- hold Start: scenes run faster
do
  game_reset(); set_game("B4ZJ"); load_mgba({ STREAM_FILE = "" }); step(3)
  local PAD, RUN, BOX, CMD, TEXT = 0x02000760, 0x0202E920, 0x0202F388, 0x08840000, 0x08870000
  local function scene(step_no, n, text)
    TEXT = TEXT + 0x100
    w8(RUN + 2, 1); w32(RUN + 0x0C, CMD); w32(RUN + 0xD4, 0); w32(CMD, 0x0217)
    w32(BOX + 0x0C, 1 | step_no << 8); w32(BOX + 0x10, n); w32(BOX + 0x1C, TEXT); w32(BOX + 0x20, TEXT + 3)
    for i, c in ipairs(text or { 1, 2, 0xFE, 3, 0xFF }) do w8(TEXT + i - 1, c) end
  end
  w32(PAD, 8); scene(3, 0); step(4); scene(3, 0); w32(RUN + 0xD4, 60); step(1)
  check(r32(RUN + 0xD4) == 1, "Start held: a wait ends")
  check(r8(BOX + 0x0D) == 5 and r32(BOX + 0x20) == 0, "Start held: the message closes, no more pages")
  w32(BOX + 0x20, TEXT - 0x1000); step(1); check(r32(BOX + 0x20) == TEXT - 0x1000, "Start held: another message waiting as the next page stays (the save question)")
  step(2); check(r32(RUN + 0xD4) == 1, "Start held: a wait never becomes 0")
  w32(RUN + 0xD4, 60); w32(RUN + 0x148, 0x10); step(1); check(r32(RUN + 0xD4) == 60, "Start held: full waits while the scene presses buttons for Zero")
  w32(RUN + 0x148, 0x8000); w32(0x02036654, r32(0x02036654) + 256); step(1); check(r32(RUN + 0xD4) == 60, "Start held: full waits while Zero moves")
  step(3); check(r32(RUN + 0xD4) == 60, "Start held: standing for a moment (top of a jump) is not enough")
  step(1); check(r32(RUN + 0xD4) == 1, "Start held: shorter again when he stands")
  w32(RUN + 0xD4, 60); w32(RUN + 0x148, 0x8080); step(5); check(r32(RUN + 0xD4) == 1, "Start held: ducking is standing still")
  w32(RUN + 0x148, 0x8000); w32(RUN + 0x144, 0x00050004); step(1); check(r32(RUN + 0x144) == 0x400004, "Start held: a fade goes to its last step")
  w32(RUN + 0x144, 0); step(1); check(r32(RUN + 0x144) == 0, "Start held: no fade, nothing written")
  do                                               -- an alarm, then a fade to black
    local C = 0x08841000
    scene(3, 0); w32(C, 0x0101); w32(C + 8, 0x011B); w32(C + 16, 0x0214); w32(RUN + 0x0C, C); step(1)
    w32(RUN + 0x0C, C + 16); w32(RUN + 0xD4, 15); step(1); check(r32(RUN + 0xD4) == 15, "Start held: after an alarm, the fade to black keeps its wait")
    w32(RUN + 0xD4, 1); step(1); check(r32(RUN + 0xD4) == 3, "Start held: ... and waits until the alarm is over")
    step(75); check(r32(RUN + 0xD4) == 1, "Start held: ... then goes on")
    w32(RUN + 0x0C, C); step(1); w32(C + 16, 0x0114); w32(RUN + 0x0C, C + 16); w32(RUN + 0xD4, 15); step(1)
    check(r32(RUN + 0xD4) == 1, "Start held: an alarm does not hold other fades")
  end
  scene(3, 0); w32(CMD, 0x0725); w32(RUN + 0xD0, 1); step(1); check(r32(RUN + 0xD0) == 1, "Start held: a picture's first frame is left alone")
  w32(RUN + 0xD0, 2); step(1); check(r32(RUN + 0xD0) == 0xBE, "Start held: a picture's clock stops before its exact frame")
  w32(RUN + 0xD0, 0xBF); step(1); check(r32(RUN + 0xD0) == 0xBF, "Start held: ... and goes on by itself from there")
  w32(CMD, 0x0A25); w32(RUN + 0xD0, 0x20); step(1); check(r32(RUN + 0xD0) == 0x18E, "Start held: an ending picture goes to its fade")
  w32(RUN + 0xD0, 0x192); step(1); check(r32(RUN + 0xD0) == 0x1AE, "Start held: ... and then to its end")
  do
    local B = 0x03007000
    w32(CMD, 0x0016); w32(RUN + 0x154, B); w8(B + 9, 14); w32(B + 0x0C, 1); w32(B + 0x10, 0)
    step(1); check(r8(B + 0x12) == 0x26, "Start held: the banner's first step ends")
    w8(B + 0x0E, 1); step(1); check(r8(B + 0x12) == 0, "Start held: the banner's second step ends")
    w8(B + 0x10, 4); w8(B + 0x12, 9); step(1); check(r8(B + 0x12) == 9, "Start held: an unknown banner is left alone")
    w8(B + 9, 3); step(1); check(r8(B + 0x12) == 0x9E, "Start held: the stage's title ends")
    w8(B + 0x12, 0x9F); step(1); check(r8(B + 0x12) == 0x9F, "Start held: the title's last frames are left alone")
    w8(B + 0x0C, 2); w8(B + 0x12, 5); step(1); check(r8(B + 0x12) == 5, "Start held: a finished title is left alone")
    w32(RUN + 0x154, 0); w32(CMD, 0x0217)
  end
  scene(3, 0); w8(BOX + 0x0C, 2); step(1); check(r8(BOX + 0x0D) == 5, "Start held: the operator's kind of box, too")
  scene(1, 4); step(1); check(r8(BOX + 0x10) == 0x38 and r8(BOX + 0x0D) == 1, "Start held: the box opens at once")
  scene(6, 0x3C); step(1); check(r8(BOX + 0x10) == 4 and r8(BOX + 0x0D) == 6, "Start held: the box closes at once")
  scene(4, 0, { 1, 0xFE, 0xF6, 1, 0xFF }); step(1)
  check(r8(BOX + 0x0D) == 4 and r32(BOX + 0x20) == TEXT + 3, "Start held: a question waits for the player")
  scene(3, 0); w32(CMD, 0x0101); step(1); check(r8(BOX + 0x0D) == 3, "Start held: other commands leave the message alone")
  scene(3, 0); w32(RUN + 0xD4, 60); w8(RUN + 2, 0); step(1)
  check(r32(RUN + 0xD4) == 60 and r8(BOX + 0x0D) == 3, "Start held without a scene: nothing changed")
  scene(3, 0); w32(RUN + 0xD4, 60); w32(PAD, 1); step(1)
  check(r32(RUN + 0xD4) == 60 and r8(BOX + 0x0D) == 3, "Start not held: the scene runs as in the game")
  w32(PAD, 8); Z4DD.settings.FAST_SCENES = false; step(1)
  check(r32(RUN + 0xD4) == 60 and r8(BOX + 0x0D) == 3, "FAST_SCENES = false: the scene runs as in the game")
end

print(string.format("%d passed, %d failed", passes, fails))
print(fails == 0 and "ALL PASS" or "FAILED")
os.exit(fails == 0 and 0 or 1)
