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

local function load_mgba(overrides)
  clear_hosts()
  frame_cb, stop_cb = nil, nil
  emu = {
    read8 = function(self, a) return r8(a) end,
    read32 = function(self, a) return r32(a) end,
    write8 = function(self, a, v) writes[a] = (writes[a] or 0) + 1; w8(a, v) end,
  }
  callbacks = { add = function(self, name, fn)
    if name == "frame" then frame_cb = fn elseif name == "shutdown" then stop_cb = fn end
  end }
  console = { log = function(self, m) end,
    createBuffer = function(self, n) return { clear = function() end, print = function(_, t) end } end }
  script = { dir = tmp }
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
    write_u8 = function(a, v, d) assert(d == "System Bus"); writes[a] = (writes[a] or 0) + 1; w8(a, v) end,
  }
  event = { onframeend = function(fn) frame_cb = fn end, onexit = function(fn) stop_cb = fn end }
  gui = { text = function() screen_lines = screen_lines + 1 end }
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
check(r8(A.TANKS + 3) == 0x00, "Ice Wolf sub-tank given (0xFF -> 0x00)")
check(r8(A.TANKS) == 0xFF and r8(A.TANKS + 2) == 0x20, "no refill outside the base")
w8(A.TANKS + 2, 0x05); w8(A.TANKS + 3, 0x00); w8(A.STAGE, 0x11); step(1)
check(r8(A.TANKS) == 0xFF and r8(A.TANKS + 2) == 0x20 and r8(A.TANKS + 3) == 0x20,
  "base: owned sub-tanks filled, not-owned kept")
check(r8(A.RECIPES) == 0x4F and r8(A.RECIPES + 6) == 0x4F and r8(A.RECIPES + 7) == 0,
  "recipes: low nibble set on 7 bytes")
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
for _ = 1, 200 do seconds(0.1); for i = 1, 2 do seen[S.traits[i].id] = true end end
for _, id in ipairs({ "", "heavy", "swift", "rapid", "wild", "fire", "ice", "thunder" }) do
  check(seen[id], "200 rolls: trait '" .. id .. "' seen")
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
local WOBJ, EOBJ, BOSSOBJ, DEFS = 0x02038110 + 3 * 0xEC, 0x03004B80 + 5 * 0xC4, 0x0203A440, 0x08855000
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
    write_u8 = function(a, v, n) bus(n); writes[a] = (writes[a] or 0) + 1; w8(a, v) end,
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
  Z4DD_OVERRIDES = overrides
  dofile(SCRIPT)
  return D
end

