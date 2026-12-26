-- Keyboard mapping for the Steam version (Mega Man Zero/ZX Legacy Collection), run from Cheat Engine: box 2 of the table.
-- For all six games and the menus. Memory only: no game file and no save file is changed.
-- The form follows the one of X4 Boost (Append Huang). tools/build_ct.py puts this file into the table behind z4dd.lua.
(function()
if not (readBytes and openProcess and getMainForm) then return end
local K = {}
Z4KEYS = K

---------------------------------------------------------------------- the game: everything that belongs to this program only
-- One routine reads the keyboard for everything, into 256 bits (one per Windows key code) at [r14]. HOOK is where its
-- two ways (DirectInput, GetAsyncKeyState) meet again. After it, Shift/Ctrl/Alt (10-12) are made from the left/right ones.
local G = {
  PROCESS = "MZZXLC.exe",
  BUILD = { { 0x140000178, 0x650A33FF }, { 0x1400001C0, 0x3DFF000 } },
  HOOK = 0x141428ED4,
  OLD = { 0x41, 0x8B, 0x46, 0x14, 0x8D, 0x0C, 0x00 },       -- mov eax,[r14+14] / lea ecx,[rax+rax]
  NEXT = { 0x0B, 0xC8, 0x8B, 0xD1 },
  OPTIONS = 0x1429C06D8, TYPE = 0x43C,                      -- option "Keyboard Type": 1 = "Type 1" (arrows), 0 = "Type 2" (WASD)
  -- rows of the form: Up Down Left Right, A B X Y, LB RB LT RT | Esc Tab Enter, touch cursor Up Down Left Right
  KEYS = {
    [0] = { 0x57, 0x53, 0x41, 0x44, 0x20, 0x38, 0x4A, 0x49, 0x55, 0x4F, 0x37, 0x39, 0x1B, 0x09, 0x0D, 0x26, 0x28, 0x25, 0x27 },
    [1] = { 0x26, 0x28, 0x25, 0x27, 0x20, 0x41, 0x53, 0x58, 0x44, 0x43, 0x46, 0x5A, 0x1B, 0x09, 0x0D, 0x4B, 0xBC, 0x4D, 0xBE },
  },
  -- The key pictures: one sheet (Direct3D 9, DXT5, 512 x 512) with cells of 64 x 64.
  SHEET = { NAME = "Font\\IconFont\\btn_icon_pcb_00_ID_HQ", NAME_AT = 0x0C, KIND = 0x141A9F290, OBJECT = 0xE0,
    OBJECT_KIND = 0x141AA16C0, SIZE = 0x30, SIZE_IS = 0x02000200, FORMAT = 0x40, FORMAT_IS = 0x35545844, TEXTURE = 0x48,
    PITCH = 2048, ROWS = 80 },                              -- rows of 4 x 4 blocks in use
  -- Cells: row by row; a list = several small keys in one picture
  CELLS = {
    { 0x57, 0x41, 0x53, 0x44, { 0x57, 0x41, 0x53, 0x44 }, { 0x57, 0x53, tall = true }, { 0x41, 0x44 } },
    { 0x26, 0x25, 0x27, 0x28, { 0x26, 0x25, 0x28, 0x27 }, { 0x26, 0x28, tall = true }, { 0x25, 0x27 } },
    { 0x4B, 0x4D, 0xBC, 0xBE, { 0x4B, 0x4D, 0xBC, 0xBE }, { 0x4B, 0xBC, tall = true }, { 0x4D, 0xBE } },
    { 0x49, 0x4A, 0x55, 0x4F, 0x5A, 0x58, 0x43, 0x46 },
    { 0x37, 0x38, 0x39, 0x1B, 0x20, 0x09, 0x0D },
  },
}
local ROWS, BASIC, START = 19, 12, G.KEYS[1]                -- START: "My own keys" before the player changes them

---------------------------------------------------------------------- the map
local NAME = { [8]="Back",[9]="Tab",[0x0D]="Enter",[0x1B]="Esc",[0x20]="Space",[0x25]="Left",[0x26]="Up",[0x27]="Right",[0x28]="Down",
  [0x14]="Caps",[0x21]="Page Up",[0x22]="Page Down",[0x23]="End",[0x24]="Home",[0x2D]="Ins",[0x2E]="Del",
  [0x6A]="Num *",[0x6B]="Num +",[0x6D]="Num -",[0x6E]="Num .",[0x6F]="Num /",
  [0xA0]="L Shift",[0xA1]="R Shift",[0xA2]="L Ctrl",[0xA3]="R Ctrl",[0xA4]="L Alt",[0xA5]="R Alt",
  [0xBA]=";",[0xBB]="=",[0xBC]=",",[0xBD]="-",[0xBE]=".",[0xBF]="/",[0xC0]="`",[0xDB]="[",[0xDC]="\\",[0xDD]="]",[0xDE]="'" }
for i = 0x30, 0x5A do if i <= 0x39 or i >= 0x41 then NAME[i] = string.char(i) end end
for i = 0, 9 do NAME[0x60 + i] = "Num " .. i end
for i = 1, 12 do if i ~= 10 then NAME[0x6F + i] = "F" .. i end end

-- map[key + 1] = the key the game sees, 0 = none. keys = nil: the game's own keys.
function K.map(keys, game)
  local t = {}
  for i = 0, 255 do t[i + 1] = i end
  if keys then
    for _, k in ipairs(game) do t[k + 1] = 0 end            -- the old key stops working ...
    for i, k in ipairs(game) do t[keys[i] + 1] = k end      -- ... unless it has a new action
  end
  t[0x11], t[0x12], t[0x13] = 0, 0, 0                       -- Shift, Ctrl, Alt: the game makes them from left / right
  return t
end
local function double(keys)
  local seen, bad = {}, {}
  for i, v in ipairs(keys) do if seen[v] then bad[i], bad[seen[v]] = true, true end seen[v] = i end
  return bad
end

---------------------------------------------------------------------- drawing keys (after X4 Boost's)
-- One picture of 64 x 64 dots as DXT5. In the game's sheet alpha = brightness, green = visible, red = blue = 123.
-- key = { x0, y0, x1, y1, text = { lines } or arrow = 1 up, 2 down, 3 left, 4 right }; neither = an empty key
local canvas
local function letters(keys)                                -- brightness of the letters, 0..255
  canvas = canvas or createBitmap(64, 64)
  local c = canvas.Canvas
  c.Brush.Style, c.Brush.Color = "bsSolid", 0
  c.fillRect(0, 0, 64, 64)
  c.Font.Name, c.Font.Style, c.Font.Color, c.Font.Quality = "Arial", "[fsBold]", 0xFFFFFF, "fqAntialiased"
  for _, q in ipairs(keys) do
    if q.text then
      local lines, size, room = q.text, q[4] - q[2] + 1, (q[3] - q[1] + 1) * 7 // 10
      local px = #lines > 1 and 16 or size * 3 // 5
      local function widest()
        local w = 0
        for _, s in ipairs(lines) do w = math.max(w, c.getTextWidth(s)) end
        return w
      end
      repeat c.Font.Height = -px; px = px - 1 until widest() <= room or px < 8
      local h = c.getTextHeight("X") - (#lines > 1 and 3 or 0)
      c.Brush.Style = "bsClear"
      local y = q[2] + size * 45 // 100 - h * #lines // 2
      for i, s in ipairs(lines) do c.textOut((q[1] + q[3] + 1) // 2 - c.getTextWidth(s) // 2, y + (i - 1) * h, s) end
    end
  end
  return function(x, y) return (c.getPixel(x, y) >> 8) & 255 end
end
local function arrow_ink(q, x, y)                           -- how much of the dot is inside the arrow, 0..1
  local size = q[3] - q[1] + 1
  local cx, cy, b, d, n = (q[1] + q[3] + 1) / 2, q[2] + size * 0.44, size * 0.23, size * 0.18, 0
  for i = 1, 7, 2 do
    for j = 1, 7, 2 do
      local u, v = x + i / 8 - cx, y + j / 8 - cy
      if q.arrow > 2 then u, v = v, u end                   -- v = along the arrow, u = across
      if q.arrow % 2 == 0 then v = -v end
      if v >= -d and v <= d and math.abs(u) <= b * (v + d) / (2 * d) then n = n + 1 end
    end
  end
  return n / 16
end
local function inside(x, y, x0, y0, x1, y1, r)              -- how much of the dot is inside a rounded box, 0..1
  local dx, dy = math.max(x0 + r - x, x - (x1 - r), 0), math.max(y0 + r - y, y - (y1 - r), 0)
  return math.max(0, math.min(1, r + 0.5 - math.sqrt(dx * dx + dy * dy)))
end
function K.picture(keys)
  local ink, light, seen = letters(keys), {}, {}
  for i = 1, 4096 do light[i], seen[i] = 0, 0 end
  for _, q in ipairs(keys) do
    local x0, y0, x1, y1 = table.unpack(q)
    local small = y1 - y0 < 34
    local rim, lip = small and 1 or 2, small and 3 or 7
    local low = y1 - rim - 1 - lip
    for y = y0, y1 do
      for x = x0, x1 do
        local at, vis = y * 64 + x + 1, inside(x, y, x0, y0, x1, y1, small and 3 or 5)
        local v = 169 * (1 - inside(x, y, x0 + rim, y0 + rim, x1 - rim, y1 - rim, small and 2 or 4))
        v = math.max(v, 33 * inside(x, y, x0 + rim + 1, y0 + rim + 1, x1 - rim - 1, y1 - rim - 1, 3))
        local face = inside(x, y, x0 + rim + 2, y0 + rim + 1, x1 - rim - 2, low, 3)
        v = v + (60 + 18 * (y - y0) / (low - y0) - v) * face
        if q.arrow then v = v + (255 - v) * arrow_ink(q, x, y) end
        if vis > seen[at] then seen[at] = vis end
        light[at] = math.max(light[at], v)
      end
    end
  end
  for y = 0, 63 do
    for x = 0, 63 do local at = y * 64 + x + 1; light[at] = math.floor(light[at] + (255 - light[at]) * ink(x, y) / 255 + 0.5) end
  end
  local out = {}
  for by = 0, 60, 4 do
    for bx = 1, 61, 4 do
      local hi, lo, a, g = 0, 255, 0, 0
      for i = 0, 15 do local v = light[(by + i // 4) * 64 + bx + i % 4]; hi, lo = math.max(hi, v), math.min(lo, v) end
      for i = 0, 15 do
        local at = (by + i // 4) * 64 + bx + i % 4
        if hi > lo then
          local n = math.floor((hi - light[at]) * 7 / (hi - lo) + 0.5)
          a = a | (n == 0 and 0 or n == 7 and 1 or n + 1) << (3 * i)
        end
        local n = math.floor((1 - seen[at]) * 3 + 0.5)
        g = g | (n == 0 and 0 or n == 3 and 1 or n + 1) << (2 * i)
      end
      out[#out + 1] = string.pack("<BBI6I2I2I4", hi, lo, a, 0x7FEF, 0x780F, g)
    end
  end
  return table.concat(out)
end
local ARROW = { [0x26] = 1, [0x28] = 2, [0x25] = 3, [0x27] = 4 }
local function face(vk, x0, y0, x1, y1)                     -- vk = nil: an empty key
  if y1 - y0 > 40 and vk == 0x20 then y0, y1 = y0 + 8, y1 - 8 end   -- wide, like the game's own Space key
  local q = { x0, y0, x1, y1, arrow = ARROW[vk] }
  if vk and not q.arrow then
    local n = NAME[vk]
    if y1 - y0 < 34 then                                    -- small key: "Num 8" = 8, "L Shift" = Sh
      n = n:match("(%S+)$")
      q.text = { #n > 3 and n:sub(1, 2) or n }
    elseif n:find(" ") then q.text = { n:match("^(%S+) (%S+)$") }
    else q.text = { n } end
  end
  return q
end
-- The new picture of a cell, or nil: the game's own one is right. now = { game's key = player's key }
function K.cell(cell, now)
  if type(cell) == "number" then
    if now[cell] == cell then return nil end
    return K.picture { face(now[cell], 10, 10, 53, 53) }
  end
  local same = true
  for _, k in ipairs(cell) do same = same and now[k] == k end
  if same then return nil end
  local a, b, c, d = now[cell[1]], now[cell[2]], now[cell[3]], now[cell[4]]
  if cell.tall then return K.picture { face(a, 17, 3, 46, 32), face(b, 17, 32, 46, 60) } end
  if #cell == 2 then return K.picture { face(a, 11, 21, 32, 42), face(b, 32, 21, 53, 42) } end
  return K.picture { face(a, 24, 16, 40, 32), face(b, 9, 32, 24, 48), face(c, 24, 32, 39, 48), face(d, 39, 32, 54, 48) }
end

---------------------------------------------------------------------- in the game
-- block: +0 mark, +4 is the original sheet kept?, +100 map, +200 work area, +300 code, +2000 original sheet
local MARK = 0x314B345A
local function rel(at, to) local d = (to - at - 4) & 0xFFFFFFFF; return d & 255, d >> 8 & 255, d >> 16 & 255, d >> 24 end
-- For every key that is down: set the bit of the key it stands for in the work area, then copy that back.
-- All registers used here are free at this place.
function K.code(block)
  local c, at = {}, block + 0x300
  local function put(...) for _, b in ipairs { ... } do c[#c + 1] = b end end
  put(0x4C, 0x8D, 0x05); put(rel(at + #c, block + 0x100))   -- lea r8,[map]
  put(0x4C, 0x8D, 0x0D); put(rel(at + #c, block + 0x200))   -- lea r9,[work]
  put(0x33, 0xC9)                                           -- xor ecx,ecx
  for i = 0, 3 do put(0x49, 0x89, 0x49, 8 * i) end          -- mov [r9+8i],rcx
  local loop = #c
  put(0x41, 0x0F, 0xA3, 0x0E)                               -- bt [r14],ecx
  put(0x73, 0x0D)                                           -- jnc next
  put(0x41, 0x0F, 0xB6, 0x04, 0x08)                         -- movzx eax,byte ptr [r8+rcx]
  put(0x85, 0xC0)                                           -- test eax,eax
  put(0x74, 0x04)                                           -- je next
  put(0x41, 0x0F, 0xAB, 0x01)                               -- bts [r9],eax
  put(0xFF, 0xC1)                                           -- next: inc ecx
  put(0x81, 0xF9, 0x00, 0x01, 0x00, 0x00)                   -- cmp ecx,100
  put(0x72, (loop - #c - 2) & 255)                          -- jb loop
  for i = 0, 3 do put(0x49, 0x8B, 0x41, 8 * i, 0x49, 0x89, 0x46, 8 * i) end   -- mov rax,[r9+8i] / mov [r14+8i],rax
  put(table.unpack(G.OLD))
  put(0xE9); put(rel(at + #c, G.HOOK + #G.OLD))             -- back
  return c
end
local function same(at, t)
  local b = readBytes(at, #t, true)
  if not b or #b < #t then return false end
  for i, v in ipairs(t) do if b[i] ~= v then return false end end
  return true
end
local function signed(v) return v >= 0x80000000 and v - 0x100000000 or v end
local function our_block()                                  -- also one of an earlier Cheat Engine
  local b = readBytes(G.HOOK, 5, true)
  if not b or b[1] ~= 0xE9 then return nil end
  local block = G.HOOK + 5 + signed(b[2] | b[3] << 8 | b[4] << 16 | b[5] << 24) - 0x300
  return readInteger(block) == MARK and block or nil
end
local function put_code(at, bytes) fullAccess(at, #bytes); writeBytes(at, bytes) end
local function known_build()
  for _, b in ipairs(G.BUILD) do if readInteger(b[1]) ~= b[2] then return false end end
  return true
end
local function hook()                                       -- returns the block, or nil and why
  local block = our_block()
  if block then return block end
  if not known_build() then return nil, "build" end
  if not same(G.HOOK, G.OLD) or not same(G.HOOK + #G.OLD, G.NEXT) then return nil, "build" end
  block = allocateMemory(0x2000 + G.SHEET.PITCH * G.SHEET.ROWS, G.HOOK)
  if not block or block == 0 or math.abs(block - G.HOOK) > 0x7FFF0000 then return nil, "memory" end
  writeBytes(block + 0x100, K.map())
  put_code(block + 0x300, K.code(block))
  writeInteger(block, MARK)
  if readInteger(block) ~= MARK then return nil, "memory" end
  local d = { rel(G.HOOK + 1, block + 0x300) }
  put_code(G.HOOK, { 0xE9, d[1], d[2], d[3], d[4], 0x90, 0x90 })
  return block
end
local function game_type()
  local p = readQword(G.OPTIONS)
  local t = p and p ~= 0 and readBytes(p + G.TYPE, 1)
  return t == 0 and 0 or 1
end

-- The sheet's texture: found once by its name, then only checked again.
local function texture()
  local W = G.SHEET
  local function check(at)
    if readQword(at) ~= W.KIND or readString(at + W.NAME_AT, #W.NAME + 1) ~= W.NAME then return nil end
    local o = readQword(at + W.OBJECT)
    if not o or o == 0 or readQword(o) ~= W.OBJECT_KIND or readInteger(o + W.SIZE) ~= W.SIZE_IS
      or readInteger(o + W.FORMAT) ~= W.FORMAT_IS then return nil end
    local t = readQword(o + W.TEXTURE)
    return t ~= 0 and t or nil
  end
  local t = K.sheet_at and check(K.sheet_at)
  if t then return t end
  K.sheet_at = nil
  if (K.looks or 0) >= 12 or (K.look_at or 0) > getTickCount() then return nil end
  K.looks, K.look_at = (K.looks or 0) + 1, getTickCount() + 5000
  local list = AOBScan(W.NAME:gsub(".", function(c) return string.format("%02X ", c:byte()) end) .. "00", "+W-C")
  if not list then return nil end
  for i = 0, list.Count - 1 do
    local at = tonumber(list[i], 16) - W.NAME_AT
    t = check(at)
    if t then K.sheet_at = at break end
  end
  list.destroy()
  return t
end
-- The game made its Direct3D 9 device for several threads, and the sheet is in "managed" memory: it can be locked and
-- written from outside. now = nil: the original pictures.
local function draw(block, now)
  local tex, W = texture(), G.SHEET
  if not tex then return false end
  local new = {}
  for y, row in ipairs(G.CELLS) do
    for x, cell in ipairs(row) do new[#new + 1] = { x - 1, y - 1, now and K.cell(cell, now) } end
  end
  local function call(n, ...) return executeCodeEx(0, 2000, readQword(readQword(tex) + 8 * n), tex, ...) end
  local lock = block + 0x240
  writeQword(lock, 0); writeQword(lock + 8, 0)
  if call(19, 0, lock, 0, 0) ~= 0 then return false end     -- LockRect
  local pitch, at, keep = readInteger(lock), readQword(lock + 8), block + 0x2000
  local ok = pitch == W.PITCH and at ~= 0
  if ok then
    if readInteger(block + 4) ~= 1 then
      writeBytes(keep, readBytes(at, W.PITCH * W.ROWS, true))
      writeInteger(block + 4, 1)
    end
    for _, c in ipairs(new) do
      for i = 0, 15 do
        local o = (c[2] * 16 + i) * W.PITCH + c[1] * 256
        writeBytes(at + o, c[3] and { c[3]:byte(i * 256 + 1, i * 256 + 256) } or readBytes(keep + o, 256, true))
      end
    end
  end
  call(20, 0)                                               -- UnlockRect
  call(21, 0)                                               -- AddDirtyRect: the game may have copied the sheet half drawn
  return ok and tex
end
local function pictures()
  if not K.block or K.failed then return end
  local tex = K.sheet_at and texture()
  if K.shown and tex == K.shown and not K.redraw then return end
  local now
  if K.keys and K.pictures then
    now = {}
    for vk, game in ipairs(K.map(K.keys, G.KEYS[K.type])) do if game ~= 0 then now[game] = vk - 1 end end
  end
  local ok, done = pcall(draw, K.block, now)
  if not ok then K.failed = true; print("keyboard mapping, pictures: " .. tostring(done)) end
  if ok and done then K.shown, K.redraw = done, false end
end

-- Now and once per half second: is the game there, is our jump in it, is the map right?
-- (The game can be started later or again, and its Keyboard Type can be changed at any time.)
function K.step()
  local pid = getProcessIDFromProcessName(G.PROCESS)
  if not pid or pid == 0 then K.type, K.state = nil, "wait"; return end
  if getOpenedProcessID() ~= pid then openProcess(pid) end
  if not readInteger(G.BUILD[1][1]) then K.state = "wait"; return end
  local block, why = hook()
  if not block then K.state = why; return end
  local t = game_type()
  if pid ~= K.pid then K.sheet_at, K.shown, K.looks, K.look_at, K.failed = nil, nil, nil, nil, nil end
  if block ~= K.block or t ~= K.type or K.new or pid ~= K.pid then
    writeBytes(block + 0x100, K.map(K.keys, G.KEYS[t]))
    K.block, K.type, K.new, K.pid, K.redraw = block, t, false, pid, true
  end
  pictures()
  K.state = K.shown and "done" or "later"
end
function K.off()
  if K.form then K.form.destroy(); K.form = nil end
  local pid = getProcessIDFromProcessName(G.PROCESS)
  if pid and pid ~= 0 and getOpenedProcessID() == pid and our_block() then
    if K.shown and not K.failed then pcall(draw, our_block(), nil) end
    put_code(G.HOOK, G.OLD)                                 -- the block stays: a key check may still be inside it
  end
  K.block, K.type, K.pid, K.state, K.test, K.shown = nil, nil, nil, nil, nil, nil
end

---------------------------------------------------------------------- settings
local function saved() return getSettings("Z4DD") end
local function load_keys()
  local s, t = saved(), {}
  for v in tostring(s.Value["Keys"] or ""):gmatch("%d+") do t[#t + 1] = tonumber(v) end
  local ok = #t == ROWS and not next(double(t))
  for _, v in ipairs(t) do ok = ok and NAME[v] end
  return ok and t or { table.unpack(START) }, s.Value["Use"] == "game", s.Value["Pictures"] ~= "0"
end
local function store(keys, game, pic)
  local s = saved()
  s.Value["Keys"], s.Value["Use"] = table.concat(keys, " "), game and "game" or "own"
  s.Value["Pictures"] = pic and "1" or "0"
end

---------------------------------------------------------------------- form
local LANG = {
  { "English", cap = "Keyboard mapping - Zero 1-4, ZX, ZX Advent and menus", h = { "Button", "Game's Key", "Your Key" },
    rows = { "Up", "Down", "Left", "Right", "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "Options (Esc)", "Tab", "Enter",
      "Touch cursor up", "Touch cursor down", "Touch cursor left", "Touch cursor right" },
    lay = { "Game default", "My own keys" }, more = "Advanced >>", less = "<< Advanced",
    press = "press a key", twice = "  (used twice)", ask = "Press the new key. Esc = keep the old one.",
    bad = "One key is used twice. Please change one of them.", idle = "Click a key to change it, then click Apply.",
    fixed = "These are the game's own keys. Choose \"My own keys\" above to change them.",
    apply = "Apply", reset = "Reset my keys", done = "Done. Your keys work now.", pic = "Show my keys in the game",
    later = "Your keys work now. The pictures follow when the game has loaded them.", wait = "Saved. Your keys will work as soon as the game runs.",
    build = "This version of the game is not known: nothing was changed.", memory = "Could not write to the game: nothing was changed.",
    notes = { "What a button does is set in each game's own options.", "Esc, Tab, Enter and the touch cursor of ZX: click Advanced.",
      "Closing this window keeps your keys. Untick the box to go back to normal." } },
  { "日本語", cap = "キーボード設定 - ゼロ1～4・ZX・ZXA・メニュー共通", h = { "ボタン", "ゲームのキー", "使うキー" },
    rows = { "上", "下", "左", "右", "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "オプション (Esc)", "Tab", "Enter",
      "タッチカーソル 上", "タッチカーソル 下", "タッチカーソル 左", "タッチカーソル 右" },
    lay = { "ゲームの初期設定", "自分のキー" }, more = "詳細設定 >>", less = "<< 詳細設定",
    press = "キーを押す", twice = "  (重複)", ask = "新しいキーを押してください。Esc = 変更しない",
    bad = "同じキーが2回使われています。どちらかを変更してください。", idle = "キーをクリックして変更し、「適用」を押してください。",
    fixed = "ゲームのキーです。変更するには上で「自分のキー」を選んでください。",
    apply = "適用", reset = "キーをリセット", done = "適用しました。", pic = "ゲーム画面にも表示する",
    later = "キーは使えます。画面のキー表示は、ゲームの読み込み後に変わります。", wait = "保存しました。ゲームが起動すると使えます。",
    build = "このバージョンのゲームには対応していません。何も変更していません。", memory = "ゲームに書き込めませんでした。何も変更していません。",
    notes = { "ボタンの役割は、各ゲームのオプションで決まります。", "Esc、Tab、Enter、ZX のタッチカーソルは「詳細設定」で変更できます。",
      "この窓を閉じてもキーはそのままです。元に戻すにはチェックを外してください。" } },
  { "繁體中文", cap = "鍵盤設定 - Zero 1-4、ZX、ZXA 與選單共用", h = { "按鈕", "遊戲按鍵", "自訂按鍵" },
    rows = { "上", "下", "左", "右", "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "選項 (Esc)", "Tab", "Enter",
      "觸控游標 上", "觸控游標 下", "觸控游標 左", "觸控游標 右" },
    lay = { "遊戲預設", "自訂按鍵" }, more = "進階 >>", less = "<< 進階",
    press = "請按下按鍵", twice = "  (重複)", ask = "請按下新的按鍵。Esc = 不變更",
    bad = "有按鍵重複，請更改其中一個。", idle = "點選按鍵即可更改，完成後按「套用」。",
    fixed = "目前是遊戲預設按鍵。要更改請在上方選「自訂按鍵」。",
    apply = "套用", reset = "重設自訂按鍵", done = "已套用，可以使用新的按鍵。", pic = "在遊戲畫面顯示自訂按鍵",
    later = "新的按鍵已可使用。遊戲載入圖示後，畫面才會更新。", wait = "已儲存，遊戲啟動後即可使用。",
    build = "不支援這個版本的遊戲，未做任何變更。", memory = "無法寫入遊戲，未做任何變更。",
    notes = { "各按鈕的功能由每個遊戲自己的選項決定。", "Esc、Tab、Enter 與 ZX 的觸控游標請按「進階」更改。",
      "關閉此視窗後按鍵設定仍有效。取消勾選即可恢復原狀。" } },
}
-- In dark mode Windows can turn letters of another language into "?": hand the text over directly.
local function title(f, s)
  if f.Caption ~= s then f.Caption = s end
  local m = createMemoryStream()
  for _, c in utf8.codes(s .. "\0") do m.writeByte(c & 255); m.writeByte(c >> 8) end
  pcall(executeCodeLocalEx, "user32.DefWindowProcW", f.Handle, 0xC, 0, m.Memory)
  m.destroy()
end
local function first_lang()                                 -- remembered, or the language of Windows
  local n = tonumber(saved().Value["Language"])
  if n and LANG[n] then return n end
  local ok, id = pcall(executeCodeLocal, "kernel32.GetUserDefaultUILanguage")
  return ({ [0x11] = 2, [0x04] = 3 })[(ok and tonumber(id) or 0) & 0x3FF] or 1
end

function K.open()
  local keys, game, pic = load_keys()
  local new, T = { table.unpack(keys) }, LANG[first_lang()]
  local f = createForm(false)
  K.form = f
  f.BorderStyle = "bsDialog"
  local k = getScreenDPI and getScreenDPI() / 96 or 1
  local function S(v) return math.floor(v * k + 0.5) end
  f.ClientHeight, f.ClientWidth, f.Position = S(572), S(470), "poScreenCenter"
  local function text(x, y, bold)
    local l = createLabel(f)
    l.Left, l.Top = S(x), S(y)
    if bold then l.Font.Style = "[fsBold]" end
    return l
  end
  local function button(x, y, w)
    local b = createButton(f)
    b.Left, b.Top, b.Width, b.Height = S(x), S(y), S(w), S(27)
    return b
  end
  local function choice(x, w)
    local c = createComboBox(f)
    c.Style, c.Left, c.Top, c.Width = "csDropDownList", S(x), S(10), S(w)
    return c
  end
  local lay, lang = choice(146, 198), choice(354, 100)
  for i, l in ipairs(LANG) do lang.Items.add(l[1]); if l == T then lang.ItemIndex = i - 1 end end
  local head = {}
  for i, x in ipairs { 16, 186, 340, 486, 656, 810 } do head[i] = text(x, 46, true) end
  local more, wide, quiet = button(16, 8, 120), false, false
  local label, own, btn, notes, waiting, armed, held, msg = {}, {}, {}, {}, nil, false, nil, nil
  local show = createCheckBox(f)
  show.Left, show.Top, show.Checked = S(16), S(459), pic
  local info, reset, apply = text(16, 488), button(228, 455, 122), button(356, 455, 98)
  local function refresh(m)                                 -- m = name of a message, or nil
    local theirs = G.KEYS[K.type or 1]
    local cur = game and theirs or new
    local bad = double(cur)
    msg = m
    title(f, T.cap)
    for i in pairs(bad) do if i > BASIC then wide = true end end    -- never hide a problem
    f.ClientWidth = S(wide and 940 or 470)
    more.Caption = wide and T.less or T.more
    for i, l in ipairs(head) do l.Caption = T.h[(i - 1) % 3 + 1] end
    for i = 1, ROWS do
      label[i].Caption, own[i].Caption = T.rows[i], NAME[theirs[i]]
      btn[i].Caption = waiting == i and T.press or NAME[cur[i]] .. (bad[i] and T.twice or "")
      btn[i].Enabled = not game
    end
    for i, l in ipairs(notes) do l.Caption = T.notes[i] end
    quiet = true
    lay.Items.clear()
    for _, s in ipairs(T.lay) do lay.Items.add(s) end
    lay.ItemIndex = game and 0 or 1
    quiet = false
    apply.Caption, reset.Caption, show.Caption = T.apply, T.reset, T.pic
    apply.Enabled = not next(bad) and not waiting
    info.Caption = m and T[m] or waiting and T.ask or next(bad) and T.bad or game and T.fixed or T.idle
  end
  for i = 1, ROWS do
    local x, y = 0, 72 + (i - 1) * 31
    if i > BASIC then x, y = 470, 72 + (i - 1 - BASIC) * 31 end
    label[i], own[i], btn[i] = text(16 + x, y + 5), text(186 + x, y + 5), button(340 + x, y, 114)
    btn[i].OnClick = function() waiting, armed = i, false; refresh() end
  end
  for i = 1, 3 do notes[i] = text(16, 510 + (i - 1) * 19) end
  local function use()
    if not next(double(new)) then keys = { table.unpack(new) } end    -- own keys are remembered while the game's own are used
    store(keys, game, show.Checked)
    K.keys, K.new, K.pictures = not game and keys or nil, true, show.Checked
    K.step()
    refresh(K.state)
  end
  lay.OnChange = function() if not quiet then game = lay.ItemIndex == 0; waiting = nil; refresh() end end   -- Apply is still needed
  more.OnClick = function() wide = not wide; waiting = nil; refresh(msg) end
  lang.OnChange = function()
    T = LANG[lang.ItemIndex + 1]
    saved().Value["Language"] = tostring(lang.ItemIndex + 1)
    refresh(msg)
  end
  apply.OnClick = use
  reset.OnClick = function() new, game, waiting = { table.unpack(START) }, false, nil; use() end
  local function take(vk)                                   -- a key was pressed while the form waits for one
    held = vk
    if vk == 0x1B and waiting ~= 13 then waiting = nil; refresh()   -- only the Esc row can take Esc
    elseif NAME[vk] then new[waiting] = vk; waiting = nil; refresh() end
  end
  f.KeyPreview = true
  f.OnKeyDown = function(_, vk)                             -- a quick tap is never missed here
    if held and not waiting then return 0 end               -- still the same press (Space or Enter would click the button again)
    if not waiting then return vk end
    if vk >= 0x10 and vk <= 0x12 then                       -- Shift, Ctrl, Alt: which side?
      local l = 0xA0 + (vk - 0x10) * 2
      vk = isKeyPressed(l + 1) and l + 1 or l
    end
    take(vk)
    return 0
  end
  local t, n = createTimer(f, false), 0
  t.Interval = 30
  t.OnTimer = function()                                    -- second way, for keys that Windows does not send to the form
    if waiting then
      local hit = isKeyPressed(0x1B) and 0x1B
      if not hit then for vk in pairs(NAME) do if isKeyPressed(vk) then hit = vk break end end end
      if not armed then armed = not hit elseif hit then take(hit) end   -- first wait until all keys are up
    end
    if held and not isKeyPressed(held) then held = nil end
    n = n + 1
    if n % 17 == 0 then
      local state, type = K.state, K.type
      K.step()
      if K.state ~= state and msg or K.type ~= type then refresh(msg and K.state) end
    end
  end
  f.OnClose = function() waiting = nil; return caHide end
  K.test = { f = f, btn = btn, apply = apply, reset = reset, info = info, lang = lang, lay = lay, more = more, own = own, show = show,
    set = function(i, v) new[i] = v; waiting = nil; refresh() end }
  use()
  t.Enabled = true
  f.show()
  title(f, T.cap)
end

---------------------------------------------------------------------- box 2 of the table
local rec = getAddressList().getMemoryRecordByID(2)
if rec then
  rec.OnActivate = function(_, before)
    if not before then
      if K.form then K.off() end
      local ok, err = pcall(K.open)
      if not ok then print("keyboard mapping: " .. tostring(err)); pcall(K.off) end
    end
    return true
  end
  rec.OnDeactivate = function(_, before) if not before then pcall(K.off) end return true end
end
K.game, K.names, K.rows = G, NAME, ROWS
end)()
