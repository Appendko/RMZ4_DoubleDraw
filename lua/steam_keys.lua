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
  OPTIONS = 0x1429C06D8, TYPE = 0x43C,                      -- option "Keyboard Type": 0 = Type 1, 1 = Type 2
  -- rows of the form: Up Down Left Right, A B X Y, LB RB LT RT | Esc Tab Enter, touch cursor Up Down Left Right
  KEYS = {
    [0] = { 0x57, 0x53, 0x41, 0x44, 0x20, 0x38, 0x4A, 0x49, 0x55, 0x4F, 0x37, 0x39, 0x1B, 0x09, 0x0D, 0x26, 0x28, 0x25, 0x27 },
    [1] = { 0x26, 0x28, 0x25, 0x27, 0x20, 0x41, 0x53, 0x58, 0x44, 0x43, 0x46, 0x5A, 0x1B, 0x09, 0x0D, 0x4B, 0xBC, 0x4D, 0xBE },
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

---------------------------------------------------------------------- in the game
-- block: +0 mark, +100 map, +200 work area, +300 code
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
  block = allocateMemory(0x1000, G.HOOK)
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
  if block ~= K.block or t ~= K.type or K.new or pid ~= K.pid then
    writeBytes(block + 0x100, K.map(K.keys, G.KEYS[t]))
    K.block, K.type, K.new, K.pid = block, t, false, pid
  end
  K.state = "done"
end
function K.off()
  if K.form then K.form.destroy(); K.form = nil end
  local pid = getProcessIDFromProcessName(G.PROCESS)
  if pid and pid ~= 0 and getOpenedProcessID() == pid and our_block() then
    put_code(G.HOOK, G.OLD)                                 -- the block stays: a key check may still be inside it
  end
  K.block, K.type, K.pid, K.state, K.test = nil, nil, nil, nil, nil
end

---------------------------------------------------------------------- settings
local function saved() return getSettings("Z4DD") end
local function load_keys()
  local s, t = saved(), {}
  for v in tostring(s.Value["Keys"] or ""):gmatch("%d+") do t[#t + 1] = tonumber(v) end
  local ok = #t == ROWS and not next(double(t))
  for _, v in ipairs(t) do ok = ok and NAME[v] end
  return ok and t or { table.unpack(START) }, s.Value["Use"] == "game"
end
local function store(keys, game)
  local s = saved()
  s.Value["Keys"], s.Value["Use"] = table.concat(keys, " "), game and "game" or "own"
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
    apply = "Apply", reset = "Reset my keys", done = "Done. Your keys work now.", wait = "Saved. Your keys will work as soon as the game runs.",
    build = "This version of the game is not known: nothing was changed.", memory = "Could not write to the game: nothing was changed.",
    notes = { "What a button does is set in each game's own options.", "The key pictures in the game do not change yet.",
      "Closing this window keeps your keys. Untick the box to go back to normal." } },
  { "日本語", cap = "キーボード設定 - ゼロ1～4・ZX・ZXA・メニュー共通", h = { "ボタン", "ゲームのキー", "使うキー" },
    rows = { "上", "下", "左", "右", "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "オプション (Esc)", "Tab", "Enter",
      "タッチカーソル 上", "タッチカーソル 下", "タッチカーソル 左", "タッチカーソル 右" },
    lay = { "ゲームの初期設定", "自分のキー" }, more = "詳細設定 >>", less = "<< 詳細設定",
    press = "キーを押す", twice = "  (重複)", ask = "新しいキーを押してください。Esc = 変更しない",
    bad = "同じキーが2回使われています。どちらかを変更してください。", idle = "キーをクリックして変更し、「適用」を押してください。",
    fixed = "ゲームのキーです。変更するには上で「自分のキー」を選んでください。",
    apply = "適用", reset = "キーをリセット", done = "適用しました。", wait = "保存しました。ゲームが起動すると使えます。",
    build = "このバージョンのゲームには対応していません。何も変更していません。", memory = "ゲームに書き込めませんでした。何も変更していません。",
    notes = { "ボタンの役割は、各ゲームのオプションで決まります。", "ゲーム画面のキー表示はまだ変わりません。",
      "この窓を閉じてもキーはそのままです。元に戻すにはチェックを外してください。" } },
  { "繁體中文", cap = "鍵盤設定 - Zero 1-4、ZX、ZXA 與選單共用", h = { "按鈕", "遊戲按鍵", "自訂按鍵" },
    rows = { "上", "下", "左", "右", "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "選項 (Esc)", "Tab", "Enter",
      "觸控游標 上", "觸控游標 下", "觸控游標 左", "觸控游標 右" },
    lay = { "遊戲預設", "自訂按鍵" }, more = "進階 >>", less = "<< 進階",
    press = "請按下按鍵", twice = "  (重複)", ask = "請按下新的按鍵。Esc = 不變更",
    bad = "有按鍵重複，請更改其中一個。", idle = "點選按鍵即可更改，完成後按「套用」。",
    fixed = "目前是遊戲預設按鍵。要更改請在上方選「自訂按鍵」。",
    apply = "套用", reset = "重設自訂按鍵", done = "已套用，可以使用新的按鍵。", wait = "已儲存，遊戲啟動後即可使用。",
    build = "不支援這個版本的遊戲，未做任何變更。", memory = "無法寫入遊戲，未做任何變更。",
    notes = { "各按鈕的功能由每個遊戲自己的選項決定。", "遊戲畫面上的按鍵圖示目前還不會改變。",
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
  local keys, game = load_keys()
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
    apply.Caption, reset.Caption = T.apply, T.reset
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
    store(keys, game)
    K.keys, K.new = not game and keys or nil, true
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
  K.test = { f = f, btn = btn, apply = apply, reset = reset, info = info, lang = lang, lay = lay, more = more, own = own,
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