for code, d in pairs({ B6ZJ = 0, B6ZE = 0x1D00 }) do
  local D = load_ds(code, d, { STREAM_FILE = "", PERIOD = 2, TRAITS = true })
  local S, Z = Z4DD.state, D.Z
  local function w(id) for _, x in ipairs(Z4DD.pool) do if x.id == id then return x end end end
  D.step(3)
  check(D.holding(S.pair[1]), code .. ": weapon written")
  check(r8(Z + 0xD1) == S.pair[1].type and r8(Z + 0xEF) == 2 and r8(Z + 0xF6) == 0xFF, code .. ": sub weapon, attack C, ammo")
  check(r8(Z + 0xCF) == 0 and r8(D.RECIPES) == 0x0F, code .. ": free sub-tank and recipes")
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
  w8(D.BOSS + 0xA4, 90); D.step(1); check(r8(D.BOSS + 0xA4) == 60, code .. ": boss invincibility 60")
  w8(Z + 0xCC, 5); D.step(3); check(r8(Z + 0xCC) == 5, code .. ": no sub-tank refill in a stage")
  w8(D.STAGE, 0x11); D.step(3)
  check(r8(Z + 0xCC) == 0x20 and r8(Z + 0xCD) == 0xFF, code .. ": base refills owned sub-tanks only")
  -- Zero 1-3 or the collection's menu: the same memory holds something else
  D.zero4(false); writes = {}; D.step(200)
  check(next(writes) == nil and S.scene == "waiting" and not S.running, code .. ": nothing written while Zero 4 isn't running")
  D.zero4(true); D.step(3); check(D.holding(S.pair[S.slot]), code .. ": back in Zero 4: runs again")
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
  Z4DD_OVERRIDES = { STREAM_FILE = "overlay/z4_stream.js", PERIOD = 2 }
  dofile(SCRIPT)
  check(Z4DD.state.pair == nil, "Steam: nothing starts before the box is ticked")
  rec.OnActivate(rec, false)
  local S = Z4DD.state
  local function st(n, d) for _ = 1, n do w32(IGT, r32(IGT) + (d or 1)); now = now + 17
    if timer.Enabled then timer.OnTimer(timer) end; worker = true; Z4DD.frame(); worker = false end end
  local function holding(w) return r8(Z + 0x134) == w.type and r8(Z + 0x137) == w.item end
  local function weapon(id) for _, x in ipairs(Z4DD.pool) do if x.id == id then return x end end end
  w32(0x140000178, 0x660A33FF); now = now + 5000; wrote = {}; st(3)
  check(next(wrote) == nil, "Steam: another build of the game: nothing written")
  w32(0x140000178, 0x650A33FF); now = now + 5000
  st(3)
  check(holding(S.pair[1]) and r8(Z + 0x135) == S.pair[1].type and r8(Z + 0x15A) == 0xFF, "Steam: weapon, sub weapon, ammo")
  check(wrote[Z + 0x134] == 4, "Steam: weapon type and item in one write")
  check(r8(0x142521654) == 0x0F and r8(Z + 0x133) == 0 and r8(Z + 0x130) == 5, "Steam: recipes, free sub-tank, no refill in a stage")
  check(weapon("0505") == nil and #Z4DD.pool == 53, "Steam: Gear Bomb left out")
  w8(Z + 0x154, 1); st(10); check(S.slot == 2 and holding(S.pair[2]), "Steam: R switches")
  local left = S.remaining; st(5, 2); check(S.remaining == left - 10, "Steam: skipped frames count")
  left = S.remaining; w32(IGT, r32(IGT) - 3000); w8(Z + 0x134, 1); st(3)
  check(S.remaining >= left - 4 and holding(S.pair[2]), "Steam: clock put back by a death: weapon back, countdown goes on")
  -- traits
  local N = Z4DD.normal
  local a = W + 5 * 0x198
  local function shot(id, trait)
    S.pair = { weapon(id), weapon(id) }; S.traits = { trait, trait }; S.remaining = 9999
    w8(a + 0x12, 0); st(40)
    w8(a + 0x10, 1); w8(a + 0x11, 3); w64(a + 0xC8, 0x141D214B0); w8(0x141D214B0 + 3, 6)
    w8(a + 0x11E, 0); w32(a + 0xA8, 0x600); w32(a + 0xAC, 0); w8(a + 0x12, 1); st(1)
  end
  shot("0308", Z4DD.traits.heavy)
  check(r8(a + 0x11F) == 12 and r8(a + 0x11E) & 1 == 1 and r32(a + 0xA8) == 0x300, "Steam: heavy shot")
  shot("0308", Z4DD.traits.ice); check(r8(a + 0x120) == 3, "Steam: ice shot")
  w8(BOSS + 0xFC, 90); st(1); check(r8(BOSS + 0xFC) == 60, "Steam: boss invincibility 60")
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
  S.traits = { N, N }; st(1)
  check(same(copies[1]) and same(copies[2]), "Steam: own colors back without a trait")
  S.traits = { Z4DD.traits.fire, Z4DD.traits.fire }; st(1)
  check(not same(copies[1]), "Steam: a known weapon is tinted at once")
  w8(copies[2], 0x99)                                 -- other data was loaded there
  rec.OnDeactivate(rec, false)
  check(same(copies[1]) and r8(copies[2]) == 0x99, "Steam: switched off: own colors back, other data untouched")
  rec.OnActivate(rec, false)
  w8(STAGE, 0x11); st(3); check(r8(Z + 0x130) == 0x20, "Steam: base refill")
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

print(string.format("%d passed, %d failed", passes, fails))
print(fails == 0 and "ALL PASS" or "FAILED")
os.exit(fails == 0 and 0 or 1)
