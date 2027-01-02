-- ##################################################################
-- #  Rockman Zero 4 Double Draw (Z4DD 2.0-beta.5 test 5)           #
-- #  Z-Knuckle weapon randomizer: Rockman Zero 4 (J) / MMZ4 (US)   #
-- #  and on DS: Rockman / Mega Man Zero Collection (BizHawk only)  #
-- #  and on Steam: Zero/ZX Legacy Collection (Cheat Engine 7.7,    #
-- #  as Z4DD_Steam.CT: the same script inside a table)             #
-- #  Rewrite of Z4DD Ver. 20250607 by Append Huang                 #
-- #  Emulators: runs inside mGBA or BizHawk (Lua 5.4); tested with #
-- #  mGBA 0.10.5, mGBA 0.11 (dev build 2026-12-13), BizHawk 2.11.1 #
-- ##################################################################
--
-- Every PERIOD seconds of play, Zero gets two new Z-Knuckle weapons of different types.
-- The attack type is set to C: R switches between the two.
-- mGBA:    Tools > Scripting... > File > Load script... > z4dd.lua
-- BizHawk: Tools > Lua Console > Script > Open Script... > z4dd.lua
-- Keep this file's folder path free of Chinese/Japanese characters (the emulators can't open
-- such paths from Lua).

---------------------------------------------------------------------- settings / 設定
local SETTINGS = {
  RANDOMIZE      = true,  -- 武器隨機 on/off (false: only the extras below run)
  PERIOD         = 30,    -- 每組武器的秒數 / seconds of play per weapon pair
  BUFFER         = 0.5,   -- 武器被丟掉/換掉後幾秒補回 / seconds before a lost weapon comes back
  PAUSE_IN_TALK  = true,  -- 對話/選單中倒數暫停 / countdown waits during dialogue and menus
  TRAITS         = true,  -- 武器特性 on/off: 每次抽武器時各附加一個隨機特性 / each drawn weapon also gets
                          -- a random trait, or none (list: README)
  TRAIT_COLOR    = true,  -- 有特性的武器會變色 / a weapon with a trait gets the trait's color in the game
  DAMAGE_NUMBERS = true,  -- 顯示傷害數字: 打中敵人時跳出這一擊的傷害 / the damage of each of Zero's hits jumps out of the enemy

  CARD_SHUFFLE   = true,  -- 磁卡鑰匙: 每刺一次就換掉另一把武器 / every thrust of the Card Key changes the other weapon
  ANY_ATTACK     = true,  -- 轉送基地的開關和地下樹林的藤蔓: 任何武器都打得動, 不必空手 / the switches in the
                          -- Teleporter Base and the vines in the Subterranean Forest react to every weapon,
                          -- not only to the empty Z-Knuckle
  OPEN_CARD_DOOR = true,  -- 凍眠設施(冰狼關)的磁卡門一開始就是開的, 不必用磁卡鑰匙(GBA) / the locked door in the Cold
                          -- Sleep Facility is open from the start, no Card Key needed (GBA)
  FAST_SCENES    = true,  -- 按住 Start 快轉劇情和對話(GBA, DS) / hold Start to run through scenes and their
                          -- dialogue (GBA and DS)

  -- Extras. The items below are written into the game's memory, so they end up in your save
  -- the next time the game saves. 以下功能會寫進存檔。
  SUBTANK_REFILL = true,  -- 死亡後、任務結束後(進入新關卡)和在基地時自動補滿E罐 / refill owned sub-tanks after a
                          -- death, after a mission (in the next stage) and in the base
  FREE_ICEWOLF_SUBTANK = true, -- 送冰狼關(凍眠設施)E罐; 磁卡門已打開時(GBA)不送, 自己去拿 / give the Cold Sleep
                          -- Facility sub-tank; not where OPEN_CARD_DOOR opens its door (GBA): get it there yourself
  FREE_RECIPE    = true,  -- 全配方 / all recipes
  FREE_PART      = true,  -- 全晶片 / all parts
  START_ELF_LEVEL = 5,    -- 新遊戲: 拿到電子精靈時已是這個等級, 不必餵結晶(GBA), 0 = 不改 / new game: the Cyber-elf
                          -- already has this level when you get it, no crystals needed (GBA; 0-7, 0 = leave alone)
  START_S_CRYSTALS = 2,   -- 新遊戲: 一開始就有幾個S水晶, 可在基地向 Hirondelle 換E罐(GBA), 0 = 不送 / new game: S-Crystals
                          -- from the start; Hirondelle in the base trades each for a sub-tank (GBA; 0-15, 0 = none)
  RESULT_Z       = true,  -- 結算畫面: 總分和平均都是100, 等級Z(遊戲裡是S), 稱號"カイジン ランダマイザー"(GBA) / result page:
                          -- total and average 100, level Z (an S for the game) and a code name of its own (GBA)
  COOLDOWN_BOOST = false, -- 武器冷卻縮短 / shorter weapon cooldown
  BOSS_INVINCIBILITY = 60, -- Boss受傷後無敵幀數(原本90), 0 = 不改 / boss invincibility frames
                           -- after a hit (game: 90), 0 = leave alone

  -- The overlay's data file (OBS 瀏覽器來源), relative to this script's folder; "" = off.
  STREAM_FILE    = "overlay/z4_stream.js",

  -- 遊玩紀錄, 回報問題時請附上; 按住 L+R+下 一秒 = 在紀錄裡做記號 / a log of the play for bug reports: hold
  -- L + R + Down for one second to mark a problem in it. GBA and DS only; "" = off.
  LOG_FILE       = "z4dd_log.txt",
}

-- Weapon pool / 卡池: put "--" in front of a line to take that weapon out.
-- { type, item, name, power }. Names and power: https://megaman.fandom.com/wiki/Zero_Knuckle
-- (power is unverified). Types: 3 射擊類 shot, 4 防禦類 shield, 5 投擲類 throw,
-- 6 突刺類 thrust, 7 劈斬類 slash.
local WEAPONS = {
  {0x03,0x01,"Spread Shot"   ,"2x4"   },
  {0x03,0x02,"Drill Shot"    ,"5x4"   },
  {0x03,0x03,"Cross Shot"    ,"4/2"   },
  {0x03,0x04,"Lamp Burner"   ,"3x16"  },
  {0x03,0x05,"2-Way Shot"    ,"2"     },
  {0x03,0x06,"IM Shot"       ,"2"     },
  {0x03,0x07,"Ice Buster"    ,"6"     },
  {0x03,0x08,"Beam Shot"     ,"6"     },
  {0x03,0x09,"Search Shot"   ,"2"     },
  {0x03,0x0A,"Blaze Shot"    ,"4/7"   },
  {0x03,0x0B,"Tri Shot"      ,"4"     },
  {0x03,0x0C,"Vertical Shot" ,"4"     },
  {0x03,0x0D,"Wide Buster"   ,"5/4"   },
  {0x03,0x0E,"Bend Laser"    ,"6"     },
  {0x03,0x0F,"Reflect Laser" ,"4"     },
  {0x03,0x10,"Water Gun"     ,"1"     },
  {0x03,0x11,"Cannon Buster" ,"8"     },
  {0x03,0x12,"Lamp"          ,"0"     },
  {0x04,0x00,"Met Shield"    ,"0"     },
  {0x04,0x01,"Lamp Shield"   ,"0"     },
  {0x04,0x02,"Ice Shield"    ,"1"     },
  {0x04,0x03,"Blade Shield"  ,"1"     },
  {0x04,0x04,"Sharp Shield"  ,"1"     },
  {0x05,0x00,"Bound Tire"    ,"16"    },
  {0x05,0x01,"Joint Bomb"    ,"8/8"   },
  {0x05,0x02,"Rising Bomb"   ,"8/8"   },
  {0x05,0x03,"Egg Bomb"      ,"12x12" },
  {0x05,0x04,"Balloon Bomb"  ,"8/4"   },
  {0x05,0x05,"Gear Bomb"     ,"14"    },
  {0x05,0x06,"Hive Bomb"     ,"2"     },
  {0x05,0x07,"Neon Bomb"     ,"5x3"   },
  {0x05,0x08,"Gyro Boomerang","10"    },
  {0x05,0x09,"Wave Bomb"     ,"8/8x8" },
  {0x05,0x0A,"Burst Bomb"    ,"4/6x4" },
  {0x05,0x0B,"3-Way Bomb"    ,"9/2"   },
  {0x05,0x0C,"Mini Craban R" ,"12"    },
  {0x05,0x0D,"Mini Craban B" ,"12"    },
  {0x06,0x00,"Long Snapper"  ,"2x5"   },
  {0x06,0x01,"Electric Rod"  ,"10/4"  },
  {0x06,0x02,"Tang Rod"      ,"4x2"   },
  {0x06,0x03,"Bee Rod"       ,"4"     },
  {0x06,0x04,"Electric Nail" ,"5/5"   },
  {0x06,0x05,"MagPunch N"    ,"4"     },
  {0x06,0x06,"MagPunch S"    ,"4"     },
  {0x06,0x07,"Drill Rod"     ,"3x9"   },
  {0x06,0x08,"Card Key"      ,"4"     },
  {0x06,0x09,"Electric Arm"  ,"6"     },
  {0x06,0x0A,"Heat Sabre"    ,"12"    },
  {0x06,0x0B,"Steel Claw"    ,"10"    },
  {0x07,0x00,"Mega Axe"      ,"16"    },
  {0x07,0x01,"Flame Sword"   ,"10"    },
  {0x07,0x02,"Mega Hammer"   ,"10"    },
  {0x07,0x03,"Death Pierce"  ,"20"    },
  {0x07,0x04,"Iron Pipe"     ,"12"    },
}

------ No need to change anything below this line / 以下不需要修改 ------

-- Offline tests (tests/test_z4dd.lua) change settings through this global.
if type(Z4DD_OVERRIDES) == "table" then
  for k, v in pairs(Z4DD_OVERRIDES) do SETTINGS[k] = v end
end

