-- Offline test of lua/steam_keys.lua with a fake Cheat Engine:  lua tests/test_steam_keys.lua [file for the native test]
local pass, fail = 0, 0
local function check(name, ok) if ok then pass = pass + 1 else fail = fail + 1; print("FAIL " .. name) end end
local mem, pid, opened, store = {}, nil, 0, {}
local function setup()
  mem = {}
  local function w(at, n, v) for i = 0, n - 1 do mem[at + i] = v >> (8 * i) & 255 end end
  w(0x140000178, 4, 0x650A33FF); w(0x1400001C0, 4, 0x3DFF000)
  w(0x1429C06D8, 8, 0x20000000); w(0x20000000 + 0x43C, 1, 1)
  for i, v in ipairs { 0x41, 0x8B, 0x46, 0x14, 0x8D, 0x0C, 0x00, 0x0B, 0xC8, 0x8B, 0xD1 } do mem[0x141428ED4 + i - 1] = v end
end
local function live() return pid and opened == pid end
local function num(at, n)
  if not live() then return nil end
  local v = 0
  for i = 0, n - 1 do if not mem[at + i] then return nil end v = v | mem[at + i] << (8 * i) end
  return v
end
function readBytes(at, n, tab)
  if not live() then return nil end
  local t = {}
  for i = 1, n do t[i] = mem[at + i - 1]; if not t[i] then return nil end end
  if tab then return t end
  return table.unpack(t)
end
function writeBytes(at, t) if live() then for i, v in ipairs(t) do assert(v >= 0 and v < 256); mem[at + i - 1] = v end end end
function readInteger(at) return num(at, 4) end
function readQword(at) return num(at, 8) end
function writeInteger(at, v) for i = 0, 3 do mem[at + i] = v >> (8 * i) & 255 end end
function fullAccess() end
local blocks = 0
function allocateMemory(size) blocks = blocks + 1; local at = 0x13FF00000 + blocks * 0x10000; for i = 0, size - 1 do mem[at + i] = 0 end return at end
function getProcessIDFromProcessName(n) assert(n == "MZZXLC.exe"); return pid end
function getOpenedProcessID() return opened end
function openProcess(p) opened = p end
function getMainForm() end
local clock, scans = 0, 0
function getTickCount() return clock end
function AOBScan(hex) scans = scans + 1; assert(hex:sub(1, 12) == "46 6F 6E 74 " and hex:sub(-3) == " 00"); return nil end
-- a canvas without letters
function createBitmap() return { Canvas = { Brush = {}, Font = {}, fillRect = function() end, textOut = function() end,
  getTextWidth = function(s) return 8 * #s end, getTextHeight = function() return 12 end, getPixel = function() return 0 end } } end
function getSettings() return { Value = store } end
local rec = {}
function getAddressList() return { getMemoryRecordByID = function(i) assert(i == 2); return rec end } end
dofile("lua/steam_keys.lua")
local K, G = Z4KEYS, Z4KEYS.game

for t = 0, 1 do
  check("19 different keys, type " .. t, #G.KEYS[t] == K.rows)
  local seen = {}
  for _, k in ipairs(G.KEYS[t]) do check("name / once", K.names[k] and not seen[k]); seen[k] = true end
end
local id = K.map()
for i = 0, 255 do check("no keys: unchanged", id[i + 1] == ((i >= 16 and i <= 18) and 0 or i)) end
local own = { 0x57, 0x53, 0x41, 0x44, 0x4B, 0x4A, 0x4C, 0x55, 0x49, 0x4F, 0x50, 0xA0, 0x1B, 0x51, 0x0D, 0x68, 0x62, 0x64, 0x66 }
for t = 0, 1 do
  local m = K.map(own, G.KEYS[t])
  local mine = {}
  for i, k in ipairs(own) do check("own key " .. i, m[k + 1] == G.KEYS[t][i]); mine[k] = true end
  for _, k in ipairs(G.KEYS[t]) do if not mine[k] then check("old key dead", m[k + 1] == 0) end end
  check("other keys stay (F4)", m[0x74] == 0x73)
end

-- pictures: every cell, new when one of its keys moved
local now = {}
for i = 0, 255 do now[i] = i end
local cells, seen = 0, {}
for y, row in ipairs(G.CELLS) do
  check("8 cells in a row", #row <= 8 and y * 16 <= G.SHEET.ROWS)
  for _, c in ipairs(row) do
    cells = cells + 1
    check("own picture stays", K.cell(c, now) == nil)
    for _, k in ipairs(type(c) == "table" and c or { c }) do
      seen[k] = true
      now[k] = 0x74
      local p = K.cell(c, now)
      check("new picture", p and #p == 4096)
      now[k] = nil
      check("empty key", #K.cell(c, now) == 4096)
      now[k] = k
    end
  end
end
for t = 0, 1 do for _, k in ipairs(G.KEYS[t]) do check("the sheet has every key of the game", seen[k]) end end
check("corner is empty", K.picture { { 10, 10, 53, 53 } }:sub(1, 16) == string.pack("<BBI6I2I2I4", 0, 0, 0, 0x7FEF, 0x780F, 0x55555555))
for vk in pairs(K.names) do now[0x53] = vk; check("picture of " .. vk, vk == 0x53 or #K.cell(0x53, now) == 4096) end

setup(); K.keys = own; K.pictures = true
K.step(); check("no game: waits", K.state == "wait")
pid = 77; K.step()
check("keys work before the pictures are found", K.state == "later" and opened == 77 and scans == 1)
check("jump", mem[G.HOOK] == 0xE9 and mem[G.HOOK + 5] == 0x90 and mem[G.HOOK + 7] == 0x0B)
local block = K.block
check("map of type 2", mem[block + 0x100 + 0x4B] == 0x20 and mem[block + 0x100 + 0x57] == 0x26)
K.step(); check("no second block", blocks == 1)
check("no second search at once", scans == 1)
for i = 1, 30 do clock = clock + 5000; K.step() end
check("the search gives up", scans == 12)
mem[0x20000000 + 0x43C] = 0; K.step()
check("map follows type 1", mem[block + 0x100 + 0x57] == 0x57 and mem[block + 0x100 + 0x4A] == 0x38)
mem[0x20000000 + 0x43C] = 1; K.step()
if arg[1] then
  local f = io.open(arg[1], "wb")
  f:write(string.pack("<I8", block))
  for i = 0, 0xFFF do f:write(string.char(mem[block + i])) end
  f:write(string.char(table.unpack(readBytes(G.HOOK, 7, true))))
  f:close()
end
K.block, K.type, K.pid = nil, nil, nil; K.step()
check("Cheat Engine opened again: same block", K.block == block and blocks == 1)
setup(); pid = 78; K.step()
check("game started again", K.state == "later" and blocks == 2 and mem[K.block + 0x100 + 0x4B] == 0x20)
K.off()
check("off: original code", mem[G.HOOK] == 0x41 and mem[G.HOOK + 6] == 0)
setup(); mem[0x140000178] = 1; K.step()
check("other build: untouched", K.state == "build" and mem[G.HOOK] == 0x41 and blocks == 2)
setup(); mem[G.HOOK + 2] = 0; K.step()
check("other code: untouched", K.state == "build" and mem[G.HOOK] == 0x41)
print(pass .. " passed, " .. fail .. " failed")
os.exit(fail == 0)
