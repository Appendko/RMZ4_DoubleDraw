-- mGBA: lists every hit on enemies and bosses with the HP they lost. Reads memory only.
-- Tools > Scripting > File > Load script (after z4dd.lua); see the "Hits" tab.
local WPOOL, WSIZE = 0x02038110, 0xEC
local targets = { { 0x0203A440, "boss" } }
for i = 0, 17 do targets[#targets + 1] = { 0x03004B80 + i * 0xC4, "enemy " .. (i + 1) } end
local buf = console:createBuffer("Hits")
local lines, last, pending = {}, {}, {}

local function weapon_text()
  local z = Z4DD and Z4DD.state
  if not (z and z.pair) then return "?" end
  local w, t = z.pair[z.slot], z.traits and z.traits[z.slot].id or ""
  return string.format("%s [%s] normal power %s", w.name, t == "" and "no trait" or t, w.power)
end
local function add(s)
  table.insert(lines, 1, s)
  lines[21] = nil
  buf:clear()
  buf:print(table.concat(lines, "\n") .. "\n")
end
add("waiting for hits...")

callbacks:add("frame", function()
  for i, t in ipairs(targets) do
    local a = t[1]
    local hp, uid = emu:read16(a + 0xA4), emu:read8(a + 0x1C)
    local old, p = last[i], pending[i]
    if p then      -- one frame after the hit: z4dd.lua has corrected the HP by now
      pending[i] = nil
      if hp == 0 or uid ~= p.uid then add(string.format("%s: %s had %d HP -> defeated", p.text, t[2], p.hp))
      else add(string.format("%s: %s lost %d HP (%d -> %d)", p.text, t[2], p.hp - hp, p.hp, hp)) end
    elseif old and old.uid == uid and hp < old.hp then
      local off = emu:read32(a + 0x80) - 0x74 - WPOOL
      if off >= 0 and off < 16 * WSIZE and off % WSIZE == 0 then
        pending[i] = { hp = old.hp, uid = uid, text = weapon_text() }
      end
    end
    last[i] = { hp = hp, uid = uid }
  end
end)