-- GBA: Rockman Zero 4 (J) B4ZJ and Mega Man Zero 4 (US) B4ZE share these addresses.
-- Verified addresses and values: docs/memory_map.md.
local GBA = {
  IGT      = 0x02035918, -- u32 in-game time, frames; stops at title, pause, death, loading
  GMODE    = 0x0202F610, -- u8 x4 game mode; 00 04 00 00 = free play (stage or base)
  ZMODE1   = 0x0203660D, -- Zero's mode byte 1: 0x04 hit or dying, 0x09 talking, 0x0A teleporting
  STAGE    = 0x0202E910, -- u8 stage; 0x11 = base
  WTYPE    = 0x020366C0, -- u8 weapon type (1 saber, 2 bare knuckle, 3-7 stolen weapon)
  WSUB     = 0x020366C1, -- u8 sub weapon
  WITEM    = 0x020366C3, -- u8 weapon item
  ATTACK   = 0x020366DF, -- u8 attack type, 2 = C
  TYPEC    = 0x020366E0, -- u8 type C switch (R toggles 0/1)
  AMMO     = 0x020366E6, -- u8 uses left of the stolen weapon
  WDISP    = 0x020366FA, -- u8 weapon display; 2 = bare hand
  LOADED   = 0x020366F8, -- u8 x2 weapon type whose pictures and colors are loaded for the main, the sub weapon
  READY    = 0x02036700, -- u8 x3 weapon action state ("ready" bytes)
  TANKS    = 0x020366BC, -- u8 x4 sub-tanks; 0xFF = not owned, 0x20 = full
  RECIPES  = 0x02035900, -- u8 x7 low nibble recipes, high nibble parts
  ELF      = 0x020366F0, -- u8 Cyber-elf level 0-7, u8 x3 levels set, u8 capacity, u8 kind (FF = no elf yet)
  DIFFICULTY = 0x020366C7, -- u8 1 = hard mode (the elf has no levels there), 2 ultimate, 3 easy
  -- The result page after a mission. PAGE: u8 step, 0 = the points are not counted yet, 2-5 on screen, 8 = over.
  -- SCORE: pointer to the save's RECORD, +05 total. RECORD: +01 rank (6 = S), +0C u16 sum of all totals, +14 u8 missions
  RESULT   = { PAGE = 0x020303DC, SCORE = 0x0202E8E0, RECORD = 0x02035910, MAP = 0x06001000, PICTURES = 0x06004000,
    NAME = { { 0xCF, 0xC9, 0xD7, 0xD8, 0xC4 }, { 0xDB, 0xC4, 0xD3, 0xD8, "MA", 0xC9, 0x117, 0xD8, 0xD6 } } },  -- numbers: letters the page has
  DONE     = { 0x0202E8B4, 0x02035880 }, -- two lists of things done, one bit each: this stage / the save
  BOSS_INV = 0x0203A4D4, -- u8 boss invincibility timer, 90 after a hit (checked: first stage's boss)
  -- Objects (Zero 3 decomp layout, checked in Zero 4: docs/findings.md)
  WPOOL    = 0x020379B0, -- weapon objects (shots, blades...), 24 slots
  EPOOL    = 0x03004B80, -- enemy objects, 18 slots
  BOSS     = 0x0203A440, -- boss object
  WPALETTE = 0x03002D00, -- u16 x16 colors of Zero's weapon and its shots (sprite palette 2); the game
                         -- copies this buffer to the palette every frame
  WPOOL_N = 24, WPOOL_SIZE = 0xEC, EPOOL_N = 18, EPOOL_SIZE = 0xC4,
  -- For the visible traits
  DRAWN    = true, PARRY_ONCE = true, -- the visible traits work here
  WLIST    = 0x0202FE48, -- the game's list of weapon objects: +0A free slots, +10 first free, +14 first, +18 last
  ELIST    = 0x0202FEC0, -- the same for the enemies' shots, 24 slots as large as an enemy's
  EWPOOL   = 0x03003920,
  SLIST    = 0x0202FF10, -- the same for solid objects (moving floors...), 22 slots
  SPOOL    = 0x02038FD0,
  S_CRYSTALS = 0x020358CA, -- low 4 bits: S-Crystals (saved); the US version has its parts in another order
  CARD_DOOR = 0x0202DADB, -- ice stage: 1 = the Card Key's door is unlocked (other stages use this byte for other things)
  FLIST    = 0x0202FEE8, -- the same for effects (dust, explosions...), 64 slots
  FPOOL    = 0x03005950,
  FPOOL_SIZE = 0x84,
  WEAK     = 0x0882B044, -- u32 how much each kind of armor takes from each element, in quarters; 9 = no damage
  DUST     = 0x080D1DD1, -- update function of the dust of a dash, and the other values of such an object
  DUST_LOOK = { [0x08] = 0x000B0505, [0x0C] = 1, [0x10] = 0x00010001, [0x20] = 0x0E000000, [0x24] = 0x100, [0x38] = 0x0800033D,
    [0x3C] = 0x08C1C3E0, [0x44] = 0x1000, [0x48] = 0xE8C6, [0x4C] = 0x00120000, [0x6C] = 0x08C3C3E0, [0x70] = 0x00040011 },
  ZOBJ     = 0x02036600, -- Zero's object
  KEYS     = 0x0202E914, -- u16 held buttons (bit 6 up, 7 down)
  PAD      = 0x02000760, -- u16 held buttons as read, in scenes too (bit 3 Start)
  RUNNER   = 0x0202E920, -- plays a scene's list of commands: +02 bit 0 on, +0C pointer to the command, +D4 u32 frames to wait,
                         -- +148 u16 buttons the scene presses for Zero (8000 = none)
  MESSAGE  = 0x0202F388, -- message box: +0C 1 or 2 = open, +0D step (1 opens, 3 types, 4-5 waits for a button, 6 closes),
                         -- +10 u16 frames of opening / closing x4, +1C pointer to this page, +20 to the next one or 0
  SCENES_AT = 8,         -- scenes and texts are in ROM: first byte of their addresses
  TILEKIND = 0x02000C68, -- pointer to the kinds of the stage's blocks (u16 each)
  CAMERA_Y = 0x02000C7C, -- s32 middle of the screen, 256 = 1 pixel
  TILES    = 0x02001290, -- u16 stage width in blocks of 16 pixels, u16, then the number of every block, row by row
  VRAM     = 0x06010000, TILE_SIZE = 32, -- sprite pictures, bytes per tile
  SHEETS   = { 0x088AD420, 0x088AD964, 0x088AED78, 0x088AEF88, 0x088ADEE4 }, TILES_END = 0xB8,  -- how the held weapons are put together; end of the unused tiles
  TILES_BLADE = 0x60, TILES_A = 0x30, TILES_B = 0x90, -- the blade's picture; unused tiles
  SHADOW_ROW = 12, FREE_ROWS = { 3, 1, 7, 6, 4 }, -- sprite colors: dash shadow; rows to borrow, the first ones the game uses least
  -- Wave: the crescent of the Z-Saber (how it is put together, frame, picture, tiles); a second Zero flies with a rod
  BEAM = { SPRITES = 0x088ACB0C, FRAME = 9, PICTURE = 0x08933E80, SIZE = 832, DRAW = 0x0800033D }, FLYING_ZERO = true,
  SHIELD_TILES = 0x30,   -- where the game puts the picture of a shield without an offset
  KINDS_AT = 4,          -- the pointer in TILEKIND shifted right by 25 (ROM)
  PICTURE  = 0x30 * 32,  -- bytes: 48 tiles, a blade's or Zero's picture
  NOP = 0x080055C1, FREE = 0x080055A5,                -- update functions: do nothing / free this object
  DRAW_TURNED = 0x08000409, DRAW_SCALED = 0x08002E69, -- draw functions
  NOT_SHOT = { [0x08853BAC] = true, [0x08853B4C] = true },  -- hit data of objects that are no attack
  THROWN_END = 0x08040D9D,  -- update function of a thrown-away weapon that disappears
  SHIELD_START = 0x0803D421,  -- first function of a shield
  -- Places in the ROM that look like a Zero who holds shield 0-4 (bytes +0C, +14E: 0; +C3: the shield)
  SHIELD_OWNER = { [0] = 0x0813492C, 0x08CDED54, 0x08D94464, 0x08FAF1C4, 0x08138B0C },
  SHIELD_COLORS = { [0] = 0x08940F94, 0x0893DD20, 0x08947780, 0x08959BFC, 0x08941474 },  -- 16 x u16 each
}
local GBA_US = setmetatable({ S_CRYSTALS = 0x020358DC, WEAK = 0x08827B00, NOT_SHOT = { [0x08850670] = true, [0x08850610] = true }, THROWN_END = 0x08040DD9,
  DUST = 0x080D19DD,  SHIELD_START = 0x0803D45D, SHIELD_OWNER = { [0] = 0x08131630, 0x08CDED54, 0x08D94464, 0x08FAF1C4, 0x08135810 } },
  { __index = GBA })
GBA_US.RESULT = setmetatable({ NAME = { { "K", 0x101, "I", "J", "I", "N" }, { "R", 0x101, "N", 0x104, "O", "M", "I", "Z", 0x105, "R" } } },
  { __index = GBA.RESULT })
-- The game's lists of objects. FREE: free slots, FIRST_FREE, HEAD: start and end of the list (its first object), LAST.
-- In an object: the next one at +0, the previous one at PREV, its values from DATA on. UNIT: bytes of a pointer
local LIST  = { FREE = 0x0A, FIRST_FREE = 0x10, HEAD = 0x14, LAST = 0x18, PREV = 4, DATA = 0x08, UNIT = 4 }
local LIST8 = { FREE = 0x0E, FIRST_FREE = 0x18, HEAD = 0x20, LAST = 0x28, PREV = 8, DATA = 0x10, UNIT = 8 }
local GBA_O = {          -- offsets in an object
  LIST = LIST,
  KIND = 0x08, FLAGS = 0x0A, UID = 0x1C, X = 0x54, Y = 0x58, VX = 0x5C, VY = 0x60,
  BODY = 0x74,           -- hit body; its first word points to the hit data in ROM
  OPPONENT = 0x80,       -- body of the object it last touched
  HP = 0xA4,
  OVERRIDE = 0xAA,       -- 1 = use DAMAGE below, 2 = use ELEMENT, not the ROM values
  DAMAGE = 0xAB, ELEMENT = 0xAC,
  LAMP_Y = 0xB8, BEND_Y = 0xC0,   -- start height of Lamp Burner / Bend Laser
  HITDATA = 0x08,        -- hit data is in ROM: first byte of its address
  -- for the visible traits
  ID = 0x09, FLAGS2 = 0x0B, STATUS = 0x8C, MODE = 0x0C, UPDATE = 0x14, TILE_ADD = 0x20, PALETTE = 0x22, ANGLE = 0x24, LAYER = 0x25, PARENT = 0x28, DRAW = 0x38, SPRITES = 0x3C, SHAPE = 0x44, TILE = 0x48,
  MIRROR = 0x4C, FRAME = 0x4E, SIZE = 0x50, ANIM = 0x70, BODY2 = 0x78, PLACE = 0x7C, OWNER = 0xB4, SOLID = 0x26, SOLID_FLAG = 8, DRAW_AT = 0x40, SOLID_BOX = 0x30,
  -- parts of a slot nothing else uses: larger hit boxes and a list of sprite parts (in a spare slot), hit data, a floor's area
  BOXES = 0x28, PARTS = 0xC0, HIT_BOX = 0xC0, AREA = 0xA0,
}

-- DS: Rockman Zero Collection / Mega Man Zero Collection. Same data in the same order, at other
-- addresses; in the US version everything but the colors is 0x1D00 lower.
local function ds_map(d)
  local zero = 0x0214E7C4 - d      -- Zero's object
  return {
    IGT = 0x02149F44 - d, GMODE = 0x02147094 - d, ZMODE1 = zero + 0x11, STAGE = 0x021452E8 - d,
    TANKS = zero + 0xCC, WTYPE = zero + 0xD0, WSUB = zero + 0xD1, WITEM = zero + 0xD3,
    ATTACK = zero + 0xEF, TYPEC = zero + 0xF0, AMMO = zero + 0xF6, WDISP = zero + 0x10A, LOADED = zero + 0x108,
    READY = zero + 0x110, RECIPES = 0x02149F2C - d,
    DONE = { 0x02145260 - d, 0x02149EAC - d },
    WPOOL = 0x0215211C - d, WPOOL_N = 24, WPOOL_SIZE = 0xFC,
    EPOOL = 0x02149FF8 - d, EPOOL_N = 18, EPOOL_SIZE = 0xD4,
    BOSS = 0x0214EE78 - d, BOSS_INV = 0x0214EE78 - d + 0xA4,
    WPALETTE = 0x020349F4, WCOLORS = 0x05000240,
    -- The collection has one game code for Zero 1-4: { object, kind, slot ID } that only Zero 4 has here
    ZERO4 = { { 0x0215211C - d, 1, 1 }, { 0x02149FF8 - d, 3, 30 }, { 0x0214EE78 - d, 2, 29 } },
    -- For the visible traits. The program code and its tables are at the same place in J and US.
    WLIST = 0x021480D0 - d, ELIST = 0x02148154 - d, EWPOOL = 0x0214AEE0 - d, SLIST = 0x021481AC - d, SPOOL = 0x0214FCAC - d,
    PAD = 0x020335B4, RUNNER = 0x021452F8 - d, MESSAGE = 0x0214649C - d, SCENES_AT = 2,   -- hold Start: scenes run faster
    ZOBJ = zero, KEYS = 0x021452EC - d, TILEKIND = 0x02117E14 - d, TILES = 0x02118444 - d, CAMERA_Y = 0x02117E28 - d,
    WEAK = d == 0 and 0x020F9E54 or 0x020F6454, OWN_TILES = 0x3FC,   -- four tiles nothing else uses
    FLIST = 0x02148180 - d, FPOOL = 0x0214C2C0 - d, FPOOL_SIZE = 0x94,
    DUST = d == 0 and 0x020A9C95 or 0x020A98CD,      -- this one is not at the same place in US
    DUST_LOOK = { [0x08] = 0x000B0505, [0x10] = 1, [0x14] = 0x00010001, [0x28] = 0x08000000, [0x2C] = 0x100, [0x44] = 0x0200AD9D,
      [0x48] = 0x02270620, [0x50] = 0x1000, [0x54] = 0x889F, [0x58] = 0x00120000, [0x78] = 0x02270B84, [0x7C] = 0x00040011 },
    BEAM = { SPRITES = 0x02233624, FRAME = 9, PICTURE = 0x022329F8, SIZE = 832, DRAW = 0x0200AD9D }, FLYING_ZERO = true,
    DRAWN = true, PARRY_ONCE = true, KINDS_AT = 1,
    VRAM = 0x06400000, TILE_SIZE = 128, TILES_BLADE = 0x2B, TILES_BLADE1 = 0x13, TILES_A = 0x3A0, TILES_B = 0x3CB, PICTURE = 0x18 * 128, SHIELD_LOADS = 0x181,
    SHEETS = { 0x02243FE8, 0x02247268, 0x0225FC8C, 0x02262218, 0x0225D2D4 }, SHEETS_DS = true, TILES_END = 0x400,
    SHADOW_ROW = 6, FREE_ROWS = { 9, 1, 14, 15, 11, 4 },
    NOP = 0x0200E8DB, FREE = 0x0200E8B9,             -- NOP: the end of FREE, only a return
    DRAW_TURNED = 0x0200AF75, DRAW_SCALED = 0x0200B375,
    NOT_SHOT = { [0x021904D4] = true, [0x02190474] = true }, THROWN_END = 0x02189FB9, SHIELD_START = 0x02186801,
    SHIELD_OWNER = { [0] = 0x021901AC, 0x021905E8, 0x021901C4, 0x02191850, 0x02190DA8 },
    SHIELD_COLORS = { [0] = 0x0224489C, 0x0223FCDC, 0x0224CA68, 0x0226162C, 0x02244F1C },
  }
end
local DS_O = {
  LIST = LIST,
  KIND = 0x08, FLAGS = 0x0A, UID = 0x20, X = 0x60, Y = 0x64, VX = 0x68, VY = 0x6C,
  BODY = 0x84, OPPONENT = 0x90, HP = 0xB4, OVERRIDE = 0xBA, DAMAGE = 0xBB, ELEMENT = 0xBC,
  LAMP_Y = 0xC8, BEND_Y = 0xD0, HITDATA = 0x02,
  ID = 0x09, FLAGS2 = 0x0B, STATUS = 0x9C, MODE = 0x10, UPDATE = 0x18, PICTURE_SLOT = 0x26, TILE_ADD = 0x28, PALETTE = 0x2A, ANGLE = 0x2C, LAYER = 0x2D, PARENT = 0x34, DRAW = 0x44, SPRITES = 0x48, SHAPE = 0x50, TILE = 0x54,
  MIRROR = 0x58, FRAME = 0x5A, SIZE = 0x5C, ANIM = 0x7C, BODY2 = 0x88, PLACE = 0x8C, OWNER = 0xC4, SOLID = 0x30, SOLID_FLAG = 0x10, DRAW_AT = 0x4C, SOLID_BOX = 0x3C,
  BOXES = 0x34, PARTS = 0xD0, HIT_BOX = 0xD0, AREA = 0xB0,
}

-- Steam: Mega Man Zero/ZX Legacy Collection (MZZXLC.exe), run from Cheat Engine. The DS version's
-- data at fixed addresses; the objects are bigger because pointers have 8 bytes.
local STEAM_ZERO = 0x142541100
local STEAM = {
  IGT = 0x14252166C, GMODE = 0x14251DEF0, ZMODE1 = STEAM_ZERO + 0x19, STAGE = 0x1423FE6C0,
  TANKS = STEAM_ZERO + 0x130, WTYPE = STEAM_ZERO + 0x134, WSUB = STEAM_ZERO + 0x135,
  WITEM = STEAM_ZERO + 0x137, ATTACK = STEAM_ZERO + 0x153, TYPEC = STEAM_ZERO + 0x154,
  AMMO = STEAM_ZERO + 0x15A, WDISP = STEAM_ZERO + 0x16E, READY = STEAM_ZERO + 0x174,
  RECIPES = 0x142521654,
  DONE = { 0x1423FEDDC, 0x1425215D4 },
  WPOOL = 0x142541460, WPOOL_N = 24, WPOOL_SIZE = 0x198,
  EPOOL = 0x142564A50, EPOOL_N = 18, EPOOL_SIZE = 0x158,
  -- read once per frame: Zero, weapon and boss objects / enemies
  BLOCKS = { { STEAM_ZERO, 0x3148 }, { 0x142564A50, 18 * 0x158 } },
  BOSS = 0x1425440C0, BOSS_INV = 0x1425440C0 + 0xFC,
  WSLOTS = 0x1426342F0,    -- sprite colors, 16 x u16 per slot; the weapon's slot changes with each load
  ZERO4 = { { 0x142541460, 1, 1 }, { 0x142564A50, 3, 30 }, { 0x1425440C0, 2, 29 } },
  -- For the visible traits. The pictures are where the DS has them, in memory the game asks for: VRAM_AT is a pointer to its owner
  VRAM_AT = 0x142A00A40, TILE_SIZE = 128, TILES_BLADE = 0x2B, TILES_BLADE1 = 0x13, TILES_A = 0x3A0, TILES_B = 0x3CB, PICTURE = 0x18 * 128,
  SHEETS_LIKE = { 0x02243FE8, 0x02247268, 0x0225FC8C, 0x02262218, 0x0225D2D4 }, TILES_END = 0x400,   -- as on the DS, but moved
  -- its sheets are moved too: found from the swing's own sheet, HEAD is how the right one starts
  BEAM = { SPRITES = 0x02233624, FRAME = 9, PICTURE = 0x022329F8, SIZE = 832, DRAW = 0x140505AB0, HEAD = { 0x00010038, 0x0102003C } }, FLYING_ZERO = true,
  SHADOW_ROW = 6,
  WEAK = 0x141C9BCA0, OWN_TILES = 0x3FC, DRAW_NORMAL = 0x140505AB0,
  FLIST = 0x14251F040, FPOOL = 0x142568140, FPOOL_SIZE = 0xE8, DUST = 0x1401287D0,
  -- the pointers to its pictures (+70, +B8) are taken from an effect that is always there: DUST_LIKE, its update function
  DUST_LIKE = 0x140125780, DUST_LOOK = { [0x10] = 0x000B0505, [0x18] = 0x0001000100000001, [0x38] = 0x0000010008000000,
    [0x68] = 0x140505AB0, [0x80] = 0x0000889F00001000, [0x88] = 0x120000, [0xC0] = 0x00040011 },
  PARRY_ONCE = true, ZOBJ = STEAM_ZERO, NOT_SHOT = {},
  WLIST = 0x14251EF40, ELIST = 0x14251F000, EWPOOL = 0x142566280, ESIZE = 0x148, SLIST = 0x14251F080, SPOOL = 0x142544250, SSIZE = 0x168,
  NOP = 0x140507A3B, FREE = 0x140507A10, DRAW_SCALED = 0x140506E40, DRAW_TURNED = 0x140506E40, THROWN_END = 0x14045BC20,
  SHIELD_START = 0x140450A80, SHIELD_LOADS = 0x181, FREE_ROWS = { 9, 14, 15, 11, 4 },
  ROW_LISTS = { 0x14251EF80, 0x14251EFC0, 0x14251F000, 0x14251F040, 0x14251F080 },   -- bosses, enemies, their shots, effects, solids
  -- constant data that looks like a Zero who holds shield 0-4 (+18: 0 or 1, +137: the shield, +1CA: 0 or 1, else the game crashes)
  SHIELD_OWNER = { [0] = 0x141CA04A0, 0x141CA06F8, 0x141CA038C, 0x141CA87F8, 0x141CA1D58 },
  SHIELD_FIRST = { [0] = 0x11150000, 0x400B0000, 0x29204A49, 0x2460621F, 0x332C0000 },   -- the first two colors of each
  KEYS = STEAM_ZERO + 0x250,   -- the newest entry of a list of the last frames; same bits as on the GBA
  PAD = 0x14256DDC0,           -- the buttons as read, in scenes and in the pause menu too
  RUNNER = 0x1423FE6D0, MESSAGE = 0x1426377F0, SCENES_AT = 0x141,   -- hold Start: scenes run faster
  SCENE_O = { SIZE = 16, COMMAND = 0x10, CLOCK = 0x138, WAIT = 0x13C, FADE = 0x1C8, BUTTONS = 0x1CC, BANNER = 0x1D8, KIND = 0x0C, STEP = 0x0D, COUNT = 0x10, PAGE = 0x20, NEXT = 0x28 },
  TILES = 0x1425E8E20, TILEKIND = 0x1425E87E0, CAMERA_Y = 0x1425E8804,
}
local STEAM_O = {
  KIND = 0x10, ID = 0x11, SLOT = 0x3B, SPRITES = 0x70, FLAGS = 0x12, UID = 0x30, X = 0xA0, Y = 0xA4, VX = 0xA8, VY = 0xAC,
  BODY = 0xC8, OPPONENT = 0xE0, HP = 0x118, OVERRIDE = 0x11E, DAMAGE = 0x11F, ELEMENT = 0x120,
  LAMP_Y = 0x130, BEND_Y = 0x140, HITDATA = 0x141,
  LIST = LIST8, FLAGS2 = 0x13, STATUS = 0xF4, MODE = 0x18, UPDATE = 0x20, PICTURE_SLOT = 0x36, TILE_ADD = 0x38, PALETTE = 0x3A,
  ANGLE = 0x3C, LAYER = 0x3D, PARENT = 0x48, DRAW = 0x68, DRAW_AT = 0x78, SHAPE = 0x80, TILE = 0x84, MIRROR = 0x88, FRAME = 0x8A,
  SIZE = 0x8C, ANIM = 0xC0, BODY2 = 0xD0, PLACE = 0xD8, OWNER = 0x128, CALLBACK = 0x100, SOLID = 0x40, SOLID_FLAG = 0x10, SOLID_BOX = 0x58,
  HIT_BOX = 0x150, AREA = 0x140, BOXES = 0x48, PARTS = 0x130,
}

local GAMES = {
  STEAM = { "Mega Man Zero/ZX Legacy Collection (Steam)", STEAM, STEAM_O },
  B4ZJ = { "Rockman Zero 4 (J)", GBA, GBA_O },
  B4ZE = { "Mega Man Zero 4 (US)", GBA_US, GBA_O },
  B6ZJ = { "Rockman Zero Collection (J, DS)", ds_map(0), DS_O },
  B6ZE = { "Mega Man Zero Collection (US, DS)", ds_map(0x1D00), DS_O },
}
local CODE_GBA, CODE_DS = 0x080000AC, 0x027FFE0C   -- where the 4-letter game code is
local A, O = GBA, GBA_O            -- the running game's addresses (set in find_game)
local GMODE_PLAY = 0x00000400   -- bytes 00 04 00 00, read as a little-endian u32
local ZMODE_BUSY = { [0x04] = true, [0x09] = true, [0x0A] = true }
local BASE_STAGE = 0x11
local ATTACK_C, NO_WEAPON, AMMO_FULL = 2, 2, 0xFF
local TANK_FULL, NOT_OWNED, ICEWOLF_TANK = 0x20, 0xFF, 4
local SWITCH_FRAMES = 6         -- type C switch must hold this long (0.1 s) before we follow it
local BOSS_INV_MAX = 90

-- "Ready" values that end a weapon's action (found by trial, docs/memory_map.md).
-- false = leave that byte alone.
local READY_RESET = {
  [3] = { false, 0x03, false },
  [4] = { 0x01, 0x02, 0x01 },
  [5] = { 0x01, false, false },
  [6] = { 0x01, 0x04, 0x00 },
  [7] = { false, 0x03, false },
}

---------------------------------------------------------------------- emulator adapter
local M = {}            -- memory: r8, r32, rp (pointer), w8
local host = nil        -- "bizhawk", "mgba" or "ce" (Cheat Engine, for the Steam version)
local MAX_STEP = 1      -- frames that may pass between two looks at the game
local ce_note = ""      -- Cheat Engine: last message, shown in the table
local on_ds = function() return false end
local BUILD = "2.0-beta.5 test 5"   -- shown in the log
local Log = { add = function() end, count = function() end, flush = function() end, step = function() end }  -- see "log file"
local function log(msg)
  Log.add("%s", msg)
  if host == "ce" then ce_note = msg; return end
  if console and console.log and host == "mgba" then console:log("[Z4DD] " .. msg)
  else print("[Z4DD] " .. msg) end
end

if memory and memory.read_u8 and event then
  host = "bizhawk"
  local BUS = "System Bus"
  on_ds = function()
    local ds = emu and emu.getsystemid and emu.getsystemid() == "NDS"
    BUS = ds and "ARM9 System Bus" or "System Bus"
    return ds
  end
  M.r8  = function(a) return memory.read_u8(a, BUS) end
  M.r32 = function(a) return memory.read_u32_le(a, BUS) end
  M.w8  = function(a, v) memory.write_u8(a, v, BUS) end
  M.w32 = function(a, v) memory.write_u32_le(a, v & 0xFFFFFFFF, BUS) end
  M.get = function(a, n) return memory.read_bytes_as_array(a, n, BUS) end     -- a block of memory...
  M.put = function(a, block)                                                  -- ...and back
    if BUS == "System Bus" then memory.write_bytes_as_array(a, block, BUS); return end
    for i = 1, #block, 4 do                        -- the DS ignores single bytes written to its video memory
      memory.write_u32_le(a + i - 1, block[i] | block[i + 1] << 8 | block[i + 2] << 16 | block[i + 3] << 24, BUS)
    end
  end
elseif callbacks and callbacks.add then
  host = "mgba"
  -- `emu` is nil until a game runs; the frame callback only fires while one does.
  M.r8  = function(a) return emu:read8(a) end
  M.r32 = function(a) return emu:read32(a) end
  M.w8  = function(a, v) emu:write8(a, v) end
  M.w32 = function(a, v) emu:write32(a, v & 0xFFFFFFFF) end
  M.get = function(a, n) return emu:readRange(a, n) end
  M.put = function(a, block)
    for i = 1, #block, 4 do emu:write32(a + i - 1, (string.unpack("<I4", block, i))) end
  end
elseif readBytes and openProcess and getMainForm then
  host = "ce"
  MAX_STEP = 15
  -- Reading byte by byte takes too long here: M.fetch() reads the object tables at once, and the
  -- functions below use that copy during the frame.
  local copies = {}
  function M.fetch(blocks)
    for i, b in ipairs(blocks) do copies[i] = { b[1], b[1] + b[2], readBytes(b[1], b[2], true) } end
  end
  function M.release() copies = {} end
  local function find(a)
    for _, c in ipairs(copies) do if a >= c[1] and a < c[2] then return c[3], a - c[1] + 1 end end
  end
  M.r8 = function(a)
    local t, i = find(a)
    if t then return t[i] end
    return readBytes(a, 1)
  end
  M.r32 = function(a)
    local t, i = find(a)
    if t then return t[i] | t[i + 1] << 8 | t[i + 2] << 16 | t[i + 3] << 24 end
    return readInteger(a) & 0xFFFFFFFF
  end
  M.rp = function(a) return M.r32(a) | M.r32(a + 4) << 32 end
  M.wn = function(a, bytes)              -- several bytes in one write
    local t, i = find(a)
    if t then for k, v in ipairs(bytes) do t[i + k - 1] = v end end
    writeBytes(a, bytes)
  end
  M.w8 = function(a, v) M.wn(a, { v }) end
  local function bytes(out, v, n)
    for i = 0, n - 1 do out[#out + 1] = v >> 8 * i & 0xFF end
    return out
  end
  M.w32 = function(a, v) M.wn(a, bytes({}, v, 4)) end
  M.wp  = function(a, v) M.wn(a, bytes({}, v, 8)) end
  M.get = function(a, n) return readBytes(a, n, true) end
  M.put = function(a, block) if block then writeBytes(a, block) end end
  M.fill = function(a, n, unit, value)
    local out = {}
    for i = 0, n - unit, unit do bytes(out, value(i), unit) end
    M.wn(a, out)
  end
else
  error("Z4DD: run this script in mGBA, BizHawk or Cheat Engine")
end
M.rp, M.wp = M.rp or M.r32, M.wp or M.w32
-- n bytes from a on; value(i) gives each pointer-sized part
M.fill = M.fill or function(a, n, unit, value)
  for i = 0, n - unit, unit do M.w32(a + i, value(i)) end
end
-- Type and item together. On Steam in one write: the game would crash on a pair that doesn't exist.
function M.weapon(t, item)
  if M.wn then M.wn(A.WTYPE, { t, t, M.r8(A.WTYPE + 2), item })
  else M.w8(A.WTYPE, t); M.w8(A.WITEM, item) end
end

local function script_dir()
  if host == "mgba" and script and script.dir then return script.dir end
  if host == "ce" then       -- the folder of the opened or saved table
    local form = getMainForm()
    local file = form.SaveDialog1.Filename
    if file == "" then file = form.OpenDialog1.Filename end
    return file:match("^(.*)[/\\][^/\\]*$") or "."
  end
  local src = debug.getinfo(1, "S").source:gsub("^@", "")
  return src:match("^(.*)[/\\][^/\\]*$") or "."
end
local DIR = script_dir()
local function path(name)
  if name:match("^%a:[/\\]") or name:match("^[/\\]") then return name end
  return DIR .. "/" .. name
end

---------------------------------------------------------------------- log file
-- Lines are collected and written once per second. Log.step (further down) looks at the state after each frame.
if SETTINGS.LOG_FILE ~= "" then
  local lines, calls, file = {}, 0, nil
  local KEEP = 1000000                             -- bytes; a larger log becomes ..._old.txt at the next start
  function Log.open()                              -- at the start: Cheat Engine knows its table's folder only then
    file = path(SETTINGS.LOG_FILE)
    local f = io.open(file, "rb")
    if not f then return end
    local size = f:seek("end")
    f:close()
    if size > KEEP then
      local old = file:gsub("%.%w+$", "") .. "_old.txt"
      os.remove(old); os.rename(file, old)
    end
  end
  Log.counts = {}
  function Log.count(name) Log.counts[name] = (Log.counts[name] or 0) + 1 end
  function Log.add(...) lines[#lines + 1] = os.date("%H:%M:%S ") .. string.format(...) end
  function Log.flush(now)
    calls = calls + 1
    if #lines == 0 or not file or not now and calls % 60 ~= 0 then return end
    local out = io.open(file, "a")
    if out then out:write(table.concat(lines, "\n"), "\n"); out:close()
    elseif not Log.failed then Log.failed = true; lines = {}; log("cannot write the log file") end
    lines = {}
  end
  Log.on = true
end

---------------------------------------------------------------------- weapon pool
local POOL = {}
for _, w in ipairs(WEAPONS) do
  if host == "ce" and w[1] == 0x05 and w[2] == 0x05 then
    -- Gear Bomb: when a gear's time runs out, the Steam game reads its hit data from a wrong place,
    -- overwrites its own memory and crashes (docs/findings.md). Not caused by this script.
  elseif w[1] >= 3 and w[1] <= 7 then
    POOL[#POOL + 1] = { type = w[1], item = w[2], name = w[3], power = w[4],
                        id = string.format("%02X%02X", w[1], w[2]) }
  else
    log(string.format("weapon %s skipped: type %d is not 3-7", tostring(w[3]), w[1]))
  end
end
if SETTINGS.RANDOMIZE and #POOL == 0 then error("Z4DD: the weapon pool is empty") end

local function filter(list, keep)
  local out = {}
  for _, w in ipairs(list) do if keep(w) then out[#out + 1] = w end end
  return out
end

-- Two weapons of different types; neither was in the previous pair (when the pool allows).
local function roll_pair(old)
  local function fresh(w) return not old or (w ~= old[1] and w ~= old[2]) end
  local c1 = filter(POOL, fresh)
  if #c1 == 0 then c1 = POOL end
  local w1 = c1[math.random(#c1)]
  local c2 = filter(POOL, function(w) return w.type ~= w1.type and fresh(w) end)
  if #c2 == 0 then c2 = filter(POOL, function(w) return w.type ~= w1.type end) end
  if #c2 == 0 then c2 = filter(POOL, function(w) return w ~= w1 end) end
  if #c2 == 0 then c2 = { w1 } end
  return { w1, c2[math.random(#c2)] }
end

---------------------------------------------------------------------- traits
-- damage/speed: multipliers. rapid: shorter cooldown. boss_inv: boss invincibility frames.
-- wild: every shot turns by a random angle, WILD_MIN to this many degrees either way.
-- color: red, green, blue (0-1) of the weapon in the game; the overlay's badge has the same color.
local WILD_MIN = 15      -- less than this is hardly visible
local NORMAL = { id = "" }
local TRAITS = {
  heavy    = { id = "heavy",    color = { 0.70, 0.35, 1.00 }, damage = 2,    speed = 0.5 },
  heavy2   = { id = "heavy",    color = { 0.70, 0.35, 1.00 }, damage = 2 },                -- weapons without a shot to slow down
  swift    = { id = "swift",    color = { 0.30, 1.00, 0.45 }, speed = 2 },
  rapid    = { id = "rapid",    color = { 1.00, 1.00, 1.00 }, damage = 0.5,  rapid = true, boss_inv = 30 },  -- about 3 times the shots
  rapid2   = { id = "rapid",    color = { 1.00, 1.00, 1.00 }, damage = 0.75, rapid = true, boss_inv = 30 },  -- blades: 1.6 times the swings
  wild     = { id = "wild",     color = { 1.00, 0.45, 0.80 }, wild = 45 },
  thunder  = { id = "thunder",  color = { 1.00, 0.90, 0.15 }, element = 1 },
  fire     = { id = "fire",     color = { 1.00, 0.30, 0.10 }, element = 2 },
  ice      = { id = "ice",      color = { 0.35, 0.80, 1.00 }, element = 3 },
  -- Lamp. light: damage for its light, which has none; without damage an element does nothing
  thunder2 = { id = "thunder",  color = { 0.25, 1.00, 0.25 }, element = 1, light = 1 },
  fire2    = { id = "fire",     color = { 1.00, 0.30, 0.10 }, element = 2, light = 1 },
  ice2     = { id = "ice",      color = { 0.35, 0.80, 1.00 }, element = 3, light = 1 },
  rgb      = { id = "rgb",      color = { 1.00, 0.30, 0.60 }, rgb = 60, light = 1 },
             -- once through the rainbow in 60 frames; the element goes with the color (rgb_step)
  -- Visible traits, see "visible traits" below
  homing   = { id = "homing",   color = { 0.30, 1.00, 0.45 }, homing = 8 },   -- degrees per frame
  triple   = { id = "triple",   color = { 1.00, 0.60, 0.20 }, triple = 18 },  -- degrees between the shots
  wave     = { id = "wave",     color = { 0.20, 0.95, 0.85 }, wave = true },
  gemini   = { id = "gemini",   color = { 1.00, 0.35, 0.40 }, gemini = true },
  spin     = { id = "spin",     color = { 0.75, 1.00, 0.25 }, spin = true },
  giant    = { id = "giant",    color = { 1.00, 0.80, 0.20 }, giant = 1.5, damage = 2 },
  giant2   = { id = "giant",    color = { 1.00, 0.80, 0.20 }, giant = 2 },   -- Lamp; larger parts would be cut off
  orbit    = { id = "orbit",    color = { 0.50, 0.58, 1.00 }, orbit = true },
  -- Shields that float in front of Zero. tint: in the trait's color, others keep their own
  barrier  = { id = "barrier",  color = { 0.40, 0.75, 1.00 }, barrier = true },
  reflect  = { id = "reflect",  color = { 0.85, 0.93, 1.00 }, barrier = true, tint = true, reflect = true },
  recoil   = { id = "recoil",   color = { 1.00, 0.45, 0.20 }, touch = 8 },  -- damage; a parry, see recoil_step
  carpet   = { id = "carpet",   color = { 0.90, 0.40, 1.00 }, barrier = true, tint = true, carpet = true, ram = 6 },  -- ram: damage of a flying one
  giant3   = { id = "giant",    color = { 1.00, 0.80, 0.20 }, barrier = true, size = 2 },
  rapid3   = { id = "rapid",    color = { 1.00, 1.00, 1.00 }, damage = 0.75, rapid = true, boss_inv = 30 },  -- rods
}
local ARC = { ["0307"] = true, ["0310"] = true, ["0311"] = true }  -- shots that fly in an arc
local SHORT_RANGE = { ["0307"] = true, ["0310"] = true }  -- a slower shot would not reach anything
local NO_DAMAGE = { ["0312"] = true, ["0400"] = true, ["0401"] = true }  -- lamp, two shields
-- The game's own element (no point in rolling it again)
local OWN_ELEMENT = { ["0304"] = "fire", ["0307"] = "ice", ["030A"] = "fire", ["0502"] = "fire" }
-- Their explosions keep the original element, so they get no element trait
local FIXED_ELEMENT = { ["0501"] = true, ["0503"] = true, ["0507"] = true, ["0509"] = true, ["050A"] = true }

-- A bomb this strong kills most enemies before they burn, freeze or get shocked: no element trait
local STRONG_BOMB = 8
local function strong_bomb(w) return w.type == 5 and (tonumber(w.power:match("%d+")) or 0) >= STRONG_BOMB end

-- The game moves these shots only straight ahead (or only up: 030C) and ignores the other half of
-- their speed: for a wild shot, that half is added to the position here (drift).
local STRAIGHT = { ["030C"] = true }
for id in ("0302 0303 0304 0308 030A 030D 030E 030F 0505 0507 0508"):gmatch("%x+") do STRAIGHT[id] = true end
-- Lamp Burner and Bend Laser: the game sets the height every frame from a start height kept here
local START_Y = { ["0304"] = "LAMP_Y", ["030E"] = "BEND_Y" }

local function trait_choices(w)
  if NO_DAMAGE[w.id] then return {} end
  if w.type == 7 then return { TRAITS.heavy2, TRAITS.rapid2 } end
  if w.type ~= 3 and w.type ~= 5 then return { TRAITS.heavy2 } end   -- shields, rods
  local out = { SHORT_RANGE[w.id] and TRAITS.heavy2 or TRAITS.heavy, TRAITS.swift, TRAITS.rapid,
                TRAITS.wild }
  if not FIXED_ELEMENT[w.id] and not strong_bomb(w) then
    local el = filter({ TRAITS.thunder, TRAITS.fire, TRAITS.ice },
      function(t) return t.id ~= OWN_ELEMENT[w.id] end)
    out[#out + 1] = el[math.random(#el)]
  end
  return out
end

-- Which trait how often: { trait, share }, ...
local function trait_odds(w)
  local T, old = TRAITS, trait_choices(w)
  -- The same percentages for every weapon of a type. A trait that a weapon cannot have is left out
  -- here, and its share becomes "no trait".
  local out = {}
  local function add(t, share) out[#out + 1] = { t, share } end
  add(T.orbit, 10)
  if w.id == "0312" then                            -- the Lamp is a type of its own
    add(T.fire2, 15); add(T.ice2, 15); add(T.thunder2, 15); add(T.rgb, 15); add(T.gemini, 15); add(T.giant2, 5)
  elseif w.type == 4 then
    add(T.reflect, 25); add(T.recoil, 25); add(T.barrier, 15); add(T.carpet, 15); add(T.giant3, 5)
  elseif w.type >= 6 then
    add(T.wave, 15); add(T.gemini, 15); add(T.spin, 15); add(T.giant, 5)
    add(w.type == 7 and T.rapid2 or T.rapid3, 15); add(T.heavy2, 15)
  else
    if w.id ~= "0304" then add(T.homing, 20); add(T.triple, 20) end   -- not for Lamp Burner
    for _, t in ipairs(old) do if t ~= T.swift then add(t, 10) end end
  end
  local rest = 100
  for _, o in ipairs(out) do rest = rest - o[2] end
  add(NORMAL, rest)
  return out
end

local function roll_traits(pair)
  local out = {}
  for i, w in ipairs(pair) do
    local odds, sum = SETTINGS.TRAITS and trait_odds(w) or { { NORMAL, 1 } }, 0
    for _, o in ipairs(odds) do sum = sum + o[2] end
    local at = math.random() * sum
    for _, o in ipairs(odds) do
      out[i] = o[1]
      at = at - o[2]
      if at < 0 then break end
    end
  end
  return out
end

local function scale(n, mult) return math.max(1, math.floor(n * mult + 0.5)) end

-- "5x4" = 4 hits of 5, "4/7" = two parts: scale the damage, keep the number of hits
local function shown_power(w, trait)
  local own = trait.light or trait.touch or trait.ram
  if own then return tostring(own) end
  if not trait.damage then return w.power end
  return (w.power:gsub("(x?)(%d+)", function(x, n)
    n = tonumber(n)
    return (x == "x" or n == 0) and x .. n or tostring(scale(n, trait.damage))
  end))
end

---------------------------------------------------------------------- state
local PERIOD_F = math.max(1, math.floor(SETTINGS.PERIOD * 60 + 0.5))
local BUFFER_F = math.max(0, math.floor(SETTINGS.BUFFER * 60 + 0.5))

-- The one state table; every output is a view of it.
local S = {
  pair = nil,          -- { weapon1, weapon2 }
  traits = nil,        -- { trait1, trait2 }, entries of TRAITS or NORMAL
  slot = 1,            -- active weapon (type C switch 0 -> 1, 1 -> 2)
  remaining = PERIOD_F,-- frames until the next roll
  rolls = 0,
  shuffles = 0,        -- weapons changed by the Card Key
  scene = "waiting",   -- play, talk (dialogue/menu), stopped (pause/title/death/loading)
  running = false,     -- countdown running this frame
}
local last_igt = nil
local was_play = false
local mismatch, switch_hold, tick = 0, 0, 0
local thrust_wait = 0
local steps = 1         -- game frames since the last look
local pending = true    -- a rolled pair waits to be written (first play frame)

-- What is the game doing? "jump" = IGT moved back or too far (savestate/save loaded; on Steam also
-- a death: the collection's Save-Assist puts the time back).
local function read_scene()
  local igt = M.r32(A.IGT)
  local d = last_igt and (igt - last_igt) or nil
  last_igt = igt
  if d == nil or d < 0 or d > MAX_STEP then return "jump" end
  steps = d
  if d == 0 then return "stopped" end
  if M.r32(A.GMODE) ~= GMODE_PLAY or ZMODE_BUSY[M.r8(A.ZMODE1)] then return "talk" end
  return "play"
end

local function reset_ready(wtype)
  local v = READY_RESET[wtype]
  if not v then return end
  for i = 1, 3 do
    if v[i] then M.w8(A.READY + i - 1, v[i]) end
  end
end

local function apply_weapon()
  local w = S.pair[S.slot]
  M.weapon(w.type, w.item)
  if M.r8(A.WDISP) == NO_WEAPON then M.w8(A.WDISP, w.type) end
  reset_ready(w.type)
  -- Changed in the middle of an attack: end it, or Zero can stay stuck in it (rod -> shot/blade)
  if M.r8(A.READY) == 0x03 then M.w8(A.READY, 0x01) end
  mismatch = 0
end

-- Safety net: Zero stuck in an attack. No real attack keeps these bytes unchanged for more than
-- 69 frames (all 54 weapons measured), except a shield, which is held up as long as B is.
local STUCK_FRAMES = 120
local stuck_for, stuck_key = 0, nil
local function release_stuck()
  local key = M.r8(A.READY) | M.r8(A.READY + 1) << 8 | M.r8(A.READY + 2) << 16
  if key & 0xFF ~= 0x03 or key ~= stuck_key or M.r8(A.WTYPE) == 4 then
    stuck_for, stuck_key = 0, key
    return
  end
  stuck_for = stuck_for + 1
  if stuck_for >= STUCK_FRAMES then
    M.w8(A.READY, 0x01)
    stuck_for = 0
    log("Zero was stuck in an attack: released")
  end
end

local function holds_rolled_weapon()
  local t, i = M.r8(A.WTYPE), M.r8(A.WITEM)
  for _, w in ipairs(S.pair) do
    if w.type == t and w.item == i then return true end
  end
  return false
end

-- Cooldown boost: end the weapon's action early once it reached its "used" value.
local function cooldown_step()
  local t = S.pair[S.slot].type
  local r0, r1 = M.r8(A.READY), M.r8(A.READY + 1)
  if (t == 3 and r1 == 0x02) or (t == 5 and r0 == 0x03) or (t == 7 and r1 == 0x02) then
    reset_ready(t)
  elseif t == 6 and r1 == 0x02 then
    thrust_wait = thrust_wait + 5
    if thrust_wait > 10 then reset_ready(t); thrust_wait = 0 end
  else
    thrust_wait = 0
  end
end

-- Traits work on the live objects. Each frame:
-- 1. read every weapon object; a new one takes the trait of the weapon in use;
-- 2. an enemy lost HP to a hit that used the original damage (first frame of a shot, blades and
--    rods: the game sets their hit data again during the swing): correct its HP;
-- 3. write damage, element and speed for the next frame.
local shots, enemy_hp = {}, {}
-- What we wrote into each slot of the weapon objects. It outlives the shot: the game does not always
-- clear the damage and element of a slot, and a new shot must not take our old values for the game's.
local marks = {}
local copies = {}         -- weapon objects made and moved by the visible traits: address -> the slot's old values
local function forget_objects() shots, enemy_hp, marks = {}, {}, {} end

local function r16(a) return M.r8(a) | M.r8(a + 1) << 8 end
local function r32s(a)
  local v = M.r32(a)
  return v >= 0x80000000 and v - 0x100000000 or v
end
local function w32(a, v)
  v = math.floor(v + 0.5)
  if M.wn then return M.wn(a, { v & 0xFF, v >> 8 & 0xFF, v >> 16 & 0xFF, v >> 24 & 0xFF }) end
  for i = 0, 3 do M.w8(a + i, (v >> (8 * i)) & 0xFF) end
end
local function scale_speed(a, mult) w32(a, r32s(a) * mult) end
local function turn(a, degrees)
  local x, y, r = r32s(a + O.VX), r32s(a + O.VY), math.rad(degrees)
  w32(a + O.VX, x * math.cos(r) - y * math.sin(r))
  w32(a + O.VY, x * math.sin(r) + y * math.cos(r))
end

-- A wild shot the game moves along one axis only: move it along the other one too.
local function drift(s, a)
  -- the game changed the ignored half itself: a new direction, not ours
  local keep_x, keep_y = r32s(a + O.VX) == s.vx, r32s(a + O.VY) == s.vy
  local x, y = r32s(a + O.X), r32s(a + O.Y)
  if s.start_y then
    local y0 = r32s(a + s.start_y)
    if s.x and x ~= s.x and keep_y and math.abs(y0 - y) < 0x1000 then w32(a + s.start_y, y0 + s.vy * steps) end
  elseif s.x then
    if x ~= s.x and y == s.y and keep_y then y = y + s.vy * steps; w32(a + O.Y, y)
    elseif x == s.x and y ~= s.y and keep_x then x = x + s.vx * steps; w32(a + O.X, x) end
  end
  s.x, s.y = x, y
end

-- A shot whose speed we changed is gone: clear the speed, or the next shot in this slot inherits it
-- (the game sets only the half it uses).
local function clear_speed(s, a)
  if s and s.sped and M.r8(a + O.FLAGS) & 1 == 0 then
    s.sped = nil
    w32(a + O.VX, 0); w32(a + O.VY, 0)
  end
end

-- IDs of weapon objects. Slots keep the hit data of the object before, so the data alone can make the gun in Zero's
-- hand look like an attack. And a shot or bomb of the other weapon can still fly when a blade or rod is swung.
local HELD_GUN = 0x03
local FLYING = {}
for id in ("04 05 06 07 08 0B 0F 11 12 13 14 16 17 18 1A 1B 1F 20 22 23 24 25 26 2C 2E 2F 34 35 36"):gmatch("%x+") do
  FLYING[tonumber(id, 16)] = true
end

local function read_shots()
  local active, wtype = S.traits[S.slot], S.pair[S.slot].type
  local flies = wtype == 3 or wtype == 5
  for i = 0, A.WPOOL_N - 1 do
    local a = A.WPOOL + i * A.WPOOL_SIZE
    local defs = M.rp(a + O.BODY)
    clear_speed(shots[i], a)
    if copies[a] or M.r8(a + O.KIND) ~= 1 or M.r8(a + O.ID) == HELD_GUN or defs >> 24 ~= O.HITDATA or M.r8(defs) ~= 0 or M.r8(defs + 1) ~= 0 then
      shots[i] = nil                       -- not an attack of Zero's
    else
      -- The ID byte belongs to the slot, not to the shot: a slot that comes back to life is a new shot
      local s, live = shots[i], M.r8(a + O.FLAGS) & 1 == 1
      if not s or (live and not s.live) then s = { trait = active, wtype = wtype, arc = ARC[S.pair[S.slot].id],
        straight = STRAIGHT[S.pair[S.slot].id], start_y = O[START_Y[S.pair[S.slot].id]] }; shots[i] = s end
      if not flies and not FLYING[M.r8(a + O.ID)] then s.trait = active; s.wtype = wtype end   -- blades and rods keep one object
      s.live = live
      s.over = M.r8(a + O.OVERRIDE)
      local d = M.r8(a + O.DAMAGE)
      local m = marks[i] or {}; marks[i] = m
      s.left = s.over & 1 == 1 and m.wrote == d         -- the damage in there is ours
      s.ours = s.left and m.defs == defs
      if s.left and not s.ours then s.natural = M.r8(defs + 3)
      elseif s.ours then s.natural = m.natural
      else
        s.natural = s.over & 1 == 1 and d or M.r8(defs + 3)
        m.wrote, m.forced = nil, s.over & 1 == 0        -- forced: the game had not set the flag itself
      end
      m.natural, m.defs = s.natural, defs
    end
  end
end

local correct_hit
do
-- An enemy names only the last thing it touched. When that is Zero himself: which attack hit it?
local function hit_by(enemy)
  local other, by_copy
  for i = 0, A.WPOOL_N - 1 do
    local w, s = A.WPOOL + i * A.WPOOL_SIZE, shots[i]
    if (copies[w] or s and s.live) and M.r8(w + O.STATUS) & 4 == 4 then   -- it hit something in this frame
      if M.rp(w + O.OPPONENT) == enemy + O.BODY then return s end         -- a copy: nil, its damage is right already
      if s then other = s else by_copy = true end                         -- (it names only one enemy, too)
    end
  end
  return not by_copy and other or nil
end

function correct_hit(key, a)
  local hp, uid = r16(a + O.HP), M.r8(a + O.UID)
  local old = enemy_hp[key]
  if old and old.uid == uid and hp > 0 and hp < old.hp then
    local off = M.rp(a + O.OPPONENT) - O.BODY - A.WPOOL
    local s = off >= 0 and off % A.WPOOL_SIZE == 0 and shots[off // A.WPOOL_SIZE]
    if M.rp(a + O.OPPONENT) == A.ZOBJ + O.BODY then s = hit_by(a) end
    if s and s.trait.damage and not s.ours then
      hp = math.max(1, old.hp - scale(old.hp - hp, s.trait.damage))
      M.w8(a + O.HP, hp & 0xFF); M.w8(a + O.HP + 1, hp >> 8)
    end
  end
  enemy_hp[key] = { uid = uid, hp = hp }
end
end

local function traits_step()
  read_shots()
  for i = 0, A.EPOOL_N - 1 do correct_hit(i, A.EPOOL + i * A.EPOOL_SIZE) end
  correct_hit("boss", A.BOSS)
  for i, s in pairs(shots) do
    local a, t, m = A.WPOOL + i * A.WPOOL_SIZE, s.trait, marks[i]
    if s.live then
      local over = s.over
      if t.damage and s.natural > 0 and s.natural < 0xFF then
        m.wrote = math.min(0xFE, scale(s.natural, t.damage))
        M.w8(a + O.DAMAGE, m.wrote); over = over | 1
      elseif t.light and s.natural == 0xFF then
        m.wrote = t.light
        M.w8(a + O.DAMAGE, m.wrote); over = over | 1
      elseif s.left then                                -- left behind by the last shot in this slot
        M.w8(a + O.DAMAGE, s.natural); m.wrote = nil
        if m.forced then over = over & ~1 end
      end
      if t.element then
        if over & 2 == 0 or m.element then m.element = t.element end
        M.w8(a + O.ELEMENT, t.element); over = over | 2
      elseif m.element then
        if over & 2 == 2 and M.r8(a + O.ELEMENT) == m.element then over = over & ~2 end
        m.element = nil
      end
      if over ~= s.over then M.w8(a + O.OVERRIDE, over) end
      if (t.speed or t.wild) and not s.sped
        and (M.r32(a + O.VX) ~= 0 or (s.wtype == 3 and M.r32(a + O.VY) ~= 0)) then
        s.sped = true                      -- once per shot
        if t.wild then
          local angle = WILD_MIN + math.random() * (t.wild - WILD_MIN)
          turn(a, math.random() < 0.5 and -angle or angle)
          if s.straight then s.vx, s.vy = r32s(a + O.VX), r32s(a + O.VY) end
        end
        if t.speed then
          scale_speed(a + O.VX, t.speed)
          if s.wtype == 3 and not s.arc then scale_speed(a + O.VY, t.speed) end   -- arcs keep their height
        end
      end
      if s.vx then drift(s, a) end
    end
  end
end

-- Give the weapon's palette the color of its trait: each color keeps its brightness.
-- keep_white (Lamp): the whiter a bright color was, the whiter it stays, or its light would be one flat color.
local function tinted_color(v, color, keep_white)
  local r, g, b = v & 31, v >> 5 & 31, v >> 10 & 31
  local light = math.min(31, (r * 3 + g * 6 + b) / 8)
  local most = math.max(r, g, b)
  if keep_white and most >= 24 then
    local white = math.min(r, g, b) / most
    color = { color[1] + (1 - color[1]) * white, color[2] + (1 - color[2]) * white, color[3] + (1 - color[3]) * white }
  end
  return math.floor(light * color[1]) | math.floor(light * color[2]) << 5 | math.floor(light * color[3]) << 10
end

-- Emulators: change the palette buffer. The game loads the weapon's own colors again now and then;
-- anything that is not our color is one of those.
local own_color, our_color = {}, {}
local function tint_step(color)
  local lamp = S.pair[S.slot].id == "0312"
  local changed = false
  for i = 1, 15 do
    local a = A.WPALETTE + i * 2
    local v = r16(a)
    if v ~= our_color[i] then own_color[i] = v end
    local want = own_color[i]
    if color then
      want = tinted_color(want, color, lamp)
      our_color[i] = want
    else
      our_color[i] = nil
    end
    if v ~= want then changed = true; M.w8(a, want & 0xFF); M.w8(a + 1, want >> 8) end
  end
  -- DS: the buffer is already on the screen when the script runs, and some attacks load their own colors in every
  -- frame. So change the colors on the screen too.
  if changed and A.WCOLORS then
    for i = 0, 28, 4 do M.w32(A.WCOLORS + i, M.r32(A.WPALETTE + i)) end
  end
end

-- Steam: the game loads the colors every frame and draws at once, too fast for a correction. So change
-- what it loads: every picture of a weapon in the loaded sprite data has a copy of its 15 colors.
-- They are found when the weapon is first seen in use, and get their own colors back afterwards.
local BACK, AHEAD = 0x18000, 0x1000   -- search this far from the object's sprite pointer
local spots = {}                      -- weapon ID -> { [own colors] = { addresses } }
local changed = {}                    -- { address, own colors, our colors }
local steam_color, steam_weapon, search_due = nil, nil, 0
local function bytes_at(a, n)
  local t, out = readBytes(a, n, true), {}
  if not t then return nil end
  for i = 1, #t, 4096 do out[#out + 1] = string.char(table.unpack(t, i, math.min(i + 4095, #t))) end
  return table.concat(out)
end
local function recolor(list, own, color)
  local out, lamp = {}, S.pair[S.slot].id == "0312"
  for i = 1, #own, 2 do
    local v = tinted_color(own:byte(i) | own:byte(i + 1) << 8, color, lamp)
    out[#out + 1] = v & 0xFF; out[#out + 1] = v >> 8
  end
  local ours = string.char(table.unpack(out))
  for _, a in ipairs(list) do
    if bytes_at(a, #own) == own then
      writeBytes(a, out)
      changed[#changed + 1] = { a, own, ours }
    end
  end
end
local function restore_colors()
  for _, c in ipairs(changed) do    -- only where our colors still are: the data may be gone
    if bytes_at(c[1], #c[3]) == c[3] then writeBytes(c[1], { c[2]:byte(1, -1) }) end
  end
  changed = {}
end
local function is_ours(colors)
  for _, c in ipairs(changed) do if c[3] == colors then return true end end
  return false
end
local function tint_steam(color)
  local id = S.pair[S.slot].id
  if color ~= steam_color or id ~= steam_weapon then
    local before = {}                              -- our last colors, or its own -> its own
    if id == steam_weapon then for _, c in ipairs(changed) do before[c[3]], before[c[2]] = c[2], c[2] end end
    restore_colors()
    steam_color, steam_weapon, search_due = color, id, 0
    if color then for own, list in pairs(spots[id] or {}) do recolor(list, own, color) end end
    -- The game loads the colors only with a new picture (RGB: the Lamp's stays the same): change them on the screen too
    if next(before) then
      for n = 1, 2 do
        local row = A.WSLOTS + n * 32 + 2
        local own = before[bytes_at(row, 30)]
        local new = own
        for _, c in ipairs(own and changed or {}) do if c[2] == own then new = c[3]; break end end
        if new then writeBytes(row, { new:byte(1, -1) }) end
      end
    end
  end
  if not color or M.r8(A.READY) ~= 0x03 or tick < search_due then return end   -- learn during attacks
  -- RGB: the colors on the screen can still be the last ones of ours
  if S.traits[S.slot].rgb and next(spots[id] or {}) then return end
  local own, tried, row = nil, {}, nil
  for i = 0, A.WPOOL_N - 1 do
    local a = A.WPOOL + i * A.WPOOL_SIZE
    local n = M.r8(a + O.SLOT)      -- its color slot: 1 or 2 (more: colors shared with other things)
    -- ID 4 is the plain bullet, which has the buster's colors
    if M.r8(a + O.KIND) == 1 and M.r8(a + O.FLAGS) & 1 == 1 and M.r8(a + O.ID) ~= 4 and (n == 1 or n == 2) then
      row = row or A.WSLOTS + n * 32 + 2
      own = own or bytes_at(row, 30)
      if not own or is_ours(own) then return end
      local from = M.rp(a + O.SPRITES) - BACK
      -- more than one object can be live (an old one keeps its flag): try each sprite pointer
      local data = from > 0 and not tried[from] and bytes_at(from, BACK + AHEAD)
      tried[from] = true
      local list, at = {}, 0
      while data do
        at = data:find(own, at + 1, true)
        if not at then break end
        list[#list + 1] = from + at - 1
      end
      if #list > 0 then
        spots[id] = spots[id] or {}
        spots[id][own] = list
        recolor(list, own, color)
        -- this attack has already loaded the old ones
        local c = changed[#changed]
        if c and c[2] == own then writeBytes(row, { c[3]:byte(1, -1) }) end
        return
      end
    end
  end
  search_due = tick + 6             -- not found: the colors come from somewhere else
end

-- RGB: red, yellow, green, cyan, blue, magenta and back
local rainbows = {}
local function rainbow(t)
  -- Steam: every change writes to all pictures of the weapon, so only every 4 frames
  local part = (A.WSLOTS and tick // 4 * 4 or tick) % t.rgb / t.rgb
  if rainbows[part] then return rainbows[part] end
  local out = {}
  rainbows[part] = out
  for i = 1, 3 do
    out[i] = math.max(0, math.min(1, math.abs((part * 6 + 8 - i * 2) % 6 - 3) - 1))
  end
  return out
end

-- Red burns, yellow and green shock, cyan and blue freeze: a third of the time each
local function rgb_step(t)
  local part = (tick % t.rgb / t.rgb + 5 / 24) % 1
  t.element = part < 1 / 3 and 2 or part < 2 / 3 and 1 or 3
end

local tinted = false
local function tint(color)
  if A.WSLOTS then
    if color or steam_color then tint_steam(color) end
    return
  end
  if color or tinted then tint_step(color) end
  tinted = color ~= nil
end

---------------------------------------------------------------------- visible traits (GBA, DS)
-- Traits that change what an attack does. Some need more weapon objects than the game made: they
-- take free slots from the game's own list. Two kinds of them:
--   Triple:  a copy the game moves itself, like any other shot;
--   others:  a copy with an update function that only returns, moved by this script (in `copies`).
-- No object of the game itself has that function, so forgotten copies (savestate) can be told apart.
local V = {}
do
local KEEP_FREE = 6                                   -- the game keeps this many slots for itself
local THROWN = 0x0A                                   -- ID of a weapon thrown away with SELECT
local LIGHT = 0x2F                                    -- ID of the Lamp's light, shown every other frame
local tracks, swings, waves, spin, gemini, giants, orbit = {}, {}, {}, nil, nil, {}, nil
local barrier = nil
local attack, attack_part = 0, 0                      -- frames since the present attack started, the game's byte for its part
local last_weapon, stopped_for = nil, 0

local function w16(a, v) M.w8(a, v & 0xFF); M.w8(a + 1, v >> 8 & 0xFF) end
local function s16(a) local v = r16(a); return v >= 0x8000 and v - 0x10000 or v end
local function round(v) return math.floor(v + 0.5) end

-- All live objects of a list, or nil if the list is not as expected. all: check the number of free slots too
local function chain(list, pool, size, count, all)
  local L = O.LIST
  local head = list + L.HEAD
  local out, prev, a = {}, head, M.rp(head)
  while a ~= head do
    local off = a - pool
    if off < 0 or off % size ~= 0 or off >= size * count or #out >= count or M.rp(a + L.PREV) ~= prev then return nil end
    out[#out + 1] = a
    prev, a = a, M.rp(a)
  end
  if all and (M.rp(list + L.LAST) ~= prev or #out + r16(list + L.FREE) ~= count) then return nil end
  return out
end
local function objects() return chain(A.WLIST, A.WPOOL, A.WPOOL_SIZE, A.WPOOL_N, true) end

-- Steam: the game's next frame has started, its lists must not change now
local function late() return host == "ce" and readInteger(A.IGT) ~= last_igt end

-- The first free slot of a list with at least `keep` free ones: its address, old values and ID
local function free_slot(list, size, keep)
  local L = O.LIST
  local o = M.rp(list + L.FIRST_FREE)
  if o == 0 or r16(list + L.FREE) < keep or late() then return nil end
  local old = {}
  for i = L.DATA, size - L.UNIT, L.UNIT do old[i] = M.rp(o + i) end
  return o, old, M.r8(o + O.UID)            -- the ID belongs to the slot
end
-- Give it its values (by offset, missing ones are 0), then link it in at the end, as the game does it
local function link(list, size, o, id, values)
  local L = O.LIST
  local last = M.rp(list + L.LAST)
  M.wp(list + L.FIRST_FREE, M.rp(o))
  w16(list + L.FREE, r16(list + L.FREE) - 1)
  M.fill(o + L.DATA, size - L.DATA, L.UNIT, function(i) return values[i + L.DATA] or 0 end)
  M.w8(o + O.UID, id)
  M.wp(o, list + L.HEAD); M.wp(o + L.PREV, last)
  M.wp(last, o); M.wp(list + L.LAST, o)
end

local function moved(v, from, to)   -- a pointer into the object itself moves along
  if v >= from and v < from + A.WPOOL_SIZE then return v - from + to end
  return v
end

-- A free slot with the values of src (or of a record of it)
local function take(src, record)
  local o, old, id = free_slot(A.WLIST, A.WPOOL_SIZE, KEEP_FREE)
  if not o then return nil end
  local values = {}
  for i = O.LIST.DATA, A.WPOOL_SIZE - O.LIST.UNIT, O.LIST.UNIT do
    values[i] = moved(record and record[i] or M.rp(src + i), src, o)
  end
  link(A.WLIST, A.WPOOL_SIZE, o, id, values)
  return o, old
end

local function forget_hits(o)
  for i = O.OPPONENT, O.OPPONENT + 0x1C, 4 do M.w32(o + i, 0) end
  if O.CALLBACK then M.wp(o + O.CALLBACK, 0) end      -- (part of the others above)
end

local function copy(src, record)
  local o, old = take(src, record)
  if not o then return nil end
  M.wp(o + O.UPDATE, A.NOP)
  forget_hits(o)
  Log.count("copies")
  copies[o] = old
  return o
end

-- The game frees the slot in its next frame. The next object there must not inherit what we changed.
local function release(o)
  local old = copies[o]
  copies[o] = nil
  if M.rp(o + O.UPDATE) ~= A.NOP then return end
  if old then
    for _, i in ipairs({ O.ANGLE, O.DRAW, O.SHAPE, O.SIZE, O.VX, O.VY, O.OVERRIDE - 2, O.ELEMENT }) do
      local at = i // O.LIST.UNIT * O.LIST.UNIT
      local v = old[at] or 0
      -- The game may draw the ended object once more. In a slot it never used this is 0: the Steam game crashed there
      if i == O.DRAW and v == 0 then v = A.BEAM.DRAW end
      M.wp(o + at, v)
    end
  end
  M.w8(o + O.KIND, 1)                                -- all objects of this list have it
  M.w8(o + O.FLAGS, M.r8(o + O.FLAGS) & ~7)
  M.wp(o + O.UPDATE, A.FREE)
end

local function no_damage(n) return n == 0 or n == 0xFF end
local function halve(o, n)
  if no_damage(n) then return end
  M.w8(o + O.DAMAGE, (n + 1) // 2)
  M.w8(o + O.OVERRIDE, M.r8(o + O.OVERRIDE) | 1)
  V.weak[o] = true
end

-- A boss cannot be hit for a while after each hit. When a copy hit it first, the swing itself did nothing, and
-- Spin and Gemini cost damage. So a copy's hit does not protect the boss; the copies hit nothing for that time instead.
V.weak, V.rest, V.boss_time = {}, 0, 0
function V.copy_hits(list)
  V.rest = math.max(0, V.rest - 1)
  local time, before = M.r8(A.BOSS_INV), V.boss_time
  V.boss_time = time
  if time <= before then return end                  -- not hit now
  local by_copy = false
  for _, a in ipairs(list) do
    if M.r8(a + O.STATUS) & 4 == 4 then              -- it hit something in this frame
      if not (copies[a] and V.weak[a]) then return end
      by_copy = true
    end
  end
  if not by_copy then return end
  local limit = SETTINGS.BOSS_INVINCIBILITY
  V.rest = limit and limit > 0 and math.min(limit, time) or time
  M.w8(A.BOSS_INV, 0); M.w8(A.BOSS_INV + 2, 0); V.boss_time = 0
end
function V.copies_rest()
  local rest = V.rest > 0 or M.r8(A.BOSS_INV) > 1    -- a copy that touches the protected boss delays the next swing
  for o in pairs(V.weak) do
    if not copies[o] then V.weak[o] = nil
    elseif rest then
      M.wp(o + O.OPPONENT, 0); M.w32(o + O.STATUS, 0)   -- the game leaves its old hit there now: do not count it again
      if M.r8(o + O.FLAGS) & 4 == 4 then M.w8(o + O.FLAGS, M.r8(o + O.FLAGS) & ~4); V.weak[o] = "resting" end
    elseif V.weak[o] == "resting" then M.w8(o + O.FLAGS, M.r8(o + O.FLAGS) | 4); V.weak[o] = true end
  end
end
local function damage_of(o)
  if M.r8(o + O.OVERRIDE) & 1 == 1 then return M.r8(o + O.DAMAGE) end
  return M.r8(M.rp(o + O.BODY) + 3)
end

local function is_attack(a)
  local defs = M.rp(a + O.BODY)
  return not copies[a] and M.r8(a + O.KIND) == 1 and M.r8(a + O.ID) ~= HELD_GUN and defs >> 24 == O.HITDATA
    and (M.r8(a + O.FLAGS) & 1 == 1 or M.r8(a + O.ID) == LIGHT)
    and not A.NOT_SHOT[defs] and M.r8(defs) == 0 and M.r8(defs + 1) == 0
end

-- With a blade or rod in use: something the other weapon threw or shot before
local function from_before(a) return S.pair[S.slot].type >= 6 and FLYING[M.r8(a + O.ID)] end

local function set_tile(o, tile) M.w32(o + O.TILE, M.r32(o + O.TILE) & ~0x3FF | tile) end
local function tile_at(n) return (A.VRAM or M.rp(M.rp(A.VRAM_AT) + 0x50) + 0x400000) + n * A.TILE_SIZE end
-- A blade's picture. DS and Steam have two places for weapon pictures; the object says which one it uses
local function in_first(a) return A.TILES_BLADE1 and M.r32(a + O.TILE) & 0x3FF == A.TILES_BLADE1 end
local function blade_picture(first) return M.get(tile_at(first and A.TILES_BLADE1 or A.TILES_BLADE), A.PICTURE) end
local function row_colors(row) return (A.WSLOTS and A.WSLOTS + 64 or A.WPALETTE) + (row - 2) * 32 end
function V.colors(row)
  local t = {}
  for i = 0, 28, 4 do t[#t + 1] = string.format("%08X", M.r32(row_colors(row) + i)) end
  return table.concat(t, " ")
end
-- Color rows are borrowed: most are loaded once, when a part of a stage starts, so whatever the script leaves there stays
-- wrong (the Particle Beam's colors, a boss's). "colors" are 8 words with the keys 0, 4 .. 28.
V.rows = {}                                          -- who -> its row, the game's colors, the script's colors
V.back = {}                                          -- rows to give back in a moment: the game draws an ended object once more
function V.take_row(who, colors, not_this)
  local l = V.rows[who]
  if not l then
    for i, old in ipairs(V.back) do                  -- the one it has just given back
      if old.who == who and old.row ~= not_this then l = table.remove(V.back, i); V.rows[who] = l; break end
    end
  end
  if not l then
    local used = { [not_this or -1] = true }
    for _, other in pairs(V.rows) do used[other.row] = true end
    for _, old in ipairs(V.back) do used[old.row] = true end
    for i = 0, A.ROW_LISTS and -1 or 127 do          -- what is on the screen now
      local o = 0x07000000 + i * 8
      if r16(o) & 0x300 ~= 0x200 then used[r16(o + 4) >> 12] = true end
    end
    for _, at in ipairs(A.ROW_LISTS or {}) do        -- Steam: what the objects say
      local head = at + O.LIST.HEAD
      local a, n = M.rp(head), 0
      while a ~= head and a >> 24 == head >> 24 and n < 40 do
        used[M.r8(a + O.PALETTE + 1)] = true
        a, n = M.rp(a), n + 1
      end
    end
    l = { who = who, row = A.FREE_ROWS[1], old = {}, mine = {} }
    for _, row in ipairs(A.FREE_ROWS) do
      if not used[row] then l.row = row; break end
    end
    V.rows[who] = l
    if Log.on then Log.add("color row %d taken by %s; before: %s", l.row, who, V.colors(l.row)) end
  end
  for i = 0, 28, 4 do
    local now = M.r32(row_colors(l.row) + i)
    if now ~= l.mine[i] then l.old[i] = now end      -- also when the game has loaded new ones since
    if now ~= colors[i] then M.w32(row_colors(l.row) + i, colors[i]) end
    l.mine[i] = colors[i]
  end
  return l.row
end
function V.give_row(who)
  local l = V.rows[who]
  if not l then return end
  V.rows[who], l.wait = nil, 3
  V.back[#V.back + 1] = l
end
function V.rows_step()                               -- every frame
  for n = #V.back, 1, -1 do
    local l = V.back[n]
    l.wait = l.wait - 1
    if l.wait <= 0 then
      table.remove(V.back, n)
      for i = 0, 28, 4 do
        if M.r32(row_colors(l.row) + i) == l.mine[i] then M.w32(row_colors(l.row) + i, l.old[i]) end
      end
    end
  end
end
local function zero_xy() return r32s(A.ZOBJ + O.X), r32s(A.ZOBJ + O.Y) end

------------------------------------ Homing, Triple
local function nearest_enemy(x, y)
  local best, best_d = nil, (200 * 256) ^ 2
  local function look(a)
    if M.r8(a + O.FLAGS) & 5 ~= 5 or r16(a + O.HP) == 0 then return end
    local ex, ey = r32s(a + O.X), r32s(a + O.Y) - 16 * 256
    local d = (ex - x) ^ 2 + (ey - y) ^ 2
    if d < best_d then best, best_d = { ex, ey }, d end
  end
  for i = 0, A.EPOOL_N - 1 do look(A.EPOOL + i * A.EPOOL_SIZE) end
  look(A.BOSS)
  return best
end
local function half_turn(a) return (a + math.pi) % (2 * math.pi) - math.pi end

-- The game moves the shot; its step keeps its length and gets another direction.
local function steer(list, trait)
  local seen, new = {}, {}
  local zx, zy = zero_xy()
  for _, a in ipairs(list) do
    if is_attack(a) and (tracks[a] or trait.homing or trait.triple) then
      seen[a] = true
      local x, y, t = r32s(a + O.X), r32s(a + O.Y), tracks[a]
      if not t then
        t = { x = x, y = y, turn = 0, age = 0, homing = trait.homing }
        -- Triple: only what was fired just now, not the parts of a bursting bomb
        t.triple = trait.triple and attack > 0 and attack < 20
          and math.abs(x - zx) < 64 * 256 and math.abs(y - zy) < 64 * 256 and trait.triple
        tracks[a] = t
      end
      t.age = t.age + 1
      local twins = {}                             -- copies made in this frame
      if t.triple and t.age == 2 then
        for _, d in ipairs({ -t.triple, t.triple }) do
          local o = take(a)
          if o then Log.count("copies"); twins[o] = { x = x, y = y, turn = math.rad(d), age = 2 } end
        end
      end
      local dx, dy = x - t.x, y - t.y
      local step = math.sqrt(dx * dx + dy * dy)
      if step > 32 and step < 24 * 256 then
        local way = math.atan(dy, dx)
        if t.homing then
          t.cap = t.cap or math.max(step, 512)
          step = math.min(step, t.cap)
          local goal = nearest_enemy(t.x, t.y)
          if goal then
            local most = math.rad(t.homing)
            local miss = half_turn(math.atan(goal[2] - t.y, goal[1] - t.x) - way - t.turn)
            t.turn = half_turn(t.turn + math.max(-most, math.min(most, miss)))
          end
        end
        if t.turn ~= 0 then
          x, y = round(t.x + step * math.cos(way + t.turn)), round(t.y + step * math.sin(way + t.turn))
          M.w32(a + O.X, x); M.w32(a + O.Y, y)
        end
        for o, n in pairs(twins) do                -- the same step in their direction
          n.x, n.y = round(t.x + step * math.cos(way + n.turn)), round(t.y + step * math.sin(way + n.turn))
          M.w32(o + O.X, n.x); M.w32(o + O.Y, n.y)
        end
      end
      for o, n in pairs(twins) do new[o] = n end
      t.x, t.y = x, y
    end
  end
  for a in pairs(tracks) do if not seen[a] then tracks[a] = nil end end
  for o, n in pairs(new) do tracks[o] = n end
end

------------------------------------ Wave, Spin
-- Blades and rods whose picture is complete: once per swing. A blade's picture is loaded one frame
-- after its animation frame changes; a rod is out after three frames.
local function ready_swings(list)
  local out, seen = {}, {}
  for _, a in ipairs(list) do
    if is_attack(a) and not from_before(a) and M.r8(a + O.FLAGS) & 4 == 4 and M.r8(a + O.MODE) == 1 then
      seen[a] = true
      local anim, picture, s = M.r8(a + O.ANIM), r16(a + O.FRAME), swings[a]
      if not s or s.anim ~= anim or attack == 1 then s = { anim = anim, still = 0 }; swings[a] = s end
      s.still = (S.pair[S.slot].type == 6 or s.picture == picture) and s.still + 1 or 1
      s.picture = picture
      if not s.done and s.still == (S.pair[S.slot].type == 7 and 2 or 3) then
        s.done = true
        out[#out + 1] = a
      end
    end
  end
  for a in pairs(swings) do if not seen[a] then swings[a] = nil end end
  return out
end

local next_tiles = nil                             -- A.TILES_A or A.TILES_B
local function copy_swing(a)
  local o = copy(a)
  if not o then return nil end
  halve(o, damage_of(a))
  local tiles = nil
  if S.pair[S.slot].type == 7 then     -- the game loads the next picture over this one
    tiles = S.traits[2].barrier and A.TILES_B or next_tiles or A.TILES_A   -- the shield is in the other place
    next_tiles = tiles == A.TILES_A and A.TILES_B or A.TILES_A
    M.put(tile_at(tiles), blade_picture(in_first(a)))
    set_tile(o, tiles)
  end
  return o, tiles
end

local WAVE_SPEED, WAVE_FRAMES = 5 * 256, 36
-- A rod's own part (flag 0x40) knows the angle of the thrust: 00 forward, 40 up, 20 between, E0 forward and down.
-- Its other parts have other angles, and some do not know left from right.
local function thrust(list, a)
  local angle, found = 0, false
  if S.pair[S.slot].type == 6 then
    a = A.ZOBJ                                       -- not known yet: where Zero looks
    for _, part in ipairs(list) do
      if not copies[part] and M.r8(part + O.KIND) == 1 and M.r8(part + O.ID) ~= HELD_GUN and not from_before(part)
        and M.rp(part + O.UPDATE) ~= A.FREE and M.r8(part + O.FLAGS) & 0x41 == 0x41 then
        a, found, angle = part, true, M.r8(part + O.ANGLE) * math.pi / 128
        break
      end
    end
  end
  return angle, M.r8(a + O.FLAGS) & 0x10 ~= 0 and 1 or -1, found
end
local function wave_start(a, list)
  if S.pair[S.slot].type == 7 and A.BEAM and V.beam_start(a) then return end
  if S.pair[S.slot].type == 6 and A.FLYING_ZERO and V.zero_start(a, list) then return end
  local o, tiles = copy_swing(a)
  if not o then return end
  if tiles then
    for other, w in pairs(waves) do
      if w.tiles == tiles then release(other); waves[other] = nil end
    end
  end
  local angle, way = thrust(list, a)
  waves[o] = { tiles = tiles, age = 0, vx = round(way * WAVE_SPEED * math.cos(angle)), vy = round(-WAVE_SPEED * math.sin(angle)) }
end
local function wave_step()
  for o, w in pairs(waves) do
    w.age = w.age + 1
    -- gone at the first hit, like a bullet
    if w.age > WAVE_FRAMES or M.rp(o + O.OPPONENT) ~= 0 or M.r32(o + O.STATUS) ~= 0 then
      release(o); waves[o] = nil
    else
      M.w32(o + O.X, r32s(o + O.X) + w.vx)
      if w.vy ~= 0 then M.w32(o + O.Y, r32s(o + O.Y) + w.vy) end
    end
  end
end

local SPIN_FRAMES = 30
local function spin_start(a)
  if spin then return end
  local o = copy_swing(a)
  if not o then return end
  M.w8(o + O.FLAGS, M.r8(o + O.FLAGS) | 0x40)
  M.wp(o + O.DRAW, A.DRAW_TURNED)
  M.w32(o + O.SHAPE, M.r32(o + O.SHAPE) | 0x300)
  if A.DRAW_TURNED == A.DRAW_SCALED then           -- Steam: turned by the function that can also scale
    M.w8(o + O.FLAGS2, M.r8(o + O.FLAGS2) | 1); w16(o + O.SIZE, 0x100); w16(o + O.SIZE + 2, 0x100)
  end
  spin = { o = o, age = 0, blade = S.pair[S.slot].type == 7, way = M.r8(o + O.FLAGS) & 0x10 ~= 0 and 1 or -1 }
end
local function spin_step()
  if not spin then return end
  local o = spin.o
  spin.age = spin.age + 1
  if spin.age > SPIN_FRAMES then release(o); spin = nil; return end
  local part = spin.way * spin.age / SPIN_FRAMES
  local a, zx, zy = part * 2 * math.pi, zero_xy()
  local x, y                                       -- from a point 18 px above Zero's feet
  if spin.blade then x, y = -18 * math.sin(a), 18 * math.cos(a)
  else x, y = spin.way * 30 * math.cos(a), spin.way * 30 * math.sin(a) end
  M.w32(o + O.X, zx + round(x * 256))
  M.w32(o + O.Y, zy + round((y - 18) * 256))
  M.w8(o + O.ANGLE, math.floor(-spin.age * 256 / SPIN_FRAMES) & 0xFF)   -- the game itself mirrors it for a Zero who looks to the left
end

------------------------------------ Gemini
-- While an attack lives, Zero and the weapon are recorded; DELAY frames later the record is played.
local DELAY = 24
local function gemini_record(list)
  local objs, first = nil, false
  for _, a in ipairs(list) do
    if not copies[a] and M.r8(a + O.KIND) == 1 and M.r8(a + O.ID) ~= THROWN and not from_before(a)
      and M.rp(a + O.UPDATE) ~= A.FREE then
      local t = {}
      for i = O.LIST.DATA, A.WPOOL_SIZE - O.LIST.UNIT, O.LIST.UNIT do t[i] = M.rp(a + i) end
      objs = objs or {}
      objs[a] = t
      first = first or in_first(a)
    end
  end
  if not objs then return nil end
  local zero = {}
  for i = O.PARENT, O.ANIM, O.LIST.UNIT do zero[i] = M.rp(A.ZOBJ + i) end
  return { objs = objs, zero = zero, flags = M.r8(A.ZOBJ + O.FLAGS), picture = M.get(tile_at(0), A.PICTURE),
           blade = gemini.blade and blade_picture(first) }
end

-- The weapon's colors as reds of the same brightness, like the dash shadow but easier to see
local function red_row(objs)
  local from, reds = row_colors(2), {}
  if A.WSLOTS then                                 -- Steam: the weapon's colors are in row 1 or 2
    for _, t in pairs(objs) do
      local row = t[O.PALETTE // 8 * 8] >> (O.SLOT % 8 * 8) & 0xFF
      if row == 1 or row == 2 then from = row_colors(row) end
    end
  end
  for i = 0, 15 do
    local v = r16(from + i * 2)
    local l = math.min(1, ((v & 31) * 3 + (v >> 5 & 31) * 6 + (v >> 10 & 31)) / 310)
    local red = math.floor(14 + 17 * math.min(1, l * 1.4)) | math.floor(27 * l ^ 1.6) << 5 | math.floor(4 + 23 * l ^ 1.6) << 10
    reds[i // 2 * 4] = (reds[i // 2 * 4] or 0) | red << i % 2 * 16
  end
  return V.take_row("Gemini", reds)
end

local function set_look(o, palette)
  M.w8(o + O.PALETTE, palette); M.w8(o + O.PALETTE + 1, palette)
  M.w32(o + O.TILE, M.r32(o + O.TILE) & ~0xF000 | palette << 12)
  M.w8(o + O.LAYER, 0x18)                             -- behind Zero
end

local function gemini_step(list, on)
  if not gemini then
    if not on then return end
    gemini = { frames = {}, now = 0, parts = {}, blade = S.pair[S.slot].type == 7 }
  end
  local g = gemini
  g.now = g.now + 1
  g.frames[g.now] = gemini_record(list)
  local f = g.frames[g.now - DELAY]
  g.frames[g.now - DELAY] = nil
  for a, o in pairs(g.parts) do
    if not f or not f.objs[a] or not copies[o] then
      if copies[o] then release(o) end
      g.parts[a] = nil
    end
  end
  if not f then
    if g.body then release(g.body); g.body = nil end
    V.give_row("Gemini")
    return
  end
  if not g.body then g.body = copy(next(f.objs)) end   -- the swing itself may be over: from its record
  if not g.body then return end
  local red = red_row(f.objs)
  for i, v in pairs(f.zero) do M.wp(g.body + i, moved(v, A.ZOBJ, g.body)) end
  M.w8(g.body + O.FLAGS, f.flags & 0x10 | 0x0B)     -- shown, hits nothing
  set_look(g.body, A.SHADOW_ROW)
  set_tile(g.body, A.TILES_B)
  M.put(tile_at(A.TILES_B), f.picture)
  if f.blade then M.put(tile_at(A.TILES_A), f.blade) end
  for a, t in pairs(f.objs) do
    local o = g.parts[a] or copy(a, t)
    g.parts[a] = o
    if o then
      for i, v in pairs(t) do
        -- not: update function, slot ID, memory of its hits
        if i ~= O.UPDATE and i ~= O.UID and (i < O.OPPONENT or i >= (O.CALLBACK and O.CALLBACK + 8 or O.OPPONENT + 0x20)) then M.wp(o + i, moved(v, a, o)) end
      end
      set_look(o, red)
      if f.blade then set_tile(o, A.TILES_A) end
      local defs = t[O.BODY]
      local function old(i) return t[i // O.LIST.UNIT * O.LIST.UNIT] >> i % O.LIST.UNIT * 8 & 0xFF end
      halve(o, old(O.OVERRIDE) & 1 == 1 and old(O.DAMAGE) or defs >> 24 == O.HITDATA and M.r8(defs + 3) or 0)
    end
  end
end

------------------------------------ Wave with its own pictures
-- Blades: the crescent of the Z-Saber with a trail, and dust where it flies over the ground.
-- Rods: the whole rod and a second Zero who holds it. Everything of one attack flies and ends together.
V.flights, V.thrusts = {}, 0
do
local TRAIL = { 2, 4 }                               -- frames behind the crescent
local function rgb15(r, g, b) return math.floor(r * 31 + 0.5) | math.floor(g * 31 + 0.5) << 5 | math.floor(b * 31 + 0.5) << 10 end
local function row_of(color_of)                      -- 16 colors as 8 words
  local t = {}
  for i = 0, 15 do t[i // 2 * 4] = (t[i // 2 * 4] or 0) | color_of(i) << i % 2 * 16 end
  return t
end
local function mix(c, to, part) return rgb15(c[1] + (to - c[1]) * part, c[2] + (to - c[2]) * part, c[3] + (to - c[3]) * part) end

-- Unused tiles for a picture; the shield is in the first place
local last_place = nil
local function place()
  last_place = (S.traits[2].barrier or last_place == A.TILES_A) and A.TILES_B or A.TILES_A
  return last_place
end
local function flight(angle, way)
  local f = { all = {}, hits = {}, from = {}, age = 0, way = way,
              vx = round(way * WAVE_SPEED * math.cos(angle)), vy = round(-WAVE_SPEED * math.sin(angle)) }
  V.flights[#V.flights + 1] = f
  return f
end
local function add(f, o, x, y)
  f.all[o] = { x = x or r32s(o + O.X), y = y or r32s(o + O.Y) }
end

-- The swing's own arc is still on the screen: the crescent comes 2 frames later (from the kept values), out from behind it
local ARC_FRAMES, BEHIND_ARC = 3, 0x14
V.beams = {}
function V.beam_start(a)                             -- false: the crescent's picture is not there
  local t, move, head = {}, 0, A.BEAM.HEAD
  if head then
    move = nil
    for _, sheet in ipairs(A.SHEETS_LIKE) do
      local d = M.rp(a + O.SPRITES) - sheet
      if d > 0 and M.r32(A.BEAM.SPRITES + d) == head[1] and M.r32(A.BEAM.SPRITES + d + 4) == head[2] then move = d; break end
    end
    if not move then return false end
  end
  for i = O.LIST.DATA, A.WPOOL_SIZE - O.LIST.UNIT, O.LIST.UNIT do t[i] = M.rp(a + i) end
  V.beams[#V.beams + 1] = { a = a, values = t, move = move, damage = damage_of(a), wait = ARC_FRAMES, right = M.r8(A.ZOBJ + O.FLAGS) & 0x10 ~= 0 }
  return true
end
local function beam(b)
  local o, right = copy(b.a, b.values), b.right
  if not o then return end
  local color, B = S.traits[S.slot].color, A.BEAM
  local f = flight(0, right and 1 or -1)
  halve(o, b.damage)
  M.w8(o + O.FLAGS, M.r8(o + O.FLAGS) & ~0x10 | (right and 0x15 or 5))
  local tiles = S.traits[2].barrier and A.TILES_B or A.TILES_A       -- always the same picture
  M.put(tile_at(tiles), M.get(B.PICTURE + b.move, B.SIZE))
  local row = V.take_row("Wave", row_of(function(i) return i == 4 and mix(color, 1, 0.93) or mix(color, 1, 0.25) end))
  M.wp(o + O.SPRITES, B.SPRITES + b.move); w16(o + O.FRAME, B.FRAME); M.wp(o + O.DRAW, B.DRAW)
  M.w8(o + O.PALETTE, row); M.w8(o + O.PALETTE + 1, row); M.w8(o + O.LAYER, BEHIND_ARC)
  -- the picture looks to the right by itself, Zero's own to the left
  M.w32(o + O.TILE, M.r32(o + O.TILE) & ~0x10F3FF | row << 12 | tiles | (right and 0 or 0x100000))
  M.w8(o + O.MIRROR, M.r8(o + O.MIRROR) & ~1 | (right and 0 or 1))
  -- one hit box as large as the picture and down to the floor; x and y of its middle, for a Zero who looks to the left
  local defs, to = M.rp(o + O.BODY), o + O.HIT_BOX
  for i = 0, 12, 4 do M.w32(to + i, M.r32(defs + i)) end
  M.w8(to + 0x0B, 0)
  w16(to + 16, -22 * 256); w16(to + 18, -14 * 256); w16(to + 20, 40 * 256); w16(to + 22, 46 * 256)
  M.wp(o + O.BODY, to)
  local zx, zy = zero_xy()
  add(f, o, zx + f.way * 6 * 256, zy - 7 * 256)
  f.hits[1], f.beam = o, o
  f.ground = M.r8(A.ZMODE1) == 0 and zy
end

-- a: a part of the rod that hits and is out now. false: no room, only the rod flies
function V.zero_start(a, list)
  local angle, way, found = thrust(list, a)
  if not found then return true end                  -- a spark before its rod: it flies with the rod
  local f = V.last_flight
  if f and f.thrust == V.thrusts then
    if f.from[a] == "along" then f.from[a] = true; return true end      -- flies already, with its hit
    local o = copy(a)
    if not o then return true end
    halve(o, damage_of(a))
    if f.over or f.from[a] then                      -- some rods are ready twice in one thrust: a second hit, unseen
      M.w8(o + O.FLAGS, M.r8(o + O.FLAGS) & ~1)
      f = flight(angle, way)
    end
    f.from[a] = true; f.hits[#f.hits + 1] = o       -- else a part that was not ready with the others
    add(f, o, r32s(a + O.X) + f.vx * f.age, r32s(a + O.Y) + f.vy * f.age)
    return true
  end
  local parts = {}
  for _, p in ipairs(list) do
    local id = M.r8(p + O.ID)
    if not copies[p] and M.r8(p + O.KIND) == 1 and id ~= HELD_GUN and id ~= THROWN and not from_before(p)
      and M.r8(p + O.FLAGS) & 1 == 1 and M.rp(p + O.UPDATE) ~= A.FREE then parts[#parts + 1] = p end
  end
  if r16(A.WLIST + O.LIST.FREE) < #parts + 1 + KEEP_FREE then return false end
  f = flight(angle, way)
  f.thrust, V.last_flight = V.thrusts, f
  local colors, color = {}, S.traits[S.slot].color
  for i = 0, 15 do                                   -- Zero's own colors as shades of the trait's
    local v = r16(row_colors(0) + i * 2)
    local l = ((v & 31) * 3 + (v >> 5 & 31) * 6 + (v >> 10 & 31)) / 310
    colors[i] = l < 0.5 and mix(color, 0, 0.75 - 1.5 * l) or mix(color, 1, (l - 0.5) * 1.7)
  end
  local row, tiles = V.take_row("Wave", row_of(function(i) return colors[i] end)), place()
  for _, other in ipairs(V.flights) do               -- its picture is needed again
    if other.tiles == tiles and other.body then
      if copies[other.body] then release(other.body) end
      other.all[other.body], other.body = nil, nil
    end
  end
  local body = copy(a)                               -- (there is room for it)
  if not body then return true end
  for i = O.PARENT, O.ANIM, O.LIST.UNIT do M.wp(body + i, moved(M.rp(A.ZOBJ + i), A.ZOBJ, body)) end
  M.w8(body + O.FLAGS, M.r8(A.ZOBJ + O.FLAGS) & 0x10 | 0x0B)      -- shown, hits nothing
  set_look(body, row)
  set_tile(body, tiles)
  M.put(tile_at(tiles), M.get(tile_at(0), A.PICTURE))
  f.body, f.tiles = body, tiles
  add(f, body)
  for _, p in ipairs(parts) do
    local o = copy(p)
    if o then
      f.from[p] = p == a or "along"
      add(f, o)
      if is_attack(p) and M.r8(p + O.FLAGS) & 4 == 4 then halve(o, damage_of(p)); f.hits[#f.hits + 1] = o end
    end
  end
  return true
end

local function trail(f)
  local o = f.beam
  f.trail = f.trail or {}
  for n, back in ipairs(TRAIL) do
    if f.age >= back then
      local t = f.trail[n]
      if not t then
        t = copy(o)
        if t then f.trail[n] = t; M.w8(t + O.LAYER, 0x18) end
      elseif not copies[t] then t = nil end
      if t then
        local at = f.all[o]
        M.w32(t + O.X, at.x + f.vx * (f.age - back)); M.w32(t + O.Y, at.y)
        -- the older, the fainter
        M.w8(t + O.FLAGS, M.r8(o + O.FLAGS) & ~5 | ((f.age + n) % (n + 1) == 0 and 1 or 0))
      end
    end
  end
end
local function finish(f)
  f.over = true
  for o in pairs(f.all) do if copies[o] then release(o) end end
  for _, o in pairs(f.trail or {}) do if copies[o] then release(o) end end
end
function V.flights_step()
  for n = #V.beams, 1, -1 do
    local b = V.beams[n]
    b.wait = b.wait - 1
    if b.wait <= 0 then table.remove(V.beams, n); beam(b) end
  end
  for n = #V.flights, 1, -1 do
    local f = V.flights[n]
    f.age = f.age + 1
    local over = f.age > WAVE_FRAMES
    for _, o in ipairs(f.hits) do                    -- gone at the first hit, like a bullet
      if not copies[o] or M.rp(o + O.OPPONENT) ~= 0 or M.r32(o + O.STATUS) ~= 0 then over = true end
    end
    if over then finish(f); table.remove(V.flights, n)
    else
      for o, at in pairs(f.all) do
        if copies[o] then M.w32(o + O.X, at.x + f.vx * f.age); M.w32(o + O.Y, at.y + f.vy * f.age) end
      end
      if f.beam then
        trail(f)
        local x = f.all[f.beam].x + f.vx * f.age + f.way * 13 * 256
        if f.ground and f.age % 5 == 0 and V.block(x, f.ground + 8 * 256, true) then V.dust(x, f.ground, f.way, true) end
      end
    end
  end
  if #V.flights == 0 then V.give_row("Wave") end
end
end

------------------------------------ Giant
-- The weapon's own object is drawn larger. Its hit boxes are in ROM: larger ones go into a spare
-- slot. The game sets a blade's hit data again every frame, so a second, unseen object carries them.

-- Half of the light is the other half's picture, mirrored. The game cannot scale mirrored parts (it takes the
-- mirror bits for the number of a scaling matrix): make a mirrored picture and a list of parts without those
-- bits. A frame: u16 offset, u8 number of parts. A part: u16 tile, bits 10-11 mirrored, 12-13 size; s8 x, y.
local function giant_light(a, g)
  local n = r16(a + O.FRAME)
  local at = g.sprites + n * 4
  local parts, to = g.sprites + r16(at), g.boxes + O.PARTS
  local count, base = math.min(8, M.r8(at + 2)), M.r32(a + O.TILE) & 0x3FF
  M.w32(to, n * 4 + 4 | count << 16)
  for i = 0, count - 1 do
    local p = M.r32(parts + i * 4)
    if p & 0x800 ~= 0 and p & 0xC000 == 0 then     -- a square one, upside down
      local w, from, up = 1 << (p >> 12 & 3), base + (p & 0x3FF), A.TILES_B
      for t = 0, g.age < 4 and w * w - 1 or -1 do
        for y = 0, 7 do
          M.w32(tile_at(up) + ((w - 1 - t // w) * w + t % w) * 32 + (7 - y) * 4, M.r32(tile_at(from) + t * 32 + y * 4))
        end
      end
      p = p & ~0xFFF | up - base
    end
    M.w32(to + 4 + i * 4, p)
  end
  -- The game sets the light's own list again every frame: hide that light and show a copy with our list.
  M.w32(a + O.SHAPE, g.shape & ~0x300 | 0x200)
  g.hitter = g.hitter or copy(a)
  local o = g.hitter
  if not o then return end
  M.wp(o + O.SPRITES, to - n * 4)                      -- the game looks there for frame n
  M.wp(o + O.DRAW, A.DRAW_SCALED)
  M.w32(o + O.SHAPE, g.shape | 0x300)
  M.w8(o + O.FLAGS2, g.b | 1); M.w8(o + O.ANGLE, 0)
  w16(o + O.SIZE, round(g.size * 256)); w16(o + O.SIZE + 2, round(g.size * 256))
  -- the light starts some way in front of its object, and that way grows too: move it back to the lamp
  local back = round((g.size - 1) * 20 * 256)
  M.w32(o + O.X, r32s(a + O.X) - (M.r8(a + O.FLAGS) & 0x10 ~= 0 and back or -back)); M.w32(o + O.Y, M.r32(a + O.Y))
  M.w32(o + O.TILE, M.r32(a + O.TILE)); M.w8(o + O.MIRROR, M.r8(a + O.MIRROR))
  M.w8(o + O.FLAGS, M.r8(a + O.FLAGS) & ~4 | 0x40)   -- flickers with it, hits nothing
  g.age = g.age + 1
end
local function giant_end(a, live)
  local g = giants[a]
  giants[a] = nil
  if g.boxes and copies[g.boxes] then release(g.boxes) end
  if g.hitter and copies[g.hitter] then release(g.hitter) end
  if live then                                     -- the slot: as it was
    M.wp(a + O.DRAW, g.draw); M.w32(a + O.SHAPE, g.shape)
    M.w8(a + O.FLAGS, M.r8(a + O.FLAGS) & ~0x40); M.w8(a + O.FLAGS2, g.b)
    w16(a + O.SIZE, 0x100); w16(a + O.SIZE + 2, 0x100)
    if g.boxes and M.rp(a + O.BODY) == g.boxes + O.BOXES then M.wp(a + O.BODY, g.defs) end
  end
end

local function giant_step(list, size)
  local blade, lamp, seen = S.pair[S.slot].type == 7, S.pair[S.slot].id == "0312", {}
  for _, a in ipairs(list) do
    local g = giants[a]
    if g and M.r8(a + O.ID) ~= g.id then g = giant_end(a) end   -- the slot has a new object, with its own values
    -- the Lamp: only its light (the lamp itself has the last weapon's hit data in its first frame)
    if (size and is_attack(a) and not from_before(a) and M.r8(a + O.MODE) == 1 and (not lamp or M.r8(a + O.ID) == LIGHT)) or (g and M.r8(a + O.MODE) == 1 and not copies[a]) then
      seen[a] = true
      local defs = M.rp(a + O.BODY)
      if not g then
        g = { draw = M.rp(a + O.DRAW), shape = M.r32(a + O.SHAPE), b = M.r8(a + O.FLAGS2), defs = defs,
              sprites = M.rp(a + O.SPRITES), age = 0, id = M.r8(a + O.ID),
              damage = S.traits[S.slot].damage or 1 }
        g.boxes = copy(a)
        if not g.boxes then return end
        M.w8(g.boxes + O.FLAGS, 0)
        M.w8(g.boxes + O.KIND, 0)
        giants[a] = g
        if M.r8(a + O.ID) ~= LIGHT then
          M.wp(a + O.DRAW, A.DRAW_SCALED)
          M.w32(a + O.SHAPE, g.shape | 0x300)
          M.w8(a + O.FLAGS2, g.b | 1)
        end
      end
      size = size or g.size
      g.size = size
      if M.r8(a + O.ID) == LIGHT then giant_light(a, g); goto next end
      M.w8(a + O.FLAGS, M.r8(a + O.FLAGS) | 0x40)
      if blade then M.w8(a + O.ANGLE, 0) end           -- another number there, it would tilt the blade
      w16(a + O.SIZE, round(size * 256)); w16(a + O.SIZE + 2, round(size * 256))
      local hits = M.r8(a + O.FLAGS) & 4 == 4
      if hits and defs >> 24 == O.HITDATA and defs ~= g.boxes + O.BOXES and not A.NOT_SHOT[defs] then
        g.defs = defs
        local to = g.boxes + O.BOXES
        for b = 0, math.min(7, M.r8(defs + 0x0B)) do
          for i = 0, 12, 4 do M.w32(to + b * 24 + i, M.r32(defs + b * 24 + i)) end
          for i = 16, 22, 2 do
            w16(to + b * 24 + i, math.max(-32768, math.min(32767, math.floor(s16(defs + b * 24 + i) * size))))
          end
        end
        if not no_damage(M.r8(defs + 3)) then M.w8(to + 3, math.min(0xFE, scale(M.r8(defs + 3), g.damage))) end
        if not blade then M.wp(a + O.BODY, to)
        else
          g.hitter = g.hitter or copy(a)
          if g.hitter then
            M.wp(g.hitter + O.BODY, to)
            M.w32(g.hitter + O.X, M.r32(a + O.X)); M.w32(g.hitter + O.Y, M.r32(a + O.Y))
          end
        end
      end
      if g.hitter then M.w8(g.hitter + O.FLAGS, M.r8(a + O.FLAGS) & 0x32 | (hits and 4 or 0)) end
    end
    ::next::
  end
  local live = {}
  for _, a in ipairs(list) do live[a] = true end
  for a in pairs(giants) do if not seen[a] then giant_end(a, live[a]) end end
end

------------------------------------ Orbit
local ORBIT_FRAMES, ORBIT_ROUND = 80, 40
local function orbit_end()
  if orbit and M.rp(orbit.o + O.UPDATE) == A.NOP then   -- disappear as the game does it, without an explosion
    M.w8(orbit.o + O.MODE, 2)
    M.wp(orbit.o + O.UPDATE, A.THROWN_END)
  end
  if orbit then copies[orbit.o] = nil end
  orbit = nil
end
local function orbit_step(list, on)
  if on and not orbit then
    for _, a in ipairs(list) do
      if M.r8(a + O.ID) == THROWN and M.r8(a + O.FLAGS) & 5 == 5 and M.r8(a + O.MODE) == 1 and not copies[a] then
        Log.count("orbits")
        orbit = { o = a, age = 0, way = M.r8(A.ZOBJ + O.FLAGS) & 0x10 ~= 0 and 1 or -1 }
        copies[a] = {}
        M.wp(a + O.UPDATE, A.NOP)
        break
      end
    end
  end
  if not orbit then return end
  orbit.age = orbit.age + 1
  if orbit.age > ORBIT_FRAMES then return orbit_end() end
  local a, zx, zy = orbit.age / ORBIT_ROUND * 2 * math.pi, zero_xy()
  M.w32(orbit.o + O.X, zx + round(orbit.way * 38 * math.cos(a) * 256))
  M.w32(orbit.o + O.Y, zy + round((34 * math.sin(a) - 20) * 256))
  M.w8(orbit.o + O.ANGLE, orbit.age * 12 & 0xFF)
end

------------------------------------ Barrier
-- The second weapon, a shield, floats in front of Zero while he uses the first one. The game's own start function makes it: that one
-- loads the picture and the hit area of the shield its owner holds, so for START frames the owner is a
-- place in the ROM that looks like a Zero with this shield. Then the shield only follows Zero.
local START, SHIELD = 2, 0x02                      -- its picture comes to A.TILES_A, at most 28 tiles

-- The shield keeps its own colors. The game may load others into the row it uses: then it takes the next one.
local function shield_colors(b)
  if not b.colors then
    local from, own = A.SHIELD_COLORS and A.SHIELD_COLORS[S.pair[2].item], V.shield_own[S.pair[2].item] or b.own
    local trait = S.traits[2]
    b.colors = {}
    for i = 0, 28, 4 do
      local v = from and M.r32(from + i) or own[i]
      if trait.tint and SETTINGS.TRAIT_COLOR then
        v = tinted_color(v & 0xFFFF, trait.color) | tinted_color(v >> 16, trait.color) << 16
      end
      b.colors[i] = v
    end
  end
  local l, not_this = V.rows.shield, nil
  if l then
    local there = true
    for i = 0, 28, 4 do there = there and M.r32(row_colors(l.row) + i) == b.colors[i] end
    if there then return end
    if b.moves < #A.FREE_ROWS then V.give_row("shield"); not_this = l.row end
  end
  b.moves = b.moves + 1
  b.row = V.take_row("shield", b.colors, not_this)
  M.w8(b.o + O.PALETTE, b.row); M.w8(b.o + O.PALETTE + 1, b.row)
  M.w32(b.o + O.TILE, M.r32(b.o + O.TILE) & ~0xF000 | b.row << 12)
end
-- Steam: the game loads a shield's colors into the row that the weapon in the hand uses too, and the weapon may load its
-- own right after them. So take them only when they are this shield's, and remember them.
V.shield_own, V.shield_tries = {}, 0
local function shield_loaded(b)
  local item = S.pair[2].item
  if A.SHIELD_COLORS or V.shield_own[item] then return true end
  local row = row_colors(M.r8(b.o + O.PALETTE + 1))
  local right = M.r32(row) == A.SHIELD_FIRST[item]
  if not right and V.shield_tries < 5 then return false end
  local own = {}
  for i = 0, 28, 4 do own[i] = M.r32(row + i) end
  if right then V.shield_own[item] = own else b.own = own end   -- never right: better odd colors than no shield
  return true
end
local function barrier_step(on)
  if not on then return end                        -- a new draw has ended the old one
  local right, zx, zy = M.r8(A.ZOBJ + O.FLAGS) & 0x10, zero_xy()
  if not barrier then
    local empty = {}
    for i = O.LIST.DATA, A.WPOOL_SIZE - 4, O.LIST.UNIT do empty[i] = 0 end
    local o = copy(A.ZOBJ, empty)
    if not o then return end
    M.w8(o + O.KIND, 1); M.w8(o + O.ID, SHIELD); M.w8(o + O.FLAGS, right)
    M.wp(o + O.PLACE, o + O.X)
    M.w32(o + O.X, zx); M.w32(o + O.Y, zy)
    M.wp(o + O.OWNER, A.SHIELD_OWNER[S.pair[2].item])
    barrier = { o = o, age = 0, moves = 0 }
    if A.SHIELD_LOADS then                         -- DS: the picture slot of a saber in the hand, which the Z-Knuckle never uses
      M.w8(o + O.FLAGS2, 4); w16(o + O.PICTURE_SLOT, A.SHIELD_LOADS)
    else
      w16(o + O.TILE_ADD, A.TILES_A - A.SHIELD_TILES)
    end
    M.wp(o + O.UPDATE, A.SHIELD_START)
    return
  end
  local o = barrier.o
  barrier.age = barrier.age + 1
  local loaded = shield_loaded(barrier)
  if barrier.age < START then return end
  if not loaded then                               -- once more, from the start
    M.wp(o + O.UPDATE, A.NOP)
    M.wp(o + O.OWNER, A.ZOBJ)
    release(o)
    barrier, V.shield_tries = nil, V.shield_tries + 1
    return
  end
  if barrier.age == START then
    V.shield_tries = 0
    M.wp(o + O.UPDATE, A.NOP)
    M.wp(o + O.OWNER, A.ZOBJ)
  end
  shield_colors(barrier)
  M.w8(o + O.MODE, 1)
  M.w8(o + O.FLAGS, right | 0x0F)
  -- Giant: drawn larger, and its two areas (blocking, touching) larger, in a spare slot
  local size, out = S.traits[2].size, 17
  if size and not (barrier.boxes and copies[barrier.boxes]) then
    barrier.defs = barrier.defs or M.rp(o + O.BODY)
    barrier.boxes = copy(o)
    local b = barrier.boxes
    if b then
      M.w8(b + O.FLAGS, 0); M.w8(b + O.KIND, 0)
      for i = 0, 44, 4 do M.w32(b + O.BOXES + i, M.r32(barrier.defs + i)) end
      for i = 16, 40, 24 do
        for k = i, i + 6, 2 do w16(b + O.BOXES + k, s16(barrier.defs + k) * size) end
      end
    end
  end
  if size then
    local b = barrier.boxes
    M.wp(o + O.BODY, b and b + O.BOXES or barrier.defs)
    M.wp(o + O.BODY2, b and b + O.BOXES + 24 or barrier.defs + 24)
    if b then
      out = 27
      M.wp(o + O.DRAW, A.DRAW_SCALED); M.w32(o + O.SHAPE, M.r32(o + O.SHAPE) | 0x300); M.w8(o + O.FLAGS2, M.r8(o + O.FLAGS2) | 1)
      M.w8(o + O.ANGLE, 0)
      M.w8(o + O.FLAGS, M.r8(o + O.FLAGS) | 0x40)
      w16(o + O.SIZE, round(size * 256)); w16(o + O.SIZE + 2, round(size * 256))
    end
  end
  M.w32(o + O.X, zx + (right ~= 0 and out or -out) * 256)
  M.w32(o + O.Y, zy - 21 * 256)
  M.w32(o + O.TILE, M.r32(o + O.TILE) & ~0x100000 | (right ~= 0 and 0x100000 or 0))
  M.w8(o + O.MIRROR, M.r8(o + O.MIRROR) & ~1 | (right ~= 0 and 1 or 0))
end

------------------------------------ Recoil, Reflect
-- An unseen object that hits enemies; its hit data (as a blade's) is in a part of the slot nothing else uses.
do
local function new_hitter(shield, damage, width, height)
  local o = copy(shield)
  if not o then return nil end
  local to = o + O.HIT_BOX
  M.w32(to, damage << 24 | 0x010000); M.w32(to + 4, 0x01000000); M.w32(to + 8, 0x01000000)
  M.w32(to + 12, 1); M.w32(to + 16, 0); M.w32(to + 20, height << 16 | width)
  M.w8(o + O.ID, 0x20)
  M.wp(o + O.BODY, to); M.wp(o + O.BODY2, to)
  M.w32(o + O.OVERRIDE - 2, 0); M.w32(o + O.ELEMENT, 0)
  M.w8(o + O.FLAGS, 4)
  return o
end
V.new_hitter = new_hitter
local function put(o, x, y) M.w32(o + O.X, round(x)); M.w32(o + O.Y, round(y)) end

-- Recoil: a parry. In the first PARRY frames after the shield is raised it hits what it touches, once, and pushes it
-- away; after that it only blocks. Bosses are not pushed.
local PARRY, REST, PUSH, PUSH_END = 10, 30, 5 * 256, 128    -- REST: frames from a hit to the next one
local function pool_enemy(body)
  local e = body - O.BODY
  if e >= A.EPOOL and e < A.EPOOL + A.EPOOL_N * A.EPOOL_SIZE and (e - A.EPOOL) % A.EPOOL_SIZE == 0 then return e end
end
function V.recoil_step(list, damage)
  local recoil, shield = V.recoil, nil
  for _, a in ipairs(list) do
    if damage and M.r8(a + O.ID) == SHIELD and M.r8(a + O.KIND) == 1 and M.r8(a + O.FLAGS) & 5 == 5 and not copies[a] then shield = a end
  end
  if not recoil then
    if not shield then return end
    recoil = { up = 0, rest = 0, pushed = {} }
    V.recoil = recoil
  end
  recoil.up = shield and recoil.up + 1 or 0
  recoil.rest = math.max(0, recoil.rest - 1)
  local now = shield and recoil.up <= PARRY and recoil.rest == 0
  if recoil.o and not (now and copies[recoil.o]) then
    if copies[recoil.o] then release(recoil.o) end
    recoil.o = nil
  end
  if now then
    recoil.o = recoil.o or new_hitter(shield, damage, 0x2000, 0x1C00)
    -- Blade and Sharp Shield hit for 1 by themselves, and the enemy then takes no other hit: let ours through
    local own = M.rp(shield + O.OPPONENT)
    if pool_enemy(own) and M.r8(own - O.BODY + O.STATUS) & 1 == 1 then
      M.w8(own - O.BODY + O.STATUS + 10, 0)
    elseif own == A.BOSS + O.BODY and M.r8(shield + O.STATUS) & 4 == 4 then   -- hit in this frame
      M.w8(own - O.BODY + O.STATUS + 8, 0); M.w8(own - O.BODY + O.STATUS + 10, 0)
    end
  end
  if recoil.o then
    put(recoil.o, r32s(shield + O.X), r32s(shield + O.Y))
    local body = M.rp(recoil.o + O.OPPONENT)
    if body ~= 0 then
      recoil.rest = REST
      if A.PARRY_ONCE then M.w8(recoil.o + O.FLAGS, 0) end   -- else some enemies are hit in the next frame too
      local e = pool_enemy(body)
      if e then recoil.pushed[e] = { v = r32s(e + O.X) >= zero_xy() and PUSH or -PUSH, kind = M.r8(e + O.ID) } end
    end
  end
  for e, p in pairs(recoil.pushed) do
    if math.abs(p.v) < PUSH_END or M.r8(e + O.FLAGS) & 1 == 0 or r16(e + O.HP) == 0 or M.r8(e + O.ID) ~= p.kind then
      recoil.pushed[e] = nil
    else
      M.w32(e + O.X, round(r32s(e + O.X) + p.v))
      p.v = p.v * 0.85
    end
  end
end

-- Reflect (Zero 1's Shield Boomerang): a shot that is about to touch the shield turns around, faster, no longer
-- hurts Zero, and an unseen object that hits enemies flies with it.
local BACK_SPEED, BACK_FRAMES, SHOT_SLOTS = 1.5, 150, 24
local function enemy_shots() return chain(A.ELIST, A.EWPOOL, A.ESIZE or A.EPOOL_SIZE, SHOT_SLOTS) end
V.LINKED_SHOT = 0x22   -- a wall turret's laser: eight objects that belong together; it goes through every shield in the game itself, so leave it alone
function V.reflect_step(shield)
  local list = enemy_shots()
  if not list then return end
  local reflect = barrier.reflect or { back = {}, last = {} }
  barrier.reflect = reflect
  local sx, sy, live, last = r32s(shield + O.X), r32s(shield + O.Y), {}, {}
  for _, a in ipairs(list) do
    live[a] = true
    local x, y, defs, before = r32s(a + O.X), r32s(a + O.Y), M.rp(a + O.BODY), reflect.last[a]
    last[a] = { x = x, y = y, defs = defs }
    if not reflect.back[a] and M.r8(a + O.ID) ~= V.LINKED_SHOT and before and before.defs == defs and M.r8(a + O.FLAGS) & 5 == 5 and defs >> 24 == O.HITDATA
      and M.r8(defs) == 0 and M.r8(defs + 1) == 1 and not no_damage(M.r8(defs + 3)) then
      -- its real way in the last frame: some shots do not use their speed
      local vx, vy = x - before.x, y - before.y
      local bx, by = x + s16(defs + 16), y + s16(defs + 18)
      local w, h = r16(defs + 20), r16(defs + 22)
      if (sx - bx) * vx + (sy - by) * vy > 0 and math.abs(vx) + math.abs(vy) < 24 * 256
        and math.abs(bx - sx) < 0x1000 + w // 2 + math.abs(vx) and math.abs(by - sy) < 0x1400 + h // 2 + math.abs(vy) then
        local o = new_hitter(shield, math.min(0xFE, math.max(8, M.r8(defs + 3) * 2)), w + 0x400, h + 0x400)
        if o then
          reflect.back[a] = { o = o, x = x, y = y, vx = -vx * BACK_SPEED, vy = -vy * BACK_SPEED, age = 0, defs = defs }
          M.w8(a + O.FLAGS, M.r8(a + O.FLAGS) ~ 0x10)             -- looks the other way
          M.w32(a + O.TILE, M.r32(a + O.TILE) ~ 0x100000); M.w8(a + O.MIRROR, M.r8(a + O.MIRROR) ~ 1)
        end
      end
    end
  end
  reflect.last = last
  for a, b in pairs(reflect.back) do
    b.age = b.age + 1
    local there = live[a] and M.r8(a + O.FLAGS) & 1 == 1 and M.rp(a + O.BODY) == b.defs
    if not there or not copies[b.o] or b.age > BACK_FRAMES or M.rp(b.o + O.OPPONENT) ~= 0 then
      if there then M.w8(a + O.FLAGS, M.r8(a + O.FLAGS) & ~7); M.wp(a + O.UPDATE, A.FREE) end
      if copies[b.o] then release(b.o) end
      reflect.back[a] = nil
    else
      b.x, b.y = b.x + b.vx, b.y + b.vy
      put(a, b.x, b.y); put(b.o, b.x, b.y)
      M.w32(a + O.VX, round(b.vx)); M.w32(a + O.VY, round(b.vy))
      M.w8(a + O.FLAGS, M.r8(a + O.FLAGS) & ~4)
    end
  end
end
end

-- A new effect at x, y: the dust of a dash, but it does nothing by itself
function V.effect(x, y)
  local size, most, free = A.FPOOL_SIZE, 64, r16(A.FLIST + O.LIST.FREE)
  local off = M.rp(A.FLIST + O.LIST.FIRST_FREE) - A.FPOOL
  if free > most or off < 0 or off % size ~= 0 or off >= size * most
    or M.rp(M.rp(A.FLIST + O.LIST.LAST)) ~= A.FLIST + O.LIST.HEAD then return nil end
  local o, _, id = free_slot(A.FLIST, size, 24)
  if not o then return nil end
  if A.DUST_LIKE then
    local like = M.rp(A.FLIST + O.LIST.HEAD)
    for _ = 1, most do
      if like < A.FPOOL or like >= A.FPOOL + size * most then return nil end   -- the end of the list
      if M.rp(like + O.UPDATE) == A.DUST_LIKE then break end
      like = M.rp(like)
    end
    if M.rp(like + O.UPDATE) ~= A.DUST_LIKE then return nil end
    A.DUST_LOOK[O.SPRITES], A.DUST_LOOK[0xB8] = M.rp(like + O.SPRITES), M.rp(like + 0xB8)
  end
  link(A.FLIST, size, o, id, A.DUST_LOOK)
  M.wp(o + O.UPDATE, A.NOP); M.wp(o + O.DRAW_AT, o + O.X)
  M.w32(o + O.X, x); M.w32(o + O.Y, y)
  return o
end

------------------------------------ Carpet
-- R puts the floating shield in front of Zero (in the air: under him). When he stands on it, it flies. What he stands
-- on is an unseen object in the game's list of solid objects; the game itself lets him stand on it and carries him.
(function()   -- a function, because Lua allows only 200 local names in one
local SOLID_N, SOLID_ID = 22, 0xFF                   -- number, our ID
local WAIT, FLY, SPEED, HALF = 90, 600, 896, 15 * 256 -- frames it stays without Zero, frames it flies, 3.5 px per frame, half its width
local CLIMB = 256                                     -- up and down, 1 px per frame
local AT_WALL, BLINK = 60, 30                         -- frames it stays at a wall; frames it blinks at the end of a flight
-- How each shield lies: angle, pixels from its top side to its middle
local LIES = { [0] = { 64, 8 }, { 64, 5 }, { 0, 15 }, { 192, 8 }, { 192, 8 } }
local carpet, used, switch = nil, false, nil

-- Is there a wall, floor or ceiling of the stage at x, y? Slopes count as whole blocks. nil: can't tell
local function block(x, y, thin)                    -- thin: floors open from below count too
  local wide, kinds, tx, ty = r16(A.TILES), M.rp(A.TILEKIND), x >> 12 & 0xFFF, y >> 12   -- the truck stage adds 0x3C0000 pixels to x
  if wide == 0 or wide > 1905 or (A.KINDS_AT and kinds >> 25 ~= A.KINDS_AT or kinds < 0x10000) or tx < 0 or ty < 0 or tx >= wide or 2 * (wide * ty + tx) >= 178200 then return nil end
  local kind = r16(kinds + 2 * r16(A.TILES + 4 + 2 * (wide * ty + tx)))
  return kind & 15 ~= 0 and kind & 15 ~= 15 and (kind & 0x8000 == 0 or thin == true)   -- 15: a bar to hang from
end
local function free_at(x, y, reach, thin)           -- the row y, from x - reach to x + reach
  return block(x - reach, y, thin) == false and block(x, y, thin) == false and block(x + reach, y, thin) == false
end

V.block = block
local function solids() return chain(A.SLIST, A.SPOOL, A.SSIZE or A.EPOOL_SIZE, SOLID_N, true) end
V.solids = solids
local function ours(a) return M.rp(a + O.UPDATE) == A.NOP and M.r8(a + O.ID) == SOLID_ID end

local function new_floor(x, y)
  if not solids() then return nil end
  local size = A.SSIZE or A.EPOOL_SIZE
  local o, old, id = free_slot(A.SLIST, size, 4)
  if not o then return nil end
  link(A.SLIST, size, o, id, {})
  M.w8(o + O.KIND, 6); M.w8(o + O.ID, SOLID_ID)
  M.w8(o + O.MODE, 1); M.wp(o + O.UPDATE, A.NOP)
  w16(o + O.SOLID, 0x8001)                              -- solid from above only
  M.wp(o + O.SOLID_BOX, o + O.AREA)
  w16(o + O.AREA + 2, 4 * 256); w16(o + O.AREA + 4, 2 * HALF); w16(o + O.AREA + 6, 8 * 256)
  M.w32(o + O.X, x); M.w32(o + O.Y, y)
  M.w8(o + O.FLAGS2, O.SOLID_FLAG)                       -- something to stand on
  return o, old
end

-- old = nil: left over from a savestate
local function remove_floor(o, old)
  if not ours(o) then return end
  if old then
    local id = M.r8(o + O.UID)
    local L = O.LIST
    M.fill(o + L.DATA, (A.SSIZE or A.EPOOL_SIZE) - L.DATA, L.UNIT, function(i) return old[i + L.DATA] end)
    M.w8(o + O.UID, id); M.w8(o + O.KIND, 6)
  end
  M.w8(o + O.FLAGS, 0); M.w8(o + O.FLAGS2, 0)
  M.wp(o + O.UPDATE, A.FREE)
end

-- The dust of a dash. The game plays it and frees it. streak: the white streak at its start, else a small cloud
local function dust(x, y, dir, streak)
  local o = V.effect(x, y)
  if not o then return end
  M.wp(o + O.UPDATE, A.DUST)
  if dir > 0 then
    M.w8(o + O.FLAGS, 0x1B); M.w32(o + O.TILE, M.r32(o + O.TILE) | 0x100000); M.w8(o + O.MIRROR, 1)
  end
  if streak then
    M.w32(o + O.MODE + 4, 0); w16(o + O.FRAME, 36); M.w32(o + O.ANIM, 0x0002000B)
  end
end

V.dust = dust
-- What shows its speed: shadows of the shield where it was some frames ago, and dust
local SHADOWS, DUST_EVERY = { 4, 8, 12 }, 5
local function speed_effects(c, shield, dy, hidden)
  local fast = c.speed > 512 and not hidden and A.SHADOW_ROW
  c.trail = c.trail or {}
  c.trail[c.age] = { c.x, c.y + dy }
  c.trail[c.age - 13] = nil
  for n, back in ipairs(SHADOWS) do
    local at, o = fast and c.trail[c.age - back], c.shadows and c.shadows[n]
    if o and not copies[o] then o = nil end
    if at and not o then
      o = copy(shield)
      c.shadows = c.shadows or {}
      c.shadows[n] = o
    end
    if o then
      local shown = at and (c.age + n) % (n + 1) == 0        -- the older, the fainter
      if at then M.w32(o + O.X, at[1]); M.w32(o + O.Y, at[2]) end
      M.w8(o + O.FLAGS, shown and 0x5B or 0x5A)
      set_look(o, A.SHADOW_ROW)
    end
  end
  if fast and c.age % DUST_EVERY == 0 then dust(c.x - c.dir * 14 * 256, c.y + 6 * 256, c.dir) end
end

-- It hurts what it flies into, as long as it is fast (when its shadows are seen). An unseen object, as Recoil's, a
-- little longer than the carpet at its front. One hit, then none until it has passed that enemy. Bosses: as a copy's hit,
-- it does not protect them from Zero's weapon.
local RAM_W, RAM_H, RAM_AHEAD, RAM_REST = 48, 20, 6, 30    -- pixels; most frames without a hit
local function ram_step(c, shield, damage)
  if c.hitter and not copies[c.hitter] then c.hitter = nil end
  c.rest = math.max(0, (c.rest or 0) - 1)
  if c.hitter then
    local body = M.rp(c.hitter + O.OPPONENT)
    if body ~= 0 then c.rest = RAM_REST end
  end
  if not damage or c.speed <= 512 or c.rest > 0 then
    if c.hitter then release(c.hitter); c.hitter = nil end
    return
  end
  if not c.hitter then
    c.hitter = V.new_hitter(shield, damage, RAM_W * 256, RAM_H * 256)
    if not c.hitter then return end
    V.weak[c.hitter] = true
  end
  M.w32(c.hitter + O.X, c.x + c.dir * RAM_AHEAD * 256); M.w32(c.hitter + O.Y, c.y)
end

function V.carpet_forget() carpet, used, switch = nil, false, nil end
function V.carpet_pause() if carpet then carpet.look, carpet.shadows, carpet.trail, carpet.hitter = nil, nil, nil, nil end end
function V.carpet_end(shield)
  local c = carpet
  carpet = nil
  if not c then return end
  local list = solids()
  for _, a in ipairs(list or {}) do if a == c.o then remove_floor(a, c.old) end end
  for _, o in pairs(c.shadows or {}) do if copies[o] then release(o) end end
  if c.hitter and copies[c.hitter] then release(c.hitter) end
  if shield then
    for i, v in pairs(c.look or {}) do M.wp(shield + i, v) end
    M.w8(shield + O.FLAGS2, c.flags2)
  end
end
-- Floors of ours that a savestate brought back
function V.carpet_clean()
  for _, a in ipairs(solids() or {}) do
    if ours(a) and not (carpet and carpet.o == a) then remove_floor(a) end
  end
end

function V.carpet_step(shield)
  local zx, zy = zero_xy()
  local now, pressed = M.r8(A.TYPEC), false           -- R changes it
  if switch and now ~= switch then pressed = true end
  switch = now
  local walks = M.r8(A.ZMODE1) == 0
  if carpet and not ours(carpet.o) then V.carpet_end(shield) end
  if not carpet and walks then used = false end       -- one for each jump
  if pressed then
    if carpet then return V.carpet_end(shield) end
    if used then return end
    local dir = M.r8(A.ZOBJ + O.FLAGS) & 0x10 ~= 0 and 1 or -1
    local x, y = zx + dir * 30 * 256, zy - 14 * 256
    if not walks then x, y = zx + dir * 6 * 256, zy + 16 * 256 end
    local o, old = new_floor(x, y)
    if not o then return end
    used = true
    carpet = { o = o, old = old, x = x, y = y, dir = dir, age = 0, fly = nil, speed = 0, stuck = 0 }
  end
  local c = carpet
  if not c then return end
  if not c.look then
    c.look, c.flags2 = {}, M.r8(shield + O.FLAGS2)
    for _, i in ipairs({ O.ANGLE, O.DRAW, O.SHAPE, O.SIZE }) do
      i = i // O.LIST.UNIT * O.LIST.UNIT
      c.look[i] = M.rp(shield + i)
    end
  end
  c.age = c.age + 1
  local on = walks and math.abs(zy - c.y) < 640 and math.abs(zx - c.x) < HALF + 9 * 256   -- the game lets him stand 23 px off
  if on and not c.fly then c.fly = 0 end
  c.off = on and 0 or (c.off or 0) + 1               -- nobody on it
  if c.fly then
    c.fly = c.fly + 1
    c.stuck = on and c.speed > 256 and zx == c.zx and c.stuck + 1 or 0   -- Zero is at a wall
    if c.stuck > 2 and not c.wall then c.wall = true; c.fly = math.max(c.fly, FLY - AT_WALL) end
    c.speed = c.wall and 0 or math.min(SPEED, c.fly * 32)
    c.x = c.x + c.dir * c.speed
    -- Up and down. The game kills Zero when a floor lifts him into a ceiling, so it stops before one.
    local keys, up, down = r16(A.KEYS), 0x40, 0x80
    keys = keys & (up | down)
    if on and not c.wall and keys == up and zy - 34 * 256 > r32s(A.CAMERA_Y) - 80 * 256
      and free_at(zx + c.dir * c.speed, zy - 34 * 256, 16 * 256) then
      c.y = c.y - CLIMB
    elseif on and not c.wall and keys == down and free_at(zx + c.dir * c.speed, zy + 3 * 256, 9 * 256, true) then
      c.y = c.y + CLIMB
    end
    -- In a jump Zero keeps the carpet's speed, unless he holds back or is at a wall
    if on then c.keeps = true elseif walks or M.r8(A.ZMODE1) ~= 1 then c.keeps = false end
    local own = c.zx and (zx - c.zx) * c.dir or 0
    if own < -3 * 256 then c.keeps = false end
    if c.keeps and not on and own >= 0 and own < c.speed then
      local to = zx + c.dir * (c.speed - own)
      local front = to + c.dir * 10 * 256
      if block(front, zy - 2 * 256) == false and block(front, zy - 15 * 256) == false and block(front, zy - 30 * 256) == false then
        zx = to
        M.w32(A.ZOBJ + O.X, zx)
      end
    end
  end
  c.zx = zx
  if c.fly and c.fly > FLY or c.off > WAIT then return V.carpet_end(shield) end
  M.w32(c.o + O.X, c.x); M.w32(c.o + O.Y, c.y)
  local lies = LIES[S.pair[2].item]
  M.w32(shield + O.X, c.x); M.w32(shield + O.Y, c.y + lies[2] * 256)
  M.wp(shield + O.DRAW, A.DRAW_SCALED); M.w32(shield + O.SHAPE, M.r32(shield + O.SHAPE) | 0x300)
  w16(shield + O.SIZE, 256); w16(shield + O.SIZE + 2, 256)
  M.w8(shield + O.FLAGS2, M.r8(shield + O.FLAGS2) | 1)
  M.w8(shield + O.ANGLE, lies[1])
  local ends = c.fly and (FLY - c.fly < (c.wall and AT_WALL + 1 or BLINK) or WAIT - c.off < BLINK)
  local gone = ends and c.fly % 8 >= 4
  M.w8(shield + O.FLAGS, gone and 0x5E or 0x5F)       -- the same way round for left and right; blinks
  M.w32(shield + O.TILE, M.r32(shield + O.TILE) | 0x100000); M.w8(shield + O.MIRROR, M.r8(shield + O.MIRROR) | 1)
  speed_effects(c, shield, lies[2] * 256, gone)
  ram_step(c, shield, S.traits[2].ram)
end
end)()

------------------------------------ all of them
function V.forget()
  V.carpet_forget()
  V.recoil = nil
  for o in pairs(copies) do copies[o] = nil end
  tracks, swings, waves, spin, gemini, giants, orbit, barrier = {}, {}, {}, nil, nil, {}, nil, nil
  V.give_row("shield"); V.give_row("Gemini"); V.give_row("Wave")
  V.flights, V.beams, V.last_flight = {}, {}, nil
  attack, last_weapon = 0, nil
end

-- End every copy, give the weapon its own look back
local function end_copies(list, paused)             -- paused: the carpet waits for its new shield
  local live = {}
  for _, a in ipairs(list) do live[a] = true end
  for a in pairs(giants) do giant_end(a, live[a]) end
  orbit_end()
  if paused then V.carpet_pause() else V.carpet_end(barrier and live[barrier.o] and barrier.o); V.carpet_forget() end
  V.recoil = nil
  if barrier and live[barrier.o] then M.wp(barrier.o + O.UPDATE, A.NOP) end   -- also in its first frames
  for o in pairs(copies) do release(o) end
  tracks, swings, waves, spin, gemini, barrier = {}, {}, {}, nil, nil, nil
  V.give_row("shield"); V.give_row("Gemini"); V.give_row("Wave")
  V.flights, V.beams, V.last_flight = {}, {}, nil
end

-- Not in play: a pause changes nothing, everything else ends the copies
function V.wait(scene)
  if not A.WLIST then return end
  local menu = M.r32(A.GMODE) & 0xFFFF               -- the pause menu opens (00 05), is open (01 xx), closes (00 06)
  if scene == "stopped" or scene == "talk" and (menu & 0xFF == 1 or menu == 0x0500 or menu == 0x0600) then
    stopped_for = stopped_for + 1
    return
  end
  if scene == "jump" then V.card_forget() else V.card_end() end
  if scene == "jump" then V.forget()               -- other objects now
  elseif next(copies) then
    local list = objects()
    if list then end_copies(list) end
    V.forget()
  end
end

------------------------------------ Card Key: the shuffle
-- Not a trait: every thrust of the Card Key puts a new weapon in the other slot. The card goes out, explodes, and the
-- new weapon comes back in Zero's hand: 5 frames card, 5 explosion, 5 weapon, then with his arm.
V.redraws = 0
;(function()
local CARD, THRUST = "0608", 0x30                    -- the weapon, the ID of its thrust
-- How each weapon looks in the hand: sheet (A.SHEETS), picture in it, its middle; then for GBA and for DS and Steam:
-- address of its first tile, of its colors, first tile, number of tiles
local PICTURES = {
  ["0301"] = { 1, 0x01,  -2,   0,  0x893DD40, 0x893DE60,  0,  9,  0x223FCFC, 0x223FE1C, 0,  3 },   -- Spread Shot
  ["0302"] = { 1, 0x07,   0,  -1,  0x893E100, 0x893E240, 20,  6,  0x22400BC, 0x22402DC, 5,  2 },   -- Drill Shot
  ["0303"] = { 1, 0x0C,  -1,   0,  0x893E260, 0x893E5C0,  0, 25,  0x22402FC, 0x224089C, 0, 10 },   -- Cross Shot
  ["0304"] = { 1, 0x1F,  -4,   0,  0x893E5E0, 0x893DD20,  0,  8,  0x22408BC, 0x223FCDC, 0,  2 },   -- Lamp Burner
  ["0305"] = { 2, 0x01,  -1,   0,  0x8940FB4, 0x8941134,  0, 12,  0x22448BC, 0x2244B5C, 0,  6 },   -- 2-Way Shot
  ["0306"] = { 2, 0x05,  -1,   0,  0x8941354, 0x8941474, 16,  8,  0x2244D7C, 0x2244F1C, 4,  3 },   -- IM Shot
  ["0307"] = { 2, 0x08,   0,   0,  0x8941494, 0x8941974,  0, 30,  0x2244F3C, 0x224565C, 0,  8 },   -- Ice Buster
  ["0308"] = { 1, 0x22,  -7,   0,  0x893EB80, 0x893EEA0,  0, 16,  0x22410FC, 0x224161C, 0,  5 },   -- Beam Shot
  ["0309"] = { 1, 0x2A,  -3,   0,  0x893EEC0, 0x893F140,  0, 19,  0x224163C, 0x224195C, 0,  6 },   -- Search Shot
  ["030A"] = { 2, 0x1B,   0,   0,  0x89421D4, 0x8942394, 20,  4,  0x2245EBC, 0x22462DC, 5,  1 },   -- Blaze Shot
  ["030B"] = { 3, 0x02,  -2,   0,  0x8957CC4, 0x89581E4,  0,  8,  0x225E340, 0x225EAE0, 0,  2 },   -- Tri Shot
  ["030C"] = { 4, 0x02,  -2,   0,  0x895919C, 0x89594DC,  8,  8,  0x22600CC, 0x226068C, 2,  3 },   -- Vertical Shot
  ["030D"] = { 5, 0x1C,   0,   0,  0x8946F00, 0x8947180,  0, 18,  0x224BB08, 0x224C0A8, 0, 10 },   -- Wide Buster
  ["030E"] = { 4, 0x09,  -4,   0,  0x89594FC, 0x89598DC,  0, 27,  0x22606AC, 0x226124C, 0, 16 },   -- Bend Laser
  ["030F"] = { 3, 0x0D,   1,  -1,  0x8958204, 0x89584E4,  0, 19,  0x225EB00, 0x225EFA0, 0,  6 },   -- Reflect Laser
  ["0310"] = { 1, 0x51,  -4,   0,  0x8940540, 0x89408C0, 12, 20,  0x224315C, 0x22439FC, 3, 10 },   -- Water Gun
  ["0311"] = { 4, 0x2F,  -2,   0,  0x895A25C, 0x895A5FC,  0, 24,  0x2261D4C, 0x22621EC, 0,  7 },   -- Cannon Buster
  ["0312"] = { 5, 0x4E,  -3,   0,  0x8948D80, 0x8949000, 28, 20,  0x224E368, 0x224E6A8, 7,  7 },   -- Lamp
  ["0400"] = { 2, 0x00,   0,   0,  0x8940ED4, 0x8940F94,  0,  6,  0x22447DC, 0x224489C, 0,  2 },   -- Met Shield
  ["0401"] = { 1, 0x00,   1,  -1,  0x893DC20, 0x893DD20,  0,  8,  0x223FBDC, 0x223FCDC, 0,  2 },   -- Lamp Shield
  ["0402"] = { 5, 0x2F,   0,   0,  0x89477A0, 0x8947780,  0, 18,  0x224CA88, 0x224CA68, 0,  5 },   -- Ice Shield
  ["0403"] = { 4, 0x26,  -4,   1,  0x89598FC, 0x8959BFC,  0, 22,  0x226126C, 0x226162C, 0,  7 },   -- Blade Shield
  ["0404"] = { 2, 0x06,  -3,   0,  0x8941154, 0x8941474,  0, 16,  0x2244B7C, 0x2244F1C, 0,  4 },   -- Sharp Shield
  ["0500"] = { 5, 0x01,   0,   0,  0x8943780, 0x8943880,  4,  4,  0x2247F28, 0x2248028, 2,  1 },   -- Bound Tire
  ["0501"] = { 1, 0x3D,   0,   0,  0x893FAE0, 0x893FBE0,  0,  4,  0x22426FC, 0x22427FC, 0,  1 },   -- Joint Bomb
  ["0502"] = { 5, 0x28,   0,   0,  0x89475E0, 0x8947780, 34,  2,  0x224C548, 0x224CA68, 9,  1 },   -- Rising Bomb
  ["0503"] = { 1, 0x43,   0,   1,  0x8940020, 0x89403A0,  0,  4,  0x2242C3C, 0x2242FBC, 0,  1 },   -- Egg Bomb
  ["0504"] = { 3, 0x13,   0,  -1,  0x8958504, 0x8958804,  0, 16,  0x225EFC0, 0x225F300, 0,  4 },   -- Balloon Bomb
  ["0505"] = { 5, 0x46,   0,   0,  0x8948140, 0x8948740,  0, 16,  0x224D728, 0x224DD28, 0,  4 },   -- Gear Bomb
  ["0506"] = { 5, 0x4A,   0,   0,  0x89487E0, 0x89489E0,  4,  4,  0x224DDC8, 0x224DFC8, 1,  1 },   -- Hive Bomb
  ["0507"] = { 3, 0x18,   0,   0,  0x89589A4, 0x8958DE4, 12,  4,  0x225F4A0, 0x225FA40, 3,  1 },   -- Neon Bomb
  ["0508"] = { 4, 0x2C,  -1,   2,  0x8959F3C, 0x895A23C,  0,  8,  0x2261A2C, 0x2261D2C, 0,  2 },   -- Gyro Boomerang
  ["0509"] = { 2, 0x49,   0,   0,  0x8942D34, 0x8942DF4, 36,  4,  0x2246D3C, 0x2246E5C, 9,  1 },   -- Wave Bomb
  ["050A"] = { 5, 0x45,   0,   0,  0x89480A0, 0x8948120,  8,  4,  0x224D688, 0x224D708, 2,  1 },   -- Burst Bomb
  ["050B"] = { 3, 0x23,   0,   0,  0x8958E04, 0x8959004,  0,  4,  0x225FA60, 0x225FC60, 0,  1 },   -- 3-Way Bomb
  ["050C"] = { 5, 0x52,   0,  -1,  0x8949020, 0x8949560,  0, 42,  0x224E6C8, 0x224ED68, 0, 14 },   -- Mini Craban R
  ["050D"] = { 5, 0x5C,   0,  -1,  0x89492A0, 0x8949560, 20, 22,  0x224E948, 0x224ED68, 5,  9 },   -- Mini Craban B
  ["0600"] = { 1, 0x36,  -1,   0,  0x893F8C0, 0x893FAC0, 28, 14,  0x224233C, 0x22426DC, 7,  6 },   -- Long Snapper
  ["0601"] = { 2, 0x15,  -7,   0,  0x8941994, 0x8941F34,  0, 16,  0x224567C, 0x2245C1C, 0,  4 },   -- Electric Rod
  ["0602"] = { 1, 0x33,   1,  -1,  0x893F360, 0x893F520, 16, 13,  0x2241B7C, 0x2241F9C, 4,  8 },   -- Tang Rod
  ["0603"] = { 1, 0x3F,  -3,   0,  0x893FC00, 0x8940000,  0,  8,  0x224281C, 0x2242C1C, 0,  2 },   -- Bee Rod
  ["0604"] = { 5, 0x39,  -1,   0,  0x8947B40, 0x8947780,  0, 32,  0x224CFC8, 0x224CA68, 0, 10 },   -- Electric Nail
  ["0605"] = { 4, 0x28,  -4,   0,  0x8959C1C, 0x8959F1C,  0, 22,  0x226164C, 0x2261A0C, 0,  7 },   -- MagPunch N
  ["0606"] = { 4, 0x2A,  -4,   0,  0x8959D1C, 0x8959F1C,  8, 10,  0x226174C, 0x2261A0C, 2,  3 },   -- MagPunch S
  ["0607"] = { 2, 0x2B,  -7,  -1,  0x89423B4, 0x8942894,  0, 39,  0x22462FC, 0x224689C, 0, 12 },   -- Drill Rod
  ["0608"] = { 3, 0x27,   0,   0,  0x8958F84, 0x8959004, 12,  4,  0x225FBE0, 0x225FC60, 3,  1 },   -- Card Key
  ["0609"] = { 2, 0x4B,  -4,   1,  0x8942F14, 0x8943154,  8, 14,  0x2246F7C, 0x224723C, 2,  4 },   -- Electric Arm
  ["060A"] = { 1, 0x5E,  -9,  -1,  0x89408E0, 0x8940A20,  0,  8,  0x2243A1C, 0x2243B5C, 0,  2 },   -- Heat Sabre
  ["060B"] = { 1, 0x64,  -3,   0,  0x8940C40, 0x8940E00, 16, 12,  0x2243D7C, 0x2243FBC, 4,  4 },   -- Steel Claw
  ["0700"] = { 5, 0x09, -31,  -7,  0x89449E0, 0x8943E20,  0, 26,  0x2249388, 0x2248668, 0,  8 },   -- Mega Axe
  ["0701"] = { 5, 0x80, -25,  -4,  0x894DDE0, 0x894CC00,  4,  4,  0x2253E88, 0x2252BE8, 1,  1 },   -- Flame Sword
  ["0702"] = { 5, 0x60,  25, -18,  0x8949800, 0x8949AC0, 20, 22,  0x224F008, 0x224F3A8, 5,  8 },   -- Mega Hammer
  ["0703"] = { 5, 0xB5, -26,  -4,  0x8954260, 0x89539A0, 28,  4,  0x225AEC8, 0x225A5C8, 7,  1 },   -- Death Pierce
  ["0704"] = { 5, 0x9B, -30,  -1,  0x89515C0, 0x8950860, 12, 16,  0x2257F28, 0x22571C8, 3,  6 },   -- Iron Pipe
}
local OUT, DELAY = 9, 5                              -- frames until the card explodes, then until the weapon is there
local HOLD = 8                                       -- frames his arm stays out longer than in the game
local BACK = 4                                       -- frames his arm takes back
local FAR, NEAR, UP = 38, 24, 18                     -- pixels from Zero to the weapon: arm out, arm back, height
local BOOM = { 5, 6, 6, 7, 7, 10, 10, 11, 11 }       -- pictures of the game's explosion, one per frame
local count, held, done = 0, 0, false                -- this thrust: frames, frames held, has it changed the weapon
local hand, boom = nil, nil                          -- the two things to see: the new weapon, the explosion

local function alive(e) return e and M.rp(e.o + O.UPDATE) == A.NOP and M.rp(e.o + O.SPRITES) == e.sprites end
local function remove(e)
  if alive(e) then M.w8(e.o + O.FLAGS, 0x0A); M.wp(e.o + O.UPDATE, A.FREE) end
end
function V.card_forget() hand, boom, count, held, done = nil, nil, 0, 0, false; V.give_row("the Card Key's new weapon") end
function V.card_end() remove(hand); remove(boom); V.card_forget() end

local function looks_right() return M.r8(A.ZOBJ + O.FLAGS) & 0x10 ~= 0 end
-- sheets: where the thrust's pictures are; on Steam all of them lie as on the DS, but somewhere else in memory
local function show(w, sheets)
  remove(hand); remove(boom)
  hand, boom = nil, nil
  local x, y = zero_xy()
  local o = V.effect(x + (looks_right() and FAR or -FAR) * 256, y - UP * 256)
  if o then
    boom = { o = o, sprites = M.rp(o + O.SPRITES), age = 0 }
    M.w8(o + O.LAYER, 0); w16(o + O.FRAME, BOOM[1])
  end
  local p, sheet = PICTURES[w.id], A.SHEETS
  if not p then return end
  local move, ds = 0, A.SHEETS_DS
  if not sheet then
    ds = true
    sheet = A.SHEETS_LIKE
    move = sheets - sheet[3]                         -- the Card Key's own sheet
  end
  local at, colors, first, n = table.unpack(p, ds and 9 or 5, ds and 12 or 8)
  o = V.effect(x, y)
  if not o then return end
  M.w8(o + O.FLAGS, 0x0A)                            -- not to be seen yet
  local tiles = S.traits[S.slot].gemini and A.TILES_A or math.min(A.TILES_B, A.TILES_END - n)   -- Gemini uses the others
  M.put(tile_at(tiles), M.get(at + move, n * A.TILE_SIZE))
  hand = { o = o, sprites = sheet[p[1]] + move, age = 0, back = 0, slot = S.slot, x = p[3], y = p[4], colors = {} }
  for i = 0, 28, 4 do hand.colors[i] = M.r32(colors + move + i) end
  V.give_row("the Card Key's new weapon")
  local row = V.take_row("the Card Key's new weapon", hand.colors)
  M.wp(o + O.SPRITES, hand.sprites)
  w16(o + O.FRAME, p[2] + (ds and p[1] == 5 and 1 or 0))
  M.w32(o + O.TILE, row << 12 | 0x800 | (tiles - first))
end

local function hand_step(thrust)
  if not hand then return end
  if not alive(hand) then hand = nil; return end
  hand.age = hand.age + steps
  hand.back = thrust and 0 or hand.back + steps
  if hand.back > BACK or hand.slot ~= S.slot then remove(hand); hand = nil; return end
  local o, right, x, y = hand.o, looks_right(), zero_xy()
  local far = (hand.back == 0 and FAR or hand.back == 1 and (FAR + NEAR) // 2 or NEAR) + hand.x
  M.w8(o + O.MIRROR, right and 1 or 0)
  M.w32(o + O.TILE, M.r32(o + O.TILE) & ~0x100000 | (right and 0x100000 or 0))
  M.w32(o + O.X, x + (right and far or -far) * 256); M.w32(o + O.Y, y - (hand.y + UP) * 256)
  V.take_row("the Card Key's new weapon", hand.colors)   -- again: the game may load its own there
  M.w8(o + O.FLAGS, (hand.age < DELAY and 0x0A or 0x0B) | (right and 0x10 or 0))
end

local function boom_step()
  if not boom then return end
  boom.age = boom.age + steps
  if not BOOM[boom.age] or not alive(boom) then remove(boom); boom = nil; return end
  w16(boom.o + O.FRAME, BOOM[boom.age])
end

function V.shuffle_pick()
  local mine, now = S.pair[S.slot], S.pair[3 - S.slot]
  local list = {}
  for _, w in ipairs(POOL) do if w.type ~= mine.type and w ~= now then list[#list + 1] = w end end
  return list[1] and list[math.random(#list)] or now
end
local function shuffle(sheets)
  local other = 3 - S.slot
  local w = (Z4DD.shuffle_pick or V.shuffle_pick)()   -- (tests choose the weapon)
  local t = roll_traits({ w, S.pair[S.slot] })[1]
  if t.barrier then t = NORMAL end                   -- a floating shield has to be the second weapon
  if S.traits[other].barrier then V.redraws = V.redraws + 1 end   -- ends the old one, like a new draw
  S.pair[other], S.traits[other] = w, t
  S.shuffles = S.shuffles + 1
  show(w, sheets)
end

function V.card_step()
  if not A.FLIST then return end
  local thrust = nil
  if S.pair[S.slot].id == CARD then
    for _, a in ipairs(objects() or {}) do
      if M.r8(a + O.ID) == THRUST and M.r8(a + O.KIND) == 1 and not copies[a] and M.rp(a + O.UPDATE) ~= A.FREE then thrust = a end
    end
  end
  if thrust then
    if count == 0 then remove(hand); hand = nil end  -- the next card
    count = count + steps
    V.card_sheets = M.rp(thrust + O.SPRITES)
    -- Arm out: the thrust's own timer (it ends at 5) and Zero's animation stand still
    local timer, left = M.r8(thrust + O.MODE + 6), r16(A.ZOBJ + O.ANIM + 2)
    if held < HOLD and M.r8(thrust + O.MODE) == 1 and M.r8(thrust + O.MODE + 1) == 1 and timer >= 3 and left < 8 then
      held = held + steps
      M.w8(thrust + O.MODE + 6, timer - steps); w16(A.ZOBJ + O.ANIM + 2, left + steps)
    end
  end
  if count > 0 and not done and (count >= OUT or not thrust) then done = true; shuffle(V.card_sheets) end
  if not thrust then count, held, done = 0, 0, false end
  if thrust and done then M.w8(thrust + O.FLAGS, M.r8(thrust + O.FLAGS) & ~1) end   -- the card is gone, its thrust still hits
  hand_step(thrust)
  if not hand then V.give_row("the Card Key's new weapon") end
  boom_step()
end
end)()


------------------------------------ Switches and vines: any attack works
-- The game wants the empty Z-Knuckle there. A switch notices other attacks but does nothing; a vine has to be cut and
-- then grows back for two seconds. So do what the game does after a pull. An attack made right against them starts
-- behind them and hits nothing: attacking them from this close counts as well. (The game's own mark for "touches Zero",
-- 0x04 in the hit word, stays set after he left: no use here.)
;(function()
local FOREST, TELEPORTER = 0x06, 0x0E                -- the stages
local SWITCH, VINE = 0x45, 0x2E                      -- the objects' IDs
local TOUCHED, PULLED = 0x08, 0x20000                -- how it was hit: by an attack without effect, by the empty Z-Knuckle
local CLOSE_X, CLOSE_Y = 44 * 256, 40 * 256          -- walking into one leaves 9-17 pixels; from 40 on, the attacks hit
local WHOLE, GONE = 0xFF, 4                          -- a vine's HP at first, its last state
local SWITCH_BIT = 0x4A                              -- the first switch's bit in the two lists of things done

function V.any_attack()
  local stage = M.r8(A.STAGE)
  local id = stage == TELEPORTER and SWITCH or stage == FOREST and VINE
  if not id or not A.SLIST or not A.DONE then return end
  local wtype = M.r8(A.WTYPE)
  local attacking = M.r8(A.READY) == 0x03 and wtype >= 3 and wtype <= 7
  local lamp = wtype == 3 and M.r8(A.WITEM) == 0x12  -- its light cuts nothing
  local zx, zy = r32s(A.ZOBJ + O.X), r32s(A.ZOBJ + O.Y)
  local way = M.r8(A.ZOBJ + O.FLAGS) & 0x10 ~= 0 and 1 or -1
  for _, a in ipairs(V.solids() or {}) do
    if M.r8(a + O.ID) == id and M.r8(a + O.MODE) == 1 then
      local hit = M.r32(a + O.STATUS - 4)
      local ahead = (r32s(a + O.X) - zx) * way
      local close = attacking and ahead >= 0 and ahead <= CLOSE_X and math.abs(r32s(a + O.Y) - zy) <= CLOSE_Y
      if hit & PULLED ~= 0 then                      -- the game does the rest
      elseif id == VINE then
        local state = a + O.MODE + 4
        if (r16(a + O.HP) < WHOLE or close and not lamp) and M.r8(state) ~= GONE then
          M.w8(state, GONE); M.w8(a + O.MODE + 1, 0); M.w8(a + O.MODE + 2, 0)
        end
      elseif (close or hit & TOUCHED ~= 0) and M.r8(a + O.OWNER) == 0 then
        local bit = SWITCH_BIT + M.r8(a + O.MODE + 5)
        local at, mask = bit >> 3, 1 << (bit & 7)
        if M.r8(A.DONE[1] + at) & mask == 0 then
          M.w8(a + O.OWNER, 1)                       -- it moves by itself now
          for _, list in ipairs(A.DONE) do M.w8(list + at, M.r8(list + at) | mask) end
        end
      end
    end
  end
end
end)()


------------------------------------ The Card Key's door is open from the start
-- The door looks at CARD_DOOR when it appears; one that already waits for the card gets what the game does after it.
function V.open_card_door()
  if not A.CARD_DOOR or M.r8(A.STAGE) ~= 0x08 or M.r8(A.CARD_DOOR) ~= 0 then return end
  local list = V.solids()
  if not list then return end                        -- wrong right now: look again in the next frame
  M.w8(A.CARD_DOOR, 1)
  for _, a in ipairs(list) do
    local step = a + O.MODE + 1                      -- 3 = locked
    if M.r8(a + O.ID) == 0x04 and M.r8(a + O.MODE + 4) == 7 and M.r8(a + O.MODE) == 1 and M.r8(step) == 3 then
      M.w8(step, 0); M.w8(step + 1, 0); M.w8(step + 2, 0)
    end
  end
end


function V.step()
  if not A.WLIST then return end
  local list = objects()
  V.list_ok = list ~= nil
  if not list then V.forget(); return end           -- wrong right now: change nothing, look again in the next frame
  -- Ours are the ones that still do nothing and are in the list; others of that kind are left over
  -- from a savestate.
  local idle = {}
  for _, a in ipairs(list) do if M.rp(a + O.UPDATE) == A.NOP then idle[a] = true end end
  if barrier and barrier.age < START then idle[barrier.o] = true end
  for o in pairs(copies) do if not idle[o] then copies[o] = nil end end
  for a in pairs(idle) do if not copies[a] then release(a) end end
  for o in pairs(waves) do if not copies[o] then waves[o] = nil end end
  if spin and not copies[spin.o] then spin = nil end
  if orbit and not copies[orbit.o] then orbit = nil end
  if barrier and not copies[barrier.o] then V.carpet_end(); barrier = nil; V.give_row("shield") end
  V.carpet_clean()
  if gemini and gemini.body and not copies[gemini.body] then gemini.body = nil end

  local weapon = (S.rolls + V.redraws) * 2 + S.slot
  local new = last_weapon and weapon ~= last_weapon
  if new or stopped_for > 10 then end_copies(list, not new) end
  last_weapon, stopped_for = weapon, 0

  local trait = S.traits[S.slot]
  -- Mashing B: the next attack starts before the last one is over, then the second byte goes back to 1
  local part = M.r8(A.READY + 1)
  attack = M.r8(A.READY) == 0x03 and (part == 1 and attack_part > 1 and 1 or attack + 1) or 0
  attack_part = part
  if attack == 1 then Log.count("attacks"); V.thrusts = V.thrusts + 1 end
  steer(list, trait)
  if trait.wave or trait.spin then
    for _, a in ipairs(ready_swings(list)) do
      if trait.wave then wave_start(a, list) else spin_start(a) end
    end
  end
  V.copy_hits(list)
  wave_step()
  V.flights_step()
  spin_step()
  gemini_step(list, trait.gemini)
  giant_step(list, trait.giant)
  orbit_step(list, trait.orbit)
  V.copies_rest()
  V.recoil_step(list, trait.touch)
  barrier_step(S.traits[2].barrier)
  if barrier and barrier.age > START then
    if S.traits[2].reflect then V.reflect_step(barrier.o) end
    if S.traits[2].carpet then V.carpet_step(barrier.o) end
  end
end

------------------------------------ Damage numbers
-- Each hit shows its damage: a sprite with the game's own means (an effect that does nothing) and our digits.
-- The hit that kills shows its full damage, not only the HP that was left.
;(function()
local UP, FALL, TIME = 3.5, 0.25, 34                 -- first speed upwards and gravity (pixels per frame), frames it stays
local HEAD, TOP = 28, 74                             -- pixels: start above the enemy's feet; not higher than this above the screen's middle
local SIDE = { 0, -9, 0, 9 }                         -- several hits in a row: pixels to the side, by turns
local DRIFT_MIN, DRIFT_MAX = 0.1, 0.6                -- to the side: a random speed, kept for the whole way
local KEEP = 24                                      -- places the game's list of effects keeps
local DIGITS = { [0] = ".##.#..##..##..##..#.##.", "..#..##...#...#...#..###", "###....#..#..#..#...####",   -- 4 x 6 pixels
  "###....#.##....#...####.", "#..##..#####...#...#...#", "#####...###....#...####.", ".##.#...###.#..##..#.##.",
  "####...#..#...#..#...#..", ".##.#..#.##.#..##..#.##.", ".##.#..##..#.###...#.##." }
-- GBA: there is no room of its own for them. Pairs of tiles only the traits use (a second Zero and his weapon), the least
-- used ones first. Not every pose shows all of them: a number takes the pair that stays off the screen for the longest
-- time, and moves on when the pair is needed.
local PAIRS = { 0xB2, 0xB4, 0xB0, 0xB6 }
for t = 0x4E, 0x30, -2 do PAIRS[#PAIRS + 1] = t end
for t = 0xAE, 0x90, -2 do PAIRS[#PAIRS + 1] = t end
local TILES_OF = { [0] = { 1, 4, 16, 64 }, { 2, 4, 8, 32 }, { 2, 4, 8, 32 }, { 0, 0, 0, 0 } }   -- by shape and size
local LATER = 24                                     -- Gemini shows what Zero and his blade showed this many frames ago
local shown, turn, used, soon, now = {}, 0, {}, {}, 0
local last, armors, clock = {}, {}, nil
local N = { shown = shown, count = 0, skipped = 0, moved = 0 }  -- for the tests
V.numbers = N

-- The number as a 16 x 8 picture with a dark edge: two tiles, 16 words. Colors: the lightest and the darkest of Zero's own
local function picture(number)
  local white, black, most, least = 1, 1, -1, 999
  local row = A.WSLOTS or 0x05000200
  for i = 1, 15 do
    local c = r16(row + i * 2)
    local light = (c & 31) + (c >> 5 & 31) + (c >> 10 & 31)
    if light > most then white, most = i, light end
    if light < least then black, least = i, light end
  end
  local text = tostring(math.min(number, 999))
  local left, dots = (16 - #text * 5 - 1) // 2 + 1, {}
  for n = 1, #text do
    for i = 0, 23 do
      if DIGITS[tonumber(text:sub(n, n))]:sub(i + 1, i + 1) == "#" then dots[(1 + i // 4) * 16 + left + (n - 1) * 5 + i % 4] = true end
    end
  end
  local function edge(x, y)
    for dy = -1, 1 do
      for dx = -1, 1 do if x + dx >= 0 and x + dx < 16 and dots[(y + dy) * 16 + x + dx] then return true end end
    end
  end
  local words = {}
  for t = 0, 1 do
    for y = 0, 7 do
      local v = 0
      for x = t * 8, t * 8 + 7 do v = v | (dots[y * 16 + x] and white or edge(x, y) and black or 0) << x % 8 * 4 end
      words[#words + 1] = v
    end
  end
  return words
end

-- GBA: which pairs does the screen show now, and which will Gemini need?
local function look_at_screen()
  now = now + 1
  local mine = {}
  for _, n in pairs(shown) do mine[n.tile] = true; if n.old then mine[n.old.tile] = true end end
  local oam = M.get(0x07000000, 1024)
  local at = type(oam) == "string" and string.byte or function(t, i) return t[i] end
  for i = 1, 1017, 8 do
    local a, tile = at(oam, i + 1), at(oam, i + 4) | (at(oam, i + 5) & 3) << 8
    if a & 3 ~= 2 and tile < 0xC0 then
      local size = at(oam, i + 3) >> 6
      if not (mine[tile] and a >> 6 == 1 and size == 0 and at(oam, i + 5) >> 4 == 0) then
        for t = tile & ~1, tile + TILES_OF[a >> 6][size + 1] - 1, 2 do
          used[t] = now
          local to = t < 0x30 and t + 0x90 or t >= 0x60 and t < 0x90 and t - 0x30
          if to then
            local list = soon[to] or {}; soon[to] = list
            if list[#list] ~= now + LATER then list[#list + 1] = now + LATER end
          end
        end
      end
    end
  end
end
local function free_pair()
  local taken, best, most = {}, nil, nil
  for _, n in pairs(shown) do taken[n.tile] = true; if n.old then taken[n.old.tile] = true end end
  for _, t in ipairs(PAIRS) do
    local list = soon[t] or {}
    while list[1] and list[1] <= now do table.remove(list, 1) end
    local free = (used[t] or -9) >= now - 1 and 0 or list[1] and list[1] - now or 99
    if not taken[t] and (not most or free > most) then best, most = t, free end
  end
  return best, most
end

-- Our digits into the pair; what was there before goes back afterwards, unless something else was put there since
local function put_digits(p, words)
  local at, before, same = tile_at(p.tile), {}, p.under ~= nil
  if not A.OWN_TILES then
    for i = 1, 16 do before[i] = M.r32(at + i * 4 - 4); same = same and before[i] == words[i] end
  end
  if same then return end
  p.under = before
  for i = 1, 16 do M.w32(at + i * 4 - 4, words[i]) end
end
local function put_back(p, words)
  if A.OWN_TILES or not p.under then return end
  local at = tile_at(p.tile)
  for i = 1, 16 do if M.r32(at + i * 4 - 4) ~= words[i] then return end end
  for i = 1, 16 do M.w32(at + i * 4 - 4, p.under[i]) end
end

local function sheet(o) return o + A.FPOOL_SIZE - 8 end   -- how the sprite is put together: at the end of its own slot
local function alive(o) return M.rp(o + O.UPDATE) == A.NOP and M.rp(o + O.SPRITES) == sheet(o) end
local function new_number(x, y, tile)
  local L, size = O.LIST, A.FPOOL_SIZE
  local off = M.rp(A.FLIST + L.FIRST_FREE) - A.FPOOL
  if off < 0 or off % size ~= 0 or off >= size * 64 or M.rp(M.rp(A.FLIST + L.LAST)) ~= A.FLIST + L.HEAD then return nil end
  local o, _, id = free_slot(A.FLIST, size, KEEP)
  if not o then return nil end
  local values = {}
  local function set(at, v)                          -- 4 bytes; a pointer has 8 on Steam
    local half = at % L.UNIT
    values[at - half] = (values[at - half] or 0) | (v & 0xFFFFFFFF) << half * 8
  end
  set(O.KIND, 0x000B0505); set(O.SHAPE, 0x1000); set(O.TILE, tile); set(O.X, x); set(O.Y, y)
  values[O.UPDATE], values[O.DRAW], values[O.SPRITES], values[O.DRAW_AT] = A.NOP, A.DRAW_NORMAL or A.DUST_LOOK[O.DRAW], sheet(o), o + O.X
  set(size - 8, 1 << 16 | 4); set(size - 4, 0xFCF84000)   -- one part, 4 bytes from here: 16 x 8 pixels around the middle
  link(A.FLIST, size, o, id, values)
  return o
end
local function drop(i)
  local n = shown[i]
  shown[i] = nil
  if alive(n.o) then
    M.w8(n.o + O.FLAGS, 0x0A); M.wp(n.o + O.UPDATE, A.FREE); M.w32(sheet(n.o), 0); M.w32(sheet(n.o) + 4, 0)
    put_back(n, n.words)
    if n.old then put_back(n.old, n.words) end
  end
end

function N.show(number, x, y)
  turn = turn % 4 + 1
  if shown[turn] then drop(turn) end
  local tile = A.OWN_TILES and A.OWN_TILES + turn - 1 or free_pair()
  x, y = x + SIDE[turn] * 256, y - HEAD * 256
  local o = new_number(x, y, tile)
  if not o then N.skipped = N.skipped + 1; return end
  N.count = N.count + 1
  local side = SIDE[turn] ~= 0 and SIDE[turn] or math.random() - 0.5     -- the ones at the side drift away from the middle
  local drift = (DRIFT_MIN + math.random() * (DRIFT_MAX - DRIFT_MIN)) * (side < 0 and -256 or 256)
  shown[turn] = { o = o, x = x, y = y, drift = drift, up = UP * 256, age = 0, number = number, tile = tile, words = picture(number) }
  put_digits(shown[turn], shown[turn].words)
end

local function move(frames)
  for i = 1, 4 do
    local n = shown[i]
    if n and not alive(n.o) then shown[i] = nil      -- another stage, or a savestate
    elseif n then
      n.age = n.age + frames
      if n.age > TIME then drop(i)
      else
        for _ = 1, frames do n.x, n.y, n.up = n.x + n.drift, n.y - n.up, n.up - FALL * 256 end
        M.w32(n.o + O.X, math.floor(n.x))
        M.w32(n.o + O.Y, math.floor(math.max(n.y, r32s(A.CAMERA_Y) - TOP * 256)))
        if not A.OWN_TILES then
          if n.old then put_back(n.old, n.words); n.old = nil end          -- its last frame is over
          if used[n.tile] == now then
            local tile, free = free_pair()
            if free > 0 then                         -- the screen still shows the old pair once more
              n.old = { tile = n.tile, under = n.under }
              n.tile, n.under = tile, nil
              M.w32(n.o + O.TILE, M.r32(n.o + O.TILE) & ~0x3FF | tile)
              put_digits(n.old, n.words); N.moved = N.moved + 1
            end
          end
          put_digits(n, n.words)
        end
      end
    end
  end
end
local function sweep()                               -- numbers saved in a savestate, or left by a script that was stopped
  local mine = {}
  for _, n in pairs(shown) do mine[n.o] = true end
  for i = 0, 63 do
    local o = A.FPOOL + i * A.FPOOL_SIZE
    if not mine[o] and alive(o) then M.w8(o + O.FLAGS, 0x0A); M.wp(o + O.UPDATE, A.FREE) end
  end
end

-- What can be hurt, out of an object's hit boxes: 24 bytes each; byte 0 = 1 can be hurt, 2 = 1 shares Zero's rules,
-- 8 armor, 9 flags (02 can't be hurt), 11 how many follow. Many enemies change it in the frame of the hit.
local function armor_of(a)
  local p = M.rp(a + O.BODY)
  for _ = 1, 8 do
    local at = p >> 24
    if at ~= 2 and at ~= 3 and at ~= 8 and at ~= 0x141 and at ~= 0x142 then return nil end
    local kind = M.r8(p + 8)
    if M.r8(p) == 1 and kind >= 1 and kind <= 8 and M.r8(p + 9) & 2 == 0 then return p end
    if M.r8(p + 11) == 0 then return nil end
    p = p + 24
  end
end
-- The game's own formula. nil: can't tell
local function damage_of_hit(a)
  local by, armor = M.rp(a + O.OPPONENT) - O.BODY, armors[a]
  if by == A.ZOBJ then                               -- it touches Zero as well: which attack was it?
    by = nil
    for i = 0, A.WPOOL_N - 1 do
      local w = A.WPOOL + i * A.WPOOL_SIZE
      if M.r8(w + O.FLAGS) & 1 == 1 and M.r8(w + O.STATUS) & 4 == 4 then
        by = w
        if M.rp(w + O.OPPONENT) == a + O.BODY then break end
      end
    end
  end
  local off = by and by - A.WPOOL or -1
  if not armor or off < 0 or off % A.WPOOL_SIZE ~= 0 or off >= A.WPOOL_N * A.WPOOL_SIZE then return nil end
  local power, element = M.r8(by + O.DAMAGE), M.r8(by + O.ELEMENT)
  if element > 3 then return nil end
  local quarters = M.r32(A.WEAK + M.r8(armor + 8) * 16 + element * 4)
  if quarters >= 9 then return nil end
  local n, flags = power * quarters // 4, M.r8(armor + 9) | M.r8(a + O.DAMAGE + 4)
  if M.r8(armor + 2) == 1 then
    if M.r8(A.DONE[1] + 4) & 0x10 ~= 0 and power == 0xFE then n = 8 end
    if M.r8(A.DONE[1]) & 4 ~= 0 then n = n // 2 end
  end
  if flags & 0x80 ~= 0 then n = n * 2 end
  if flags & 0x20 ~= 0 then n = n // 2 end
  return math.max(1, n)
end

-- Zero or an attack of his: stage objects hurt some bosses in every frame
local function by_zero(a)
  local off = M.rp(a + O.OPPONENT) - O.BODY - A.WPOOL
  return off == A.ZOBJ - A.WPOOL or off >= 0 and off % A.WPOOL_SIZE == 0 and off < A.WPOOL_N * A.WPOOL_SIZE
end
local function look_at(a, missed)
  local hp, kind, old = r16(a + O.HP), r16(a + O.KIND), last[a]
  if old and old.kind == kind then
    if hp < old.hp and (missed or M.r8(a + O.STATUS) & 1 == 1) and by_zero(a) then     -- the traits have corrected the HP already
      local lost, full = old.hp - hp, hp == 0 and damage_of_hit(a) or 0
      if N.log then N.log(a, lost, damage_of_hit(a), hp) end
      N.show(math.max(lost, full), r32s(a + O.X), r32s(a + O.Y))
    end
  else armors[a] = nil end
  if M.r8(a + O.FLAGS) & 5 ~= 0 then armors[a] = armor_of(a) or armors[a] end      -- (some bosses never have bit 0)
  last[a] = { hp = hp, kind = kind }
end

function V.numbers_forget()                          -- another game: its memory is not ours to change
  for i in pairs(shown) do shown[i] = nil end
  last, armors, used, soon, clock = {}, {}, {}, {}, nil
end
function V.numbers_end()
  for i = 1, 4 do if shown[i] then drop(i) end end
  last = {}
end
function V.numbers_step()
  if not A.FLIST then return end
  local t = M.r32(A.IGT)
  local passed = clock and t - clock or -1
  clock = t
  local box = M.r8(A.MESSAGE + 0x0C)
  if M.r32(A.GMODE) ~= GMODE_PLAY or box == 1 or box == 2 then return V.numbers_end() end   -- a menu or a text box: they would be in front of it
  if passed < 0 or passed > MAX_STEP + 1 then last = {}; sweep() end  -- a savestate, or the start (it stands still when a boss dies)
  if host == "ce" and passed == 0 then return end
  if not A.OWN_TILES then look_at_screen() end
  move(host == "ce" and math.max(1, math.min(passed, MAX_STEP)) or 1)
  local missed = host == "ce" and passed > 1
  look_at(A.BOSS, missed)
  for i = 0, A.EPOOL_N - 1 do look_at(A.EPOOL + i * A.EPOOL_SIZE, missed) end
end
end)()

-- Rapid rods: end the thrust early
local CUT, thrust = 13, 0
local CUT_AT = {}
function V.cut_thrust(id)
  thrust = M.r8(A.READY) == 0x03 and M.r8(A.WTYPE) == 6 and thrust + 1 or 0
  if thrust >= (CUT_AT[id] or CUT) then M.w8(A.READY, 0x01); thrust = 0 end
end

-- The script stops
function V.finish()
  V.card_end()
  if not A.WLIST or not next(copies) then return end
  local list = objects()
  if list then end_copies(list) end
end
end   -- visible traits

-- A shield with Barrier, Reflect, Recoil or Giant floats by itself: it is always the second weapon, and R does not switch to it.
local function draw_traits()
  S.traits = roll_traits(S.pair)
  if S.traits[1].barrier and S.traits[2].barrier then S.traits[1] = NORMAL end   -- a pool of shields only
  if S.traits[1].barrier then
    S.pair, S.traits = { S.pair[2], S.pair[1] }, { S.traits[2], S.traits[1] }
  end
  if S.traits[2].barrier then
    S.slot = 1
    -- the shield's picture is where Gemini keeps a blade's
    if S.traits[1].gemini and S.pair[1].type == 7 then S.traits[1] = NORMAL end
  end
end

local function roll()
  S.pair = roll_pair(S.pair)
  draw_traits()
end

-- What the traits do to attacks and to the weapon's colors
local function trait_frame()
  local t = S.traits[S.slot]
  if t.rgb then rgb_step(t) end
  traits_step()
  V.step()
  tint(t.rgb and rainbow(t) or SETTINGS.TRAIT_COLOR and t.color or nil)
end

-- GBA, DS: Zero is hit (17 frames; mode 04 with 02 after it is his death). Attacks on the screen go on.
local function is_hit()
  return A.WLIST and M.r32(A.GMODE) == GMODE_PLAY and M.r8(A.ZMODE1) == 0x04 and M.r8(A.ZMODE1 + 1) < 2
end

local function randomizer_step(scene)
  -- Zero is hit: the countdown goes on, only a draw waits until he can move again. With HP 0 he dies: it waits.
  local hit = scene == "talk" and M.r32(A.GMODE) == GMODE_PLAY and M.r8(A.ZMODE1) == 0x04 and M.r8(A.ZMODE1 + 1) < 2
    and M.r8(A.ZOBJ + O.HP) ~= 0
  local counting = scene == "play" or hit or (scene == "talk" and not SETTINGS.PAUSE_IN_TALK)
  S.running = counting
  if counting then
    S.remaining = S.remaining - steps
    if S.remaining <= 0 and not hit then
      Z4DD.roll()
      S.rolls = S.rolls + 1
      S.remaining = math.max(S.remaining + PERIOD_F, 1)   -- a draw that waited is not late for the next one
      pending = true   -- written on the next free-play frame
    end
  end
  if scene ~= "play" then
    was_play = false
    if scene == "jump" then forget_objects() end
    if scene == "talk" and SETTINGS.TRAITS and is_hit() then
      trait_frame()
      if SETTINGS.CARD_SHUFFLE then V.card_step() end
      if SETTINGS.ANY_ATTACK then V.any_attack() end
      return
    end
    if scene == "talk" then tint(nil) end
    V.wait(scene)
    return
  end
  local resumed = not was_play
  was_play = true
  if pending then pending = false; apply_weapon() end

  M.w8(A.AMMO, AMMO_FULL)
  M.w8(A.ATTACK, ATTACK_C)
  -- After the pause menu the game would draw the Z-Knuckle's weapon with the main weapon's colors and place for pictures;
  -- the trait colors and the visible traits work with the other ones.
  if A.LOADED and M.r8(A.LOADED) == NO_WEAPON then
    M.w8(A.LOADED, 1); M.w8(A.LOADED + 1, NO_WEAPON)
  end

  -- type C switch: follow it once it has held for SWITCH_FRAMES
  local want_slot = (M.r8(A.TYPEC) == 0 or S.traits[2].barrier) and 1 or 2
  if want_slot ~= S.slot then
    switch_hold = switch_hold + 1
    if switch_hold > SWITCH_FRAMES then
      S.slot = want_slot
      switch_hold = 0
      apply_weapon()
    end
  else
    switch_hold = 0
  end

  -- lost the weapon (thrown away, picked up an enemy's, death, savestate): put it back
  if holds_rolled_weapon() then
    mismatch = 0
  else
    mismatch = mismatch + 1
    if resumed or mismatch > BUFFER_F then apply_weapon() end
  end
  M.w8(A.WSUB, M.r8(A.WTYPE))
  release_stuck()
  if S.traits[S.slot] == TRAITS.rapid3 then V.cut_thrust(S.pair[S.slot].id) end

  if (SETTINGS.COOLDOWN_BOOST or S.traits[S.slot].rapid) and tick % 5 == 0 then cooldown_step() end
  if SETTINGS.TRAITS then trait_frame() end
  if SETTINGS.CARD_SHUFFLE then V.card_step() end
  if SETTINGS.ANY_ATTACK then V.any_attack() end
end

local refill, tank_stage = false, nil               -- the sub-tanks are to be filled; the last stage
local function extras_step(scene)
  local stage = M.r8(A.STAGE)
  if scene == "jump" then tank_stage = nil         -- a savestate, or the save after a game over
  else
    if tank_stage and stage ~= tank_stage then refill = true end
    tank_stage = stage
  end
  local dying = M.r8(A.ZMODE1) == 0x04 and M.r8(A.ZOBJ + O.HP) == 0
  if dying then refill = true end
  -- Not only in play: after a mission comes a scene in the base with the time stopped, then the game's menu to save.
  local ready = scene ~= "jump" and M.r32(A.GMODE) == GMODE_PLAY and not dying
  if SETTINGS.SUBTANK_REFILL and ready and (refill or stage == BASE_STAGE) then
    if scene == "play" then refill = false end     -- the game writes the old values again just before
    for i = 0, 3 do
      local v = M.r8(A.TANKS + i)
      if v ~= NOT_OWNED and v ~= TANK_FULL then M.w8(A.TANKS + i, TANK_FULL) end
    end
  end
  if scene ~= "play" then return end
  if SETTINGS.FREE_ICEWOLF_SUBTANK and not (A.CARD_DOOR and SETTINGS.OPEN_CARD_DOOR) then
    local a = A.TANKS + ICEWOLF_TANK - 1
    if M.r8(a) == NOT_OWNED then M.w8(a, 0x00) end
  end
  local mask = (SETTINGS.FREE_RECIPE and 0x0F or 0) | (SETTINGS.FREE_PART and 0xF0 or 0)
  if mask ~= 0 then
    for i = 0, 6 do
      local v = M.r8(A.RECIPES + i)
      if v & mask ~= mask then M.w8(A.RECIPES + i, v | mask) end
    end
  end
  -- Before the elf joins; the game does not change the level then (in easy mode it sets 5 itself). A save with an elf stays.
  if A.ELF and SETTINGS.START_ELF_LEVEL > 0 and M.r8(A.ELF + 5) == 0xFF and M.r8(A.ELF) == 0 and M.r8(A.DIFFICULTY) ~= 1 then
    M.w8(A.ELF, math.min(SETTINGS.START_ELF_LEVEL, 7))
  end
  -- S-Crystals in the first stage: before the elf joins and not in the base, where they are spent
  if A.S_CRYSTALS and M.r8(A.ELF + 5) == 0xFF and M.r8(A.STAGE) ~= BASE_STAGE then
    local v, want = M.r8(A.S_CRYSTALS), math.min(SETTINGS.START_S_CRYSTALS, 15)
    if v & 15 < want then M.w8(A.S_CRYSTALS, v & 0xF0 | want) end
  end
  local limit = SETTINGS.BOSS_INVINCIBILITY
  local short = S.traits and S.traits[S.slot].boss_inv
  if short and not (limit and limit > 0 and limit < short) then limit = short end
  if limit and limit > 0 and limit < BOSS_INV_MAX then
    local v = M.r8(A.BOSS_INV)
    if v > limit and v <= BOSS_INV_MAX then M.w8(A.BOSS_INV, limit) end
  end
end

---------------------------------------------------------------------- outputs (views of S)
local function json_str(s)
  return '"' .. tostring(s):gsub('[%c"\\]', function(c)
    if c == '"' then return '\\"' elseif c == "\\" then return "\\\\"
    else return string.format("\\u%04x", c:byte()) end
  end) .. '"'
end

local function stream_text(active)
  if not active then return 'window.rmState={"active":false};' end
  local ws = {}
  for i, w in ipairs(S.pair or {}) do
    local t = S.traits[i]
    ws[i] = string.format('{"id":%s,"type":%d,"item":%d,"name":%s,"power":%s,"trait":%s}',
      json_str(w.id), w.type, w.item, json_str(w.name), json_str(shown_power(w, t)), json_str(t.id))
  end
  return string.format('window.rmState={"active":true,"weapons":[%s],"slot":%d,"interval":%d,'
    .. '"remaining":%d,"running":%s,"scene":%s,"rolls":%d,"shuffles":%d};',
    table.concat(ws, ","), S.slot, PERIOD_F * 1000 // 60, math.max(S.remaining, 0) * 1000 // 60,
    S.running and "true" or "false", json_str(S.scene), S.rolls, S.shuffles)
end

local warned = {}
local function write_file(name, content)
  local f = io.open(path(name), "w")
  if not f then
    if not warned[name] then log("cannot write " .. path(name)); warned[name] = true end
    return false
  end
  f:write(content)
  f:close()
  return true
end

-- The log: what changed since the last frame
if Log.on then
  local MARK_KEYS, MARK_FRAMES = 0x380, 60         -- L + R + Down
  -- From the console (0 = pressed), not from the game, which does not look at them all the time. mGBA refuses every other call
  -- in the same frame after this read ("Function called from invalid context"), so it must be the last one of the frame.
  -- On DS BizHawk gives 0 there (all pressed), and Steam has no such place: use the game's own word.
  local function buttons()
    if A.SCENES_AT == 2 or A.WSLOTS then return r16(A.PAD) & 0x3FF end
    return ~(host == "mgba" and emu:read16(0x04000130) or r16(0x04000130)) & 0x3FF
  end
  local seen, held, marks, wrong, lost, marked, looked = {}, 0, 0, 0, false, false, nil
  local function name(i) return S.pair[i].name .. (S.traits[i].id ~= "" and " (" .. S.traits[i].id .. ")" or "") end
  local function place()
    return string.format("stage %02X checkpoint %d, Zero at %d,%d, HP %d", M.r8(A.STAGE), M.r8(A.STAGE + 2),
      r32s(A.ZOBJ + O.X) >> 8, r32s(A.ZOBJ + O.Y) >> 8, M.r8(A.ZOBJ + O.HP))
  end
  local function used()                            -- what the weapon did that was in the hand until now
    local c = Log.counts
    if c.attacks and seen.weapon then
      Log.add("  used %s: %d attacks, %d copies, %d orbits", seen.weapon, c.attacks, c.copies or 0, c.orbits or 0)
    end
    Log.counts = {}
  end
  local function snapshot()
    Log.add("  %s, scene %s, mode %08X, Zero mode %08X, ready %06X, clock %d", place(), S.scene, M.r32(A.GMODE), M.r32(A.ZMODE1),
      M.r32(A.READY) & 0xFFFFFF, M.r32(A.IGT))
    Log.add("  1: %s, 2: %s, in the hand: %d; the game has %02X%02X; %d s left", name(1), name(2), S.slot, M.r8(A.WTYPE), M.r8(A.WITEM),
      S.remaining // 60)
    for _, l in ipairs({ { "weapon objects", A.WLIST }, { "enemy shots", A.ELIST }, { "solids", A.SLIST } }) do
      local out, head = {}, l[2] + O.LIST.HEAD
      local a = M.rp(head)
      while a ~= head and #out < 40 and a >> 24 == head >> 24 do
        out[#out + 1] = string.format("%02X%s@%d,%d", M.r8(a + O.ID), copies[a] and "*" or "", r32s(a + O.X) >> 8, r32s(a + O.Y) >> 8)
        a = M.rp(a)
      end
      Log.add("  %s (* = ours): %s", l[1], table.concat(out, " "))
    end
    local on = {}
    for i = 0, A.WSLOTS and -1 or 127 do
      local o = 0x07000000 + i * 8
      if r16(o) & 0x300 ~= 0x200 then local row = r16(o + 4) >> 12; on[row] = (on[row] or 0) + 1 end
    end
    for row = 0, 15 do                             -- in the game's buffer, and on the screen
      local t = {}
      for i = 0, 28, 4 do t[#t + 1] = string.format("%08X", M.r32((A.WSLOTS or 0x05000200) + row * 32 + i)) end
      Log.add("  colors %2d%s: %s", row, A.WSLOTS and "" or string.format(", %2d sprites", on[row] or 0), table.concat(t, " "))
      if row >= 1 and row <= 7 and not A.WSLOTS then Log.add("     buffer: %s", V.colors(row)) end
    end
  end

  function Log.step(scene)
    if not seen.start then
      seen.start = true
      local t = {}
      for k, v in pairs(SETTINGS) do t[#t + 1] = k .. "=" .. tostring(v) end
      table.sort(t)
      Log.add("settings: %s", table.concat(t, " "))
    end
    if scene == "talk" and M.r8(A.ZMODE1) == 0x04 then scene = M.r8(A.ZMODE1 + 1) < 2 and "hit" or "death" end
    local where = M.r8(A.STAGE) << 8 | M.r8(A.STAGE + 2)
    if scene ~= seen.scene or where ~= seen.where then
      local tanks = {}
      for i = 0, 3 do tanks[i + 1] = string.format("%02X", M.r8(A.TANKS + i)) end
      Log.add("%s: %s, sub-tanks %s", scene, place(), table.concat(tanks, " "))
      seen.scene, seen.where = scene, where
    end
    if S.pair then
      if S.rolls ~= seen.rolls or S.shuffles ~= seen.shuffles then
        used()
        Log.add("%s: %s / %s", S.shuffles ~= seen.shuffles and seen.shuffles and "Card Key" or "draw " .. S.rolls, name(1), name(2))
        seen.rolls, seen.shuffles, seen.slot = S.rolls, S.shuffles, nil
      end
      if S.slot ~= seen.slot then
        used()
        Log.add("in the hand: %s", name(S.slot))
        seen.slot, seen.weapon = S.slot, name(S.slot)
      end
      if (mismatch > 0) ~= lost then
        lost = mismatch > 0
        Log.add(lost and "weapon gone (thrown away or replaced)" or "weapon is back")
      end
    end
    if V.list_ok == false then
      wrong = wrong + 1
      if wrong == 1 then Log.add("LIST of weapon objects looks wrong: visible traits wait"); snapshot() end
    elseif wrong > 0 then Log.add("list is right again after %d frames", wrong); wrong = 0 end
    if held >= MARK_FRAMES and not marked then
      marks, marked = marks + 1, true
      log("MARK " .. marks .. " (L + R + Down)")
      snapshot()
      Log.flush(true)
    end
    local frames = 1
    if host == "ce" then                           -- in a pause there are only 10 looks per second
      local now = getTickCount()
      frames, looked = (now - (looked or now)) * 60 / 1000, now
    end
    held = buttons() & MARK_KEYS == MARK_KEYS and held + frames or 0     -- keep this last
    marked = marked and held > 0
  end
end

local last_key = nil
local function outputs_step(force)
  if not S.pair then return end
  -- one key per visible change: rolls, slot, running, whole seconds left
  local key = string.format("%d/%d/%d/%s/%s/%d", S.shuffles, S.rolls, S.slot, tostring(S.running), S.scene,
    (S.remaining + 59) // 60)
  if key == last_key and not force then return end
  last_key = key
  if SETTINGS.STREAM_FILE ~= "" then write_file(SETTINGS.STREAM_FILE, stream_text(true)) end
end

---------------------------------------------------------------------- main
-- The addresses above are for these games only: with any other game, write nothing.
local PROCESS = "MZZXLC.exe"
local ce_code = "none"
-- Cheat Engine: find and open the game. Only for the window's thread (timer, box). When the worker
-- thread did it, Cheat Engine's window sometimes hung after the game was restarted.
local function find_steam()
  local pid = getProcessIDFromProcessName(PROCESS)
  if not pid or pid == 0 then ce_code = "none"; return end
  if getOpenedProcessID() ~= pid then openProcess(pid) end
  -- the program's build time and size: the addresses are for this build only
  local time, size = readInteger(0x140000178), readInteger(0x1400001C0)
  if not time then ce_code = "none"
  else ce_code = time == 0x650A33FF and size == 0x3DFF000 and "STEAM" or "other build" end
end

local function game_code()
  if host == "ce" then return ce_code end
  local at, c = on_ds() and CODE_DS or CODE_GBA, {}
  for i = 0, 3 do
    local b = M.r8(at + i)
    c[i + 1] = (b >= 0x20 and b < 0x7F) and string.char(b) or "?"
  end
  return table.concat(c)
end

-- DS: Zero 1-3 and the collection's menu use the same memory for other things.
local function zero4_running()
  for _, z in ipairs(A.ZERO4 or {}) do
    -- (an unseen object of ours in that slot has kind 0)
    if (M.r8(z[1] + O.KIND) ~= z[2] and not copies[z[1]]) or M.r8(z[1] + O.UID) ~= z[3] then return false end
  end
  return true
end

local function find_game()
  local code = game_code()
  if code ~= warned.game then
    warned.game = code
    warned.zero4 = nil
    last_igt, was_play, tinted, own_color, our_color = nil, false, false, {}, {}
    forget_objects()
    V.forget()
    V.card_forget()
    V.numbers_forget()
    local g = GAMES[code]
    if g then
      local before = A.WLIST
      A, O = g[2], g[3]
      if S.pair and before ~= A.WLIST then     -- Steam has other traits than GBA and DS
        Z4DD.draw_traits()
        outputs_step(true)
      end
      log(g[1] .. " found: running")
    elseif host == "ce" then
      log(code == "none" and "waiting for the game"
        or "this version of the game is not known (updated?): doing nothing")
    else
      log("game code " .. code .. " is not Rockman Zero 4 (J) B4ZJ, Mega Man Zero 4 (US) B4ZE, "
        .. "Rockman Zero Collection (J) B6ZJ or Mega Man Zero Collection (US) B6ZE: doing nothing")
    end
  end
  if not GAMES[code] then return false end
  if zero4_running() then warned.zero4 = nil; return true end
  if not warned.zero4 then warned.zero4 = true; log("waiting for Zero 4 to start in the collection") end
  last_igt, was_play, tinted = nil, false, false
  S.running, S.scene = false, "waiting"
  return false
end

-- Hold Start: a scene runs faster. All its commands are still played in their order, so nothing it does is lost;
-- only the waiting gets shorter, and each message closes on its first page. A question waits for the player.
-- Not the waits while the scene moves Zero with buttons of its own: he would jump too early and miss the place
-- where the scene waits for him (first stage's opening). Ducking (Down alone) does not move him.
-- Pictures that move or fade by the scene's clock: { command, from, to }. The game does something at one exact
-- clock value; "to" is two frames before it.
V.SCENE_CLOCK = { [0x0125] = { { 2, 0xAE } }, [0x0425] = { { 2, 0xAE } }, [0x0725] = { { 2, 0xBE } },
  [0x0A25] = { { 3, 0x18E }, { 0x192, 0x1AE } } }
-- "Mission start" and the like (object 14): the last count of each step, by the banner's kind. The stage's title
-- (object 3) has one count, which must pass 0xA0.
V.BANNER = { [0] = { [0] = 0x26, 0, 0, 0x20 }, { [0] = 0x26, 0, 0, 0x20 }, { [0] = 0x26, 0, 0, 0x20 },
  { [0] = 0x1B, 0x19, 0x3F, 0x1B, 0x19 } }
V.SCENE_O = { SIZE = 8, COMMAND = 0x0C, CLOCK = 0xD0, WAIT = 0xD4, FADE = 0x144, BUTTONS = 0x148, BANNER = 0x154, KIND = 0x0C, STEP = 0x0D, COUNT = 0x10, PAGE = 0x1C, NEXT = 0x20 }   -- GBA, DS
function V.fast_scene()
  if not A.RUNNER or not SETTINGS.FAST_SCENES then return end
  if r16(A.PAD) & 8 == 0 or M.r8(A.RUNNER + 2) & 1 == 0 or M.r8(A.GMODE + 1) ~= 4 then return end
  local F, box = A.SCENE_O or V.SCENE_O, A.MESSAGE
  local wait, command = M.r32(A.RUNNER + F.WAIT), M.rp(A.RUNNER + F.COMMAND)
  local x, y = M.r32(A.ZOBJ + O.X), M.r32(A.ZOBJ + O.Y)
  local moves = x ~= V.scene_x or y ~= V.scene_y or r16(A.RUNNER + F.BUTTONS) & 0x37F ~= 0
  V.scene_x, V.scene_y = x, y
  V.scene_still = moves and 0 or (V.scene_still or 0) + 1     -- at the top of a jump he stands still for a frame
  -- Command 1B.01 starts something in the room that takes its own time: the red alarm in the base changes the
  -- picture's colors for up to 62 frames. A fade to black (14 with bit 1) in that time would not stay black.
  V.scene_age = (V.scene_age or 0) + 1
  local passed = (command - (V.scene_at or command)) // F.SIZE
  if passed > 0 and passed < 64 then
    for i = 0, passed - 1 do if r16(V.scene_at + F.SIZE * i) == 0x011B then V.scene_signal = V.scene_age end end
  end
  V.scene_at = command
  if wait > 0 and wait < 0x10000 and command >> 24 == A.SCENES_AT and r16(command) & 0x02FF == 0x0214
    and V.scene_age - (V.scene_signal or -99) < 66 then
    if wait < 3 then M.w32(A.RUNNER + F.WAIT, 3) end
  elseif wait > 1 and wait < 0x10000 and V.scene_still > 3 then M.w32(A.RUNNER + F.WAIT, 1) end
  -- a fade: its last step comes next (low half: which one, high half: 0-40)
  local fade = M.r32(A.RUNNER + F.FADE)
  if fade & 0xFFFF ~= 0 and fade >> 16 < 0x40 then M.w32(A.RUNNER + F.FADE, fade & 0xFFFF | 0x400000) end
  if command >> 24 ~= A.SCENES_AT then return end
  local now = r16(command)
  local clock = M.r32(A.RUNNER + F.CLOCK)
  for _, c in ipairs(V.SCENE_CLOCK[now] or {}) do
    if clock >= c[1] and clock < c[2] then M.w32(A.RUNNER + F.CLOCK, c[2]); break end
  end
  local banner = M.rp(A.RUNNER + F.BANNER)
  local area = banner >> 24
  local object = (area == 2 or area == 3 or area == 0x142) and M.r8(banner + O.ID) or 0
  -- the object's next fields are 4 bytes later on DS, 12 on Steam
  if A.SCENES_AT == 2 then banner = banner + 4 elseif A.WSLOTS then banner = banner + 12 end
  if (object == 14 or object == 3) and M.r8(banner + 0x0C) == 1 then
    local count = M.r8(banner + 0x12)
    if object == 14 then
      local last = V.BANNER[M.r8(banner + 0x10)]
      last = last and last[M.r8(banner + 0x0E)]
      if last and count ~= last then M.w8(banner + 0x12, last) end
    elseif count < 0x9E then M.w8(banner + 0x12, 0x9E) end
  end
  if now ~= 0x0217 then return end   -- it waits for a message
  local kind = M.r8(box + F.KIND)
  if kind ~= 1 and kind ~= 2 then return end
  local text = M.rp(box + F.PAGE)
  if text >> 24 ~= A.SCENES_AT then return end
  if V.asked_at ~= text then                       -- look for a question once per page
    V.asked_at, V.asks, V.text_end = text, true, 0
    for i = 0, 4000 do
      local c = M.r8(text + i)
      if c == 0xF6 then break elseif c == 0xFF then V.asks, V.text_end = false, text + i break end
    end
  end
  if V.asks then return end
  local step, n = M.r8(box + F.STEP), r16(box + F.COUNT)
  -- The next page is skipped if it belongs to this message. Ciel's question whether to save is another message,
  -- which the game already puts there while this one still closes: it must stay.
  local more = M.rp(box + F.NEXT)
  if more > text and more <= V.text_end then M.w32(box + F.NEXT, 0); if A.WSLOTS then M.w32(box + F.NEXT + 4, 0) end end
  if step == 1 and n < 0x38 then M.w8(box + F.COUNT, 0x38)
  elseif step == 3 or step == 4 then M.w8(box + F.STEP, 5)
  elseif step == 6 and n > 4 then M.w8(box + F.COUNT, 4) end
end

-- The result page: the seven items stay as the game counted them. Total, average and rank are real values, so the
-- average and the rank get into the save; the Z and the code name are only drawn over the game's.
V.LETTERS = {  -- own drawings, 8 rows; the left pixel is the highest bit
  Z  = { 0, 0x7E, 0x06, 0x0C, 0x30, 0x60, 0x7E, 0 }, MA = { 0, 0x7E, 0x06, 0x6C, 0x38, 0x18, 0x0C, 0 },
  K  = { 0, 0x66, 0x6C, 0x78, 0x78, 0x6C, 0x66, 0 }, I  = { 0, 0x7E, 0x18, 0x18, 0x18, 0x18, 0x7E, 0 },
  J  = { 0, 0x1E, 0x0C, 0x0C, 0x0C, 0x6C, 0x38, 0 }, N  = { 0, 0x66, 0x76, 0x7E, 0x6E, 0x66, 0x66, 0 },
  R  = { 0, 0x7C, 0x66, 0x66, 0x7C, 0x6C, 0x66, 0 }, M  = { 0, 0x42, 0x66, 0x7E, 0x5A, 0x42, 0x42, 0 },
  O  = { 0, 0x3C, 0x66, 0x66, 0x66, 0x66, 0x3C, 0 },
}
V.LETTER_TILES = { 0x1D3, 0x1D4, 0x1D5, 0x1D6, 0x1D7, 0x1D8, 0x1DB, 0x1DC }   -- empty on the result page, J and US
function V.letter(at, rows, colors, outline, rest)   -- video memory takes no single bytes: whole rows of 8 pixels
  local function on(x, y) return x >= 0 and x < 8 and rows[y] and rows[y] >> (7 - x) & 1 == 1 end
  for y = 1, 8 do
    local v = 0
    for x = 0, 7 do
      local c = rest
      if on(x, y) then c = colors[y]
      else
        for i = -1, 1 do for j = -1, 1 do if on(x + i, y + j) then c = outline end end end
      end
      v = v | c << 4 * x
    end
    M.w32(at + 4 * (y - 1), v)
  end
end
function V.cell(x, y, v)                             -- one square of the screen: read it, or set it to v
  local at = A.RESULT.MAP + (y * 32 + x) * 2
  local both, shift = M.r32(at & ~3), (at & 2) * 8
  if v then M.w32(at & ~3, both & ~(0xFFFF << shift) | v << shift) end
  return both >> shift & 0xFFFF
end
function V.result_step()
  local R = A.RESULT
  if not R or not SETTINGS.RESULT_Z then return end
  if M.r32(A.GMODE) == 0x10201 then                  -- the pause menu: its S becomes a Z, each time it opens
    local top, low = R.PICTURES + 0xCA * 32 + 20, R.PICTURES + 0xEA * 32
    if V.cell(12, 2) & 0x3FF == 0xCA and V.cell(12, 3) & 0x3FF == 0xEA and M.r32(top) == 0x13BDDB31 and M.r32(low + 4) == 0x1ADFD312 then
      for i, v in ipairs({ 0x1FFFFFF1, 0x1FFFFFF1, 0x1FFD1111, 0x11DFD111, 0x111DFD11, 0x1111DFF1, 0x1FFFFFF1, 0x1FFFFFF1 }) do
        M.w32(i < 4 and top + 4 * (i - 1) or low + 4 * (i - 4), v)
      end
    end
    return
  end
  local step = M.r8(R.PAGE)
  if step < 1 or step > 7 or M.r32(A.GMODE) ~= GMODE_PLAY or M.r32(R.SCORE) ~= R.RECORD then return end
  local sum = 100 * M.r8(R.RECORD + 0x14)
  if sum == 0 then return end
  if M.r8(R.SCORE + 5) ~= 100 then M.w8(R.SCORE + 5, 100) end
  if r16(R.RECORD + 0x0C) ~= sum then M.w8(R.RECORD + 0x0C, sum & 0xFF); M.w8(R.RECORD + 0x0D, sum >> 8) end
  if M.r8(R.RECORD + 1) ~= 6 then M.w8(R.RECORD + 1, 6) end
  if step < 2 or step > 5 then return end
  local level, name = V.cell(17, 13) == 0x6100, V.cell(17, 14) >> 12 == 0xF    -- the game has just drawn them
  if not level and not name then return end
  local tiles, n = {}, 0
  local function tile(c)
    if type(c) == "number" then return 0x6000 | c end
    if not tiles[c] then
      n = n + 1
      tiles[c] = V.LETTER_TILES[n]
      V.letter(R.PICTURES + tiles[c] * 32, V.LETTERS[c], { 0, 6, 7, 8, 8, 7, 6, 0 }, 9, 1)
    end
    return 0x6000 | tiles[c]
  end
  local z = tile("Z")                                -- first, so that it has the same place both times
  if level then V.cell(17, 13, z) end
  if name then
    for y = 14, 15 do
      local line = R.NAME[y - 13]
      local from = y == 14 and 17 or 28 - #line      -- the second line ends at the right edge
      for x = 17, 27 do V.cell(x, y, line[x - from + 1] and tile(line[x - from + 1]) or 0x501A) end
    end
  end
end

local function frame()
  if M.release then M.release() end     -- last frame's copy
  if not find_game() then return outputs_step(false) end
  if A.BLOCKS then M.fetch(A.BLOCKS) end
  local scene = read_scene()
  if scene ~= "jump" then S.scene = scene end
  if scene == "jump" then was_play = false end   -- next play frame re-applies at once
  tick = tick + 1
  V.rows_step()
  if SETTINGS.RANDOMIZE then randomizer_step(scene) end
  extras_step(scene)
  if SETTINGS.DAMAGE_NUMBERS then V.numbers_step() end
  V.fast_scene()
  V.result_step()
  if SETTINGS.OPEN_CARD_DOOR then V.open_card_door() end
  outputs_step(false)
  Log.step(scene)
end

local function stop()
  pcall(V.numbers_end)
  pcall(V.finish)
  Log.add("script stopped")
  Log.flush(true)
  if SETTINGS.STREAM_FILE ~= "" then write_file(SETTINGS.STREAM_FILE, stream_text(false)) end
end

local function start()
  if Log.on then Log.open() end
  Log.add("==== Z4DD %s, %s, %s", BUILD, os.date("%Y-%m-%d"), Z4DD_DLL and "dll" or host)
  if SETTINGS.RANDOMIZE then
    S.rolls, S.remaining, pending = 0, PERIOD_F, true
    roll()
    log(string.format("ON (%s): %s / %s, %g s", host, S.pair[1].name, S.pair[2].name, SETTINGS.PERIOD))
  else
    log("weapon randomizer OFF, extras only (" .. host .. ")")
  end
  outputs_step(true)
end

local function safe_frame()
  local ok, err = pcall(frame)
  if not ok then S.error = S.error or tostring(err) end
  if not ok and not warned.frame then warned.frame = true; log("error: " .. tostring(err)) end
  Log.flush(not ok and not warned.flushed)
  if not ok then warned.flushed = true end
  return ok
end

-- Cheat Engine has no frame event: look at the game's clock all the time, and run a frame when it
-- moved. It stands still in scenes, where the scene's own clock moves each frame.
-- Clocks that stand still for 0.1 s are a frame too (pause, title...).
-- The game does a frame's work in the first 0.1 ms after its clock moves, then waits for the next
-- one: 1 ms later nothing is written under its hands.
-- Windows rounds sleep(1) up to 16 ms, a whole frame, unless a program asks for its 1 ms timer.
local function fine_timer(on)
  local f = getAddressSafe(on and "winmm.timeBeginPeriod" or "winmm.timeEndPeriod", true)
  if f then executeCodeLocalEx(f, 1) end
end

local function start_ce()
  local rec = getAddressList().getMemoryRecordByID(1)
  local OFF = "Rockman Zero 4 Double Draw: tick the box to start"
  local on = nil                    -- a new table for each time the box is ticked
  local function loop(thread)
    thread.Priority = "tpHigher"
    local due, me, last_scene = 0, on, nil
    local function scene_clock()    -- nil: no scene runs
      local flags = GAMES[ce_code] and readBytes(STEAM.RUNNER + 2, 1)
      return flags and flags & 1 == 1 and readInteger(STEAM.RUNNER + STEAM.SCENE_O.CLOCK) or nil
    end
    while on and on == me and not thread.Terminated do
      local igt = GAMES[ce_code] and readInteger(STEAM.IGT)
      local now, scene = getTickCount(), scene_clock()
      if igt and igt ~= last_igt or scene and scene ~= last_scene or now >= due then
        sleep(1)
        last_scene = scene_clock()
        safe_frame()
        due = now + 100
      end
      sleep(1)
    end
  end
  local view = createTimer(nil, false)
  view.Interval = 250
  local code_due = 0
  view.OnTimer = function()
    if getTickCount() >= code_due then
      code_due = getTickCount() + 1000
      find_steam()
    end
    local text = ce_note
    if A == STEAM and last_igt and S.pair and not warned.frame then
      text = string.format("%s / %s  %d s%s", S.pair[1].name, S.pair[2].name, (S.remaining + 59) // 60,
        S.running and "" or " (paused)")
    end
    rec.Description = "Double Draw ON: " .. text
  end
  rec.OnActivate = function(_, before)
    if before then return true end
    DIR = script_dir()
    code_due, warned, last_key = 0, {}, nil
    find_steam()
    start()
    fine_timer(true)
    on = {}
    createThread(loop)
    view.Enabled = true
    return true
  end
  rec.OnDeactivate = function(_, before)
    if before then return true end
    on = nil
    view.Enabled = false
    fine_timer(false)
    pcall(restore_colors)
    steam_color = nil
    stop()
    rec.Description = OFF
    return true
  end
  rec.Description = OFF
end

math.randomseed(os.time(), math.floor(os.clock() * 1e6))
if host == "ce" then
  start_ce()
else
  start()
  if host == "bizhawk" then
    event.onframeend(safe_frame, "z4dd_frame")
    event.onexit(stop, "z4dd_exit")
  else
    callbacks:add("frame", safe_frame)
    callbacks:add("shutdown", stop)
  end
end

-- For the console and the offline tests.
Z4DD = { state = S, settings = SETTINGS, pool = POOL, frame = frame, flush = Log.flush, stop = stop,
         numbers = V.numbers, roll = roll, roll_pair = roll_pair, traits = TRAITS, normal = NORMAL,
         trait_choices = trait_choices, trait_odds = trait_odds, draw_traits = draw_traits, shown_power = shown_power, stream_text = stream_text, dir = DIR }
