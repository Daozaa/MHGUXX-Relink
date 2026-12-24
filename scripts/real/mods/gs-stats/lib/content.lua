-- Runtime Mods P4 content/equipment helper (Lua): local hunter record, equipment lookup, and a "mod weapon" that the
-- game recognises through game.equip.lookup (new piece ID, cloned from a base weapon of the hunter's own class) and
-- can be equipped by patching the local player's weapon piece id (managed patch: restored when the mod is removed).
--
-- Load from a mod:  local content = assert(load(rm.asset_read('lib/content.lua')))()
-- Requires the mod to bundle lib/content.lua (copy sdk/runtime-mod/lib/content.lua into the mod dir).
-- Threading: local_player()/lookup()/register_weapon() hooks run on the game thread (hooks); weapon_equip() writes guest
-- memory + adds a data patch, so call it from a game-thread hook/UI callback, or set a flag handled in game.update.
local M = {}

M.ADDR = {
    PLAYERS = 0x1a85b58,     -- sPlayer * (mgr of the 4 player slots at +0x1c)
    GAMECONTROL = 0x1a8ca48, -- game control; +0x30 local player's slot
    GOT_OFF = 0x46ee4c,      -- offset into the GOT used by f_46ec84/equipcheck
    GOT = 0x46ece8,          -- + GOT_OFF -> slot holding &manager; manager = [that]
    REC_BASE = 0x5dc,        -- sPlayer + REC_BASE + REC_STRIDE*slot: hunter record (0x560 bytes)
    REC_STRIDE = 0x560,
    REC_WEAPON = 0x18,       -- weapon piece in the record: +4 u16 kind (7..21), +6 u16 id, +8 u16 look
    REC_CLASS = 0x4d4,       -- u8 weapon class (0..13, 15 Palico)
    REC_STYLE = 0x4d9,       -- u8 hunting style
    PL_INFO = 0x13c4,        -- player -> equipment record pointer (falls back to sPlayer + REC_BASE + stride*slot)
    KINDS = { [7] = true, [8] = true, [9] = true, [10] = true, [11] = true, [12] = true, [13] = true,
              [14] = true, [15] = true, [16] = true, [17] = true, [18] = true, [19] = true, [20] = true, [21] = true },
    LOOKUP = 0x33c208,       -- game.equip.lookup(manager, kind, id) -> piece data or 0
}

local function r32(a)
    local v = rm.guest_read_u32(a)
    if v == nil then return nil end
    return v
end
local function r16(a)
    local b = rm.guest_read_bytes(a, 2)
    if not b or #b < 2 then return nil end
    return b:byte(1) + b:byte(2) * 256
end
local function r8(a)
    local b = rm.guest_read_bytes(a, 1)
    if not b or #b < 1 then return nil end
    return b:byte(1)
end
local function w16(a, v)
    v = math.floor(v) % 65536
    return rm.guest_write_bytes(a, string.char(v % 256, math.floor(v / 256) % 256))
end
M.read_u32, M.read_u16, M.read_u8, M.write_u16 = r32, r16, r8, w16

-- The equipment manager pointer the game's own lookup uses (GOT slot: GOT + LD32(GOT_OFF) -> &manager -> manager).
function M.manager()
    local off = r32(M.ADDR.GOT_OFF)
    if not off or off == 0 then return nil, "equipment manager GOT offset unreadable" end
    local got = r32(M.ADDR.GOT + off)
    if not got or got == 0 then return nil, "equipment manager GOT slot unreadable" end
    local mgr = r32(got)
    if not mgr or mgr == 0 then return nil, "equipment manager not ready" end
    return mgr
end

-- The local hunter's record and weapon piece, or nil + reason (e.g. title screen / Prowler).
function M.local_player()
    local sp = r32(M.ADDR.PLAYERS)
    local gc = r32(M.ADDR.GAMECONTROL)
    if not sp or sp == 0 then return nil, "sPlayer manager not ready (title screen?)" end
    if not gc or gc == 0 then return nil, "game control not ready" end
    local slot = r32(gc + 0x30)
    if not slot or slot < 0 or slot >= 4 then return nil, "local player slot not ready" end
    local pl = r32(sp + 0x1c + 4 * slot)
    if not pl or pl == 0 then return nil, "local player not loaded" end
    local rec = r32(pl + M.ADDR.PL_INFO)
    if not rec or rec == 0 then rec = sp + M.ADDR.REC_BASE + M.ADDR.REC_STRIDE * slot end
    local piece = rec + M.ADDR.REC_WEAPON
    local raw = r16(piece + 4)
    return {
        manager = sp, slot = slot, player = pl, record = rec, piece = piece,
        -- piece+4 u16 = (weapon upgrade level << 5) | kind (kind 7..21): 0x004e => kind 14, level 2 (UI "LV 3").
        kind = raw and (raw % 32) or nil,
        level = raw and math.floor(raw / 32) or nil,  -- 0-based: UI LV = level + 1
        piece_raw = raw,
        id = r16(piece + 6), look = r16(piece + 8),
        class = r8(rec + M.ADDR.REC_CLASS), style = r8(rec + M.ADDR.REC_STYLE),
    }
end

-- Weapon upgrade level (0-based) stored in piece+4 u16 high bits; UI shows level+1 and attack/defense/name depend on it
-- (real game: level 0/1/2/3 -> UI LV1/2/3/4, attack 310/320/330/310, name method vtable+0xbc receives r1=level).
function M.weapon_level(piece)
    local raw = r16(piece + 4) or 0
    return math.floor(raw / 32)
end

-- ----------------------------------------------------------------------------- weapon tables (M4)
-- GU 1.4 stores weapons in two raw tables reachable from the equipment manager (sEquipData at main+0x1856B18):
--   slot 20+s: rWeaponXXBaseData rows (stride 40; row+0 vtable, +4 index, +8 model_id, +0xa srqr_no, +0xc snd_material,
--              +0xd max_level_index, +0xe max_lv_for_limit, +0xf rarity, +0x10 price, +0x14 price_change_lv,
--              +0x15 element, +0x18 sort_id, +0x1a named, +0x1b special_skill, +0x1c derive_lv[5], +0x21 derive_id[5],
--              +0x26 u16 level-start row index);
--   slot 34+s: rWeaponXXLevelData rows (stride 20 melee/GL/HH/IG/LS, 24 DB/SA/CB, 36 Bow, 104 Bowgun; row+4 row index,
--              +8 mNo = base row index, +9 level (1-based), +0xa kire_type, +0xb kire_level, +0xc attack i16,
--              +0xe defense u8, +0xf affinity i8, +0x10 element_value i16, +0x12 slots (offset varies by variant).
-- s = class compact slot: class 0..14 skipping unused class 5 (class 7 = LS -> s=6 -> slots 26/40 in the real game).
-- Real game check (2026-12-24): entry 0x67 = base row rows+0x67*40; base+0x26=0x30b=779; level rows 779..781 are
-- level 1/2/3 with attack 310/320/330, defense 60, affinity 0, slots 3 -> UI LV3 攻击力 330 / 防御 +60.
M.ADDR.EQUIP_DATA = 0x1a56b18
M.WEAPON_BASE_SLOT = 20
M.WEAPON_LEVEL_SLOT = 34
M.WEAPON_MSG_SLOT = 48
M.WEAPON_BASE_STRIDE = 40
-- level row stride by class 0..14 (class 5 unused)
local LEVEL_STRIDE = {20, 20, 20, 20, 104, 0, 104, 20, 24, 20, 36, 24, 20, 20, 24}
local function fdec_u32(a)
    local u = r32(a) or 0
    local sign = 1
    if u >= 2147483648 then sign = -1; u = u - 2147483648 end
    local e = math.floor(u / 8388608); local m = u - e * 8388608
    if e == 0 then if m == 0 then return 0.0 end; return sign * (m / 8388608) * (2 ^ -126) end
    if e == 255 then return 0.0 end
    return sign * (1 + m / 8388608) * (2 ^ (e - 127))
end

function M.weapon_stats(kind, id, level)
    local mgr, err = M.manager()
    if not mgr then return nil, err or "equipment manager not ready" end
    kind = math.floor(kind or 0); id = math.floor(id or 0); level = math.floor(level or 0)
    local class = kind - 7
    if class < 0 or class > 14 or class == 5 then return nil, "weapon kind must be 7..21 except 12 (unused class 5)" end
    local s = class > 4 and class - 1 or class
    local base_obj = r32(mgr + (M.WEAPON_BASE_SLOT + s) * 4)
    local lvl_obj = r32(mgr + (M.WEAPON_LEVEL_SLOT + s) * 4)
    if not base_obj or base_obj == 0 or not lvl_obj or lvl_obj == 0 then return nil, "weapon tables not loaded" end
    local bcount, brows = r32(base_obj + 100), r32(base_obj + 108)
    local lcount, lrows = r32(lvl_obj + 100), r32(lvl_obj + 108)
    if not bcount or not brows or not lcount or not lrows or id >= bcount then return nil, "weapon id out of range" end
    local base = brows + id * M.WEAPON_BASE_STRIDE
    local stride = LEVEL_STRIDE[class + 1]
    if not stride or stride == 0 then return nil, "unknown level row stride" end
    local lstart = r16(base + 0x26) or 0
    -- enumerate levels: rows from lstart while mNo == id and level increments
    local levels = 0
    for i = 0, 63 do
        local idx = lstart + i
        if idx >= lcount then break end
        local r = lrows + idx * stride
        if (r8(r + 8) or 0) ~= id or (r8(r + 9) or 0) ~= i + 1 then break end
        levels = i + 1
    end
    if levels == 0 then return nil, "no level rows for weapon" end
    if level < 0 then level = 0 end
    if level >= levels then level = levels - 1 end
    local r = lrows + (lstart + level) * stride
    local out = {
        kind = kind, id = id, class = class, level = level, ui_level = level + 1, max_level = levels,
        level_start = lstart,
        model_id = r16(base + 8) or 0, srqr_no = r16(base + 10) or 0, snd_material = r8(base + 12) or 0,
        max_level_index = r8(base + 13) or 0, max_lv_for_limit = r8(base + 14) or 0,
        rarity = r8(base + 15) or 0, price = r32(base + 16) or 0, price_change_lv = r8(base + 20) or 0,
        level_row = r,
    }
    local elem_off, color_off, sort_off, named_off, special_off, dlen_off, did_off
    if class == 4 or class == 6 then  -- bowgun base layout
        color_off, sort_off, named_off, special_off, dlen_off, did_off = 21, 22, 24, 25, 26, 31
        out.element = 0
    elseif class == 8 or class == 9 or class == 11 or class == 13 or class == 14 then  -- extra channel byte
        elem_off, color_off, sort_off, named_off, special_off, dlen_off, did_off = 21, 23, 24, 26, 27, 28, 33
        out.element = r8(base + 21) or 0
        out.element2 = r8(base + 22) or 0
    else  -- standard melee/bow
        elem_off, color_off, sort_off, named_off, special_off, dlen_off, did_off = 21, 22, 24, 26, 27, 28, 33
        out.element = r8(base + 21) or 0
    end
    out.color_index = r8(base + color_off) or 0
    out.sort_id = r16(base + sort_off) or 0
    out.named = r8(base + named_off) or 0
    out.special_skill = r8(base + special_off) or 0
    out.derive_lv = {}
    out.derive_id = {}
    for i = 0, 4 do
        out.derive_lv[#out.derive_lv + 1] = r8(base + dlen_off + i) or 0
        out.derive_id[#out.derive_id + 1] = r8(base + did_off + i) or 0
    end
    local function s16v(a)
        local v = r16(a) or 0
        if v >= 32768 then v = v - 65536 end
        return v
    end
    local function s8v(a)
        local v = r8(a) or 0
        if v >= 128 then v = v - 256 end
        return v
    end
    if class == 10 then  -- Bow: attack +0xa, defense +0xc, affinity +0xd, element +0xe, slots +0x10, arc +0x11, charge +0x12
        out.attack = s16v(r + 10); out.defense = r8(r + 12) or 0; out.affinity = s8v(r + 13)
        out.element_value = s16v(r + 14); out.slots = r8(r + 16) or 0
        out.arc_shot = r8(r + 17) or 0; out.charge_levels = r8(r + 18) or 0
        out.charge_shots = {}; for i = 0, 3 do out.charge_shots[#out.charge_shots + 1] = r8(r + 19 + i) or 0 end
        out.coatings = {}; for i = 0, 11 do out.coatings[#out.coatings + 1] = r8(r + 23 + i) or 0 end
    elseif class == 4 or class == 6 then  -- Bowgun
        out.attack = s16v(r + 10); out.defense = r8(r + 12) or 0; out.affinity = s8v(r + 13)
        out.slots = r8(r + 14) or 0; out.deviation = r8(r + 15) or 0; out.reload_speed = r8(r + 16) or 0; out.recoil = r8(r + 17) or 0
        out.special_shots = {}; for i = 0, 4 do out.special_shots[#out.special_shots + 1] = r8(r + 18 + i) or 0 end
        out.unique_shell = {}; for i = 0, 4 do out.unique_shell[#out.unique_shell + 1] = r8(r + 23 + i) or 0 end
        out.unique_have_shell_count = {}; for i = 0, 4 do out.unique_have_shell_count[#out.unique_have_shell_count + 1] = r8(r + 28 + i) or 0 end
        out.unique_shell_count = {}; for i = 0, 4 do out.unique_shell_count[#out.unique_shell_count + 1] = r8(r + 33 + i) or 0 end
        out.load_shell_count = {}; for i = 0, 32 do out.load_shell_count[#out.load_shell_count + 1] = r8(r + 38 + i) or 0 end
        out.load_enable_shell = {}; for i = 0, 32 do out.load_enable_shell[#out.load_enable_shell + 1] = r8(r + 71 + i) or 0 end
    else  -- melee / GL / HH / DB / SA / CB / IG: attack +0xc, defense +0xe, affinity +0xf, element +0x10
        out.kire_type = r8(r + 10) or 0; out.kire_level = r8(r + 11) or 0
        out.attack = s16v(r + 12); out.defense = r8(r + 14) or 0; out.affinity = s8v(r + 15)
        out.element_value = s16v(r + 16)
        if class == 8 or class == 11 or class == 14 then  -- Dual24: +0x12 i16 extra, +0x14 slots
            out.element_value2 = s16v(r + 18); out.slots = r8(r + 20) or 0
        elseif class == 9 or class == 12 then  -- GL / HH: +0x12 extra u8, +0x13 slots
            out.element_value2 = r8(r + 18) or 0; out.slots = r8(r + 19) or 0
        else  -- standard melee: +0x12 slots
            out.slots = r8(r + 18) or 0
        end
    end
    return out
end

-- Convenience: stats for the local hunter's equipped weapon (uses kind/level from local_player(), id from piece).
function M.local_weapon_stats()
    local p = M.local_player(); if not p then return nil, "local player not available" end
    if not p.kind then return nil, "no hunter weapon" end
    return M.weapon_stats(p.kind, p.id, p.level or 0)
end

-- game.equip.lookup(manager, kind, id) from inside a game-thread hook/event/action; returns the data pointer or nil.
function M.lookup(kind, id)
    local mgr, err = M.manager()
    if not mgr then return nil, err end
    local ptr, e = rm.guest_call(M.ADDR.LOOKUP, mgr, kind, id)
    if ptr == nil then return nil, e or "guest_call failed" end
    if ptr == 0 then return nil, "piece not found by this game's data" end
    return ptr
end

local function write_patch(data, p)
    local off = p.offset or p[1]
    if not off then return nil, "patch needs offset" end
    if p.u32 ~= nil then
        local v = math.floor(p.u32) % 0x100000000
        return rm.guest_write_bytes(data + off, string.char(v % 256, math.floor(v / 256) % 256,
            math.floor(v / 65536) % 256, math.floor(v / 16777216) % 256))
    elseif p.u16 ~= nil then
        return rm.guest_write_bytes(data + off, string.char(p.u16 % 256, math.floor(p.u16 / 256) % 256))
    elseif p.u8 ~= nil then
        return rm.guest_write_bytes(data + off, string.char(p.u8 % 256))
    elseif p.bytes then
        return rm.guest_write_bytes(data + off, p.bytes)
    end
    return nil, "patch needs u32/u16/u8/bytes"
end

-- ---- custom weapon stats: clone/extend rWeaponXXLevelData and point the cloned base row at new level rows ----
local function pack_u32(v)
    local x = math.floor(v) % 0x100000000
    return string.char(x % 256, math.floor(x / 256) % 256, math.floor(x / 65536) % 256, math.floor(x / 16777216) % 256)
end
local function pack_u16(v)
    local x = math.floor(v) % 65536
    return string.char(x % 256, math.floor(x / 256) % 256)
end
local function read_chunks(addr, len)
    local parts = {}
    local off = 0
    while off < len do
        local k = math.min(4096, len - off)
        local b = rm.guest_read_bytes(addr + off, k)
        if not b then return nil end
        parts[#parts + 1] = b
        off = off + k
    end
    return table.concat(parts)
end
local function write_chunks(addr, data)
    local off = 0
    while off < #data do
        local k = math.min(4096, #data - off)
        local ok, e = rm.guest_write_bytes(addr + off, data:sub(off + 1, off + k))
        if not ok then return nil, e end
        off = off + k
    end
    return true
end
local function s16_at(a) local v = r16(a) or 0; if v >= 32768 then v = v - 65536 end; return v end
local function s8_at(a) local v = r8(a) or 0; if v >= 128 then v = v - 256 end; return v end
local function clamp_level_class(class) return class >= 0 and class <= 14 and class ~= 5 end
local function level_slot_for(class) local s = class > 4 and class - 1 or class; return M.WEAPON_LEVEL_SLOT + s end
local function base_slot_for(class) local s = class > 4 and class - 1 or class; return M.WEAPON_BASE_SLOT + s end
local LEVEL_STRIDE_M = {20, 20, 20, 20, 104, 0, 104, 20, 24, 20, 36, 24, 20, 20, 24}

-- Fill one level row from `spec` (defaults inherited from base_level_row when given) for the class layout.
local function write_level_row(r, class, spec, s, base_r)
    spec = spec or {}
    local function pick(key, def) if spec[key] ~= nil then return spec[key] end; return def end
    local function def_s16(off) return base_r and base_r ~= 0 and s16_at(base_r + off) or 0 end
    local function def_u8(off) return base_r and base_r ~= 0 and (r8(base_r + off) or 0) or 0 end
    local function def_s8(off) return base_r and base_r ~= 0 and s8_at(base_r + off) or 0 end
    local function put_u32(a, v) return rm.guest_write_bytes(a, pack_u32(v)) end
    local function put_u16(a, v) return rm.guest_write_bytes(a, pack_u16(v)) end
    local function put_u8(a, v) return rm.guest_write_bytes(a, string.char(math.floor(v) % 256)) end
    -- Level rows are objects too: +0 is their vtable (real game: 0x01939d54). Keep it or vt+0xd8's returned row
    -- crashes when the game calls its virtual methods.
    local vtable = base_r and base_r ~= 0 and r32(base_r) or 0
    put_u32(r, vtable); put_u32(r + 4, spec.row_index or 0); put_u8(r + 8, spec.mno or 0); put_u8(r + 9, spec.level or 1)
    if class == 10 then  -- Bow
        put_u16(r + 10, pick('attack', def_s16(10))); put_u8(r + 12, pick('defense', def_u8(12)))
        put_u8(r + 13, pick('affinity', def_s8(13)) % 256); put_u16(r + 14, pick('element_value', def_s16(14)))
        put_u8(r + 16, pick('slots', def_u8(16))); put_u8(r + 17, pick('arc_shot', def_u8(17)))
        put_u8(r + 18, pick('charge_levels', def_u8(18)))
        for i = 0, 3 do put_u8(r + 19 + i, pick('charge_shots', {})[i + 1] or def_u8(19 + i)) end
        for i = 0, 11 do put_u8(r + 23 + i, pick('coatings', {})[i + 1] or def_u8(23 + i)) end
    elseif class == 4 or class == 6 then  -- Bowgun
        put_u16(r + 10, pick('attack', def_s16(10))); put_u8(r + 12, pick('defense', def_u8(12)))
        put_u8(r + 13, pick('affinity', def_s8(13)) % 256); put_u8(r + 14, pick('slots', def_u8(14)))
        put_u8(r + 15, pick('deviation', def_u8(15))); put_u8(r + 16, pick('reload_speed', def_u8(16))); put_u8(r + 17, pick('recoil', def_u8(17)))
        for i = 0, 4 do put_u8(r + 18 + i, pick('special_shots', {})[i + 1] or def_u8(18 + i)) end
        for i = 0, 4 do put_u8(r + 23 + i, pick('unique_shell', {})[i + 1] or def_u8(23 + i)) end
        for i = 0, 4 do put_u8(r + 28 + i, pick('unique_have_shell_count', {})[i + 1] or def_u8(28 + i)) end
        for i = 0, 4 do put_u8(r + 33 + i, pick('unique_shell_count', {})[i + 1] or def_u8(33 + i)) end
        for i = 0, 32 do put_u8(r + 38 + i, pick('load_shell_count', {})[i + 1] or def_u8(38 + i)) end
        for i = 0, 32 do put_u8(r + 71 + i, pick('load_enable_shell', {})[i + 1] or def_u8(71 + i)) end
    else  -- melee family
        put_u8(r + 10, pick('kire_type', def_u8(10))); put_u8(r + 11, pick('kire_level', def_u8(11)))
        put_u16(r + 12, pick('attack', def_s16(12))); put_u8(r + 14, pick('defense', def_u8(14)))
        put_u8(r + 15, pick('affinity', def_s8(15)) % 256); put_u16(r + 16, pick('element_value', def_s16(16)))
        if class == 8 or class == 11 or class == 14 then
            put_u16(r + 18, pick('element_value2', def_s16(18))); put_u8(r + 20, pick('slots', def_u8(20)))
        elseif class == 9 or class == 12 then
            put_u8(r + 18, pick('element_value2', def_u8(18))); put_u8(r + 19, pick('slots', def_u8(19)))
        else
            put_u8(r + 18, pick('slots', def_u8(18)))
        end
        -- trailing byte (real rows: 0x19 for some rows, 0 for others; keep the base row's value)
        local tail = spec.tail
        if tail == nil then tail = (base_r and base_r ~= 0 and (r8(base_r + 0x13) or 0)) or 0 end
        put_u8(r + 0x13, tail)
    end
    return true
end

-- Append n level rows to the class's level table and return the first new row index.
-- The original rows buffer is kept intact (never freed); our extended buffer is freed/restored on unregister.
local function extend_level_table(state, class, specs, mno, base_level_row_fn)
    local mgr = M.manager(); if not mgr then return nil, "equipment manager not ready" end
    local obj = r32(mgr + level_slot_for(class) * 4)
    if not obj or obj == 0 then return nil, "weapon level table not loaded" end
    local stride = LEVEL_STRIDE_M[class + 1]
    if not stride or stride == 0 then return nil, "unsupported weapon class" end
    local cur_count = r32(obj + 100) or 0
    local cur_rows = r32(obj + 108) or 0
    if cur_rows == 0 then return nil, "weapon level table rows missing" end
    local hdr = r32(cur_rows - 8)
    if hdr and hdr > 0 and hdr < 0x400 then stride = hdr end
    local n = #specs
    if n < 1 then n = 1; specs = {{}} end
    local total = cur_count + n
    if total > 65535 then return nil, "weapon level table would exceed 65535 rows" end
    local old = state.level_tables[class]
    if not old then
        old = { obj = obj, orig_rows = cur_rows, orig_count = cur_count }
        state.level_tables[class] = old
    end
    local blk = rm.guest_alloc(8 + total * stride)
    if not blk then return nil, "guest_alloc failed for weapon level table" end
    local hdr_bytes = pack_u32(stride) .. pack_u32(total)
    local ok, e = rm.guest_write_bytes(blk, hdr_bytes); if not ok then rm.guest_free(blk); return nil, e end
    local old_bytes = cur_count * stride
    if old_bytes > 0 then
        local data = read_chunks(cur_rows, old_bytes)
        if not data then rm.guest_free(blk); return nil, "read old level rows failed" end
        ok, e = write_chunks(blk + 8, data); if not ok then rm.guest_free(blk); return nil, e end
    end
    for i = 1, n do
        local r = blk + 8 + (cur_count + i - 1) * stride
        local spec = specs[i] or {}
        local base_r = base_level_row_fn and base_level_row_fn(i - 1) or nil
        local row_spec = {}
        for k, v in pairs(spec) do row_spec[k] = v end
        row_spec.row_index = cur_count + i - 1
        row_spec.level = i
        row_spec.mno = mno or 0
        local ok2, e2 = write_level_row(r, class, row_spec, stride, base_r)
        if not ok2 then rm.guest_free(blk); return nil, e2 end
    end
    rm.guest_write_u32(obj + 108, blk + 8)
    rm.guest_write_u32(obj + 100, total)
    -- free a previous extended buffer of ours (never the original table rows)
    if old.cur_hdr and old.cur_hdr ~= blk then rm.guest_free(old.cur_hdr) end
    old.cur_hdr = blk
    old.cur_rows = blk + 8
    old.cur_count = total
    return cur_count, n
end

-- Register a new weapon piece id recognised by game.equip.lookup for the hunter weapon kinds (7..21). The game's
-- lookup for (kind, new_id) is rewritten to the base id, then its result is cloned into guest memory, patched, and
-- returned as the new weapon's data. base_id defaults to 1 (the first weapon of the hunter's own class).
-- opts: { id=<new piece id, 1..0xffff, e.g. 0x7f01>, base_id=1, base_kind=nil (any hunter class), name=, size=0x200,
--         model_id=<existing weapon model id for entry+0x08>, patches={{offset=0x10,u32=0x...}, ...},
--         base_ptr=nil, kind=7..21 (restrict to one class), on_base_error=fn }
function M.register_weapon(opts)
    opts = opts or {}
    local id = math.floor(opts.id or 0)
    if id < 1 or id > 0xffff then return nil, "register_weapon: id must be 1..65535 (0xffff)" end
    if id == (opts.base_id or 1) then return nil, "register_weapon: id must differ from base_id" end
    local layout = opts.layout or "auto"  -- "auto" | "direct" | "slot": what game.equip.lookup returns for this kind
    local slot_size = math.floor(opts.slot_size or 8)
    -- model_id (0..65535): an existing weapon model id for entry+0x08 (the game loads weapon\w##\swo<id>\ken<id>
    -- and saya<id>; verified on the real game: 171 -> 170 swaps the Long Sword model when the quest loads). It is
    -- applied before opts.patches, so a later patch to offset 8 wins.
    local patches = {}
    if opts.model_id then patches[#patches + 1] = {offset = 8, u16 = math.floor(opts.model_id)} end
    for _, p in ipairs(opts.patches or {}) do patches[#patches + 1] = p end
    local state = {
        id = id, base_id = math.floor(opts.base_id or 1), kind = opts.kind, name = opts.name or ("Mod weapon " .. id),
        size = math.floor(opts.size or 0x200), patches = patches, clones = {}, objects = {}, hooks = {},
        pending = {}, errors = 0, layout = layout, slot_size = slot_size,
        level_tables = {}, stats_specs = opts.levels or (opts.stats and {opts.stats}) or nil,
    }
    local function ours(kind, pid)
        if pid ~= id then return false end
        if opts.kind then return kind == opts.kind end
        return M.ADDR.KINDS[kind] == true
    end
    -- Some lookups return a pointer to an object slot whose first word is the object pointer (e.g. the Great Sword table
    -- [manager+0x38] + id*8): clone the slot + the object, patch the object, point the slot at the clone. Others return
    -- the data pointer itself: clone that directly. "auto" guesses from the first word (a plausible aligned pointer).
    local function slot_like(base, pid)
        -- Weapon data entries are C++ objects whose first word is a vtable pointer and whose +4 is the weapon id.
        -- If +4 matches the requested/base id, treat the lookup result as the object itself (direct), not a slot.
        local w0, w4 = r32(base), r32(base + 4)
        if w4 ~= nil and pid ~= nil and w4 == pid then return false end
        return w0 ~= nil and w0 ~= 0 and w0 ~= base and (w0 % 4) == 0 and w0 >= 0x100000 and w0 < 0x80000000
    end
    local function copy_block(dst, src, n, what)
        local off = 0
        while off < n do
            local k = math.min(256, n - off)
            local b, e = rm.guest_read_bytes(src + off, k)
            if not b then return nil, what .. " read failed at +" .. off .. ": " .. tostring(e) end
            local ok, we = rm.guest_write_bytes(dst + off, b)
            if not ok then return nil, what .. " write failed at +" .. off .. ": " .. tostring(we) end
            off = off + k
        end
        return true
    end
    local function clone(kind, base)
        if state.clones[kind] then return state.clones[kind] end
        if not base or base == 0 then return nil, "base weapon lookup returned 0" end
        local slot = (layout == "slot") or (layout == "auto" and slot_like(base, state.base_id))
        local obj = base
        if slot then
            local p = r32(base)
            if not p or p == 0 then return nil, "slot pointer at base is 0" end
            obj = p
        end
        local data = rm.guest_alloc(state.size)
        if not data then return nil, "guest_alloc failed" end
        local ok, err = copy_block(data, obj, state.size, "clone")
        if not ok then rm.guest_free(data); return nil, err end
        for i, p in ipairs(state.patches) do
            local pok, e = write_patch(data, p)
            if not pok then rm.guest_free(data); return nil, "patch " .. i .. ": " .. tostring(e) end
        end
        local ret = data
        if slot then
            local sl = rm.guest_alloc(state.slot_size)
            if not sl then rm.guest_free(data); return nil, "guest_alloc slot failed" end
            local sok, serr = copy_block(sl, base, state.slot_size, "slot clone")
            if not sok then rm.guest_free(data); rm.guest_free(sl); return nil, serr end
            local w = rm.guest_write_u32(sl, data)
            if w == nil then rm.guest_free(data); rm.guest_free(sl); return nil, "slot write failed" end
            state.objects[kind] = data
            ret = sl
        end
        -- Optional custom stats: append level rows to the class's level table and point the cloned base row at them
        -- (base row +0x26 = first level row index, +0x0d = max level index). Level row field layouts follow
        -- mhgu-mods' rWeaponXXLevelData writers (verified on the real game for the LS table).
        if state.stats_specs then
            local class = kind and (kind - 7) or -1
            if not clamp_level_class(class) then
                rm.log("error", "content: register_weapon: stats are not supported for weapon kind " .. tostring(kind))
            else
                local obj = slot and data or ret
                local mgr = M.manager()
                local lvl_obj = mgr and r32(mgr + level_slot_for(class) * 4) or 0
                local lrows = lvl_obj ~= 0 and (r32(lvl_obj + 108) or 0) or 0
                local stride = LEVEL_STRIDE_M[class + 1]
                local base_start = r16(obj + 0x26) or 0
                local base_max = (r8(obj + 0x0d) or 0) + 1
                local base_row_fn = nil
                if lrows ~= 0 then
                    base_row_fn = function(i)
                        local lv = i
                        if lv >= base_max then lv = base_max - 1 end
                        if lv < 0 then lv = 0 end
                        return lrows + (base_start + lv) * stride
                    end
                end
                local new_start, n = extend_level_table(state, class, state.stats_specs, state.base_id % 256, base_row_fn)
                if not new_start then
                    rm.log("error", "content: register_weapon: stats: " .. tostring(n))
                else
                    rm.guest_write_bytes(obj + 0x26, pack_u16(new_start))
                    rm.guest_write_bytes(obj + 0x0d, string.char((n - 1) % 256))
                    rm.log("info", "content: custom stats level rows at " .. tostring(new_start) .. " count " .. tostring(n) ..
                        " for kind " .. tostring(kind))
                end
            end
        end
        state.clones[kind] = ret
        -- Native display name: weapon entries are C++ objects; vtable +0xbc returns the display name string (the game
        -- calls it with r0 = entry). Override it after the original for our cloned object only. (+0xc0 is the
        -- description string; left to the base weapon unless a separate option is added.)
        if opts.name and not state.name_obj then
            local obj = slot and data or ret
            local vt = r32(obj)
            local nfn = vt and vt ~= 0 and r32(vt + 0xbc) or 0
            if nfn and nfn ~= 0 then
                local nptr = rm.guest_alloc(#opts.name + 1)
                if nptr then
                    rm.guest_write_bytes(nptr, opts.name .. "\0")
                    state.name_obj = obj
                    state.name_ptr = nptr
                    state.name_hook = rm.hook(nfn, rm.AFTER, 0, function(call)
                        if rm.call_arg(call, 0) == obj then rm.call_set_result(call, nptr) end
                    end)
                end
            end
        end
        rm.log("info", "content: cloned base weapon kind=" .. tostring(kind) .. " -> mod id " .. string.format("0x%x", id) ..
            " layout=" .. (slot and "slot" or "direct") .. " data=0x" .. string.format("%x", ret))
        return ret
    end
    state.arg_hook = rm.hook(M.ADDR.LOOKUP, rm.BEFORE, 100, function(call)
        local k = rm.call_arg(call, 1)
        local pid = rm.call_arg(call, 2)
        if ours(k, pid) then
            state.pending[call] = k
            rm.call_set_arg(call, 2, state.base_id)
        end
    end)
    if not state.arg_hook then return nil, "register_weapon: cannot hook game.equip.lookup (BEFORE)" end
    state.res_hook = rm.hook(M.ADDR.LOOKUP, rm.AFTER, 0, function(call)
        local k = state.pending[call]
        if not k then return end
        state.pending[call] = nil
        local base = rm.call_result(call)
        local data, err = clone(k, base)
        if data then
            rm.call_set_result(call, data)
        else
            state.errors = state.errors + 1
            if state.errors <= 3 then rm.log("error", "content: register_weapon: " .. tostring(err)) end
        end
    end)
    if not state.res_hook then rm.hook_remove(state.arg_hook); return nil, "register_weapon: cannot hook game.equip.lookup (AFTER)" end
    function state.unregister()
        if state.arg_hook then rm.hook_remove(state.arg_hook); state.arg_hook = nil end
        if state.res_hook then rm.hook_remove(state.res_hook); state.res_hook = nil end
        for _, lt in pairs(state.level_tables or {}) do
            if lt.cur_hdr then
                if (r32(lt.obj + 108) or 0) == lt.cur_rows then
                    rm.guest_write_u32(lt.obj + 108, lt.orig_rows)
                    rm.guest_write_u32(lt.obj + 100, lt.orig_count)
                end
                rm.guest_free(lt.cur_hdr)
                lt.cur_hdr = nil
            end
        end
        for k, p in pairs(state.clones) do
            rm.guest_free(p)
            state.clones[k] = nil
        end
        for k, p in pairs(state.objects) do
            rm.guest_free(p)
            state.objects[k] = nil
        end
    end
    function state.data(kind)
        return kind and state.clones[kind] or nil
    end
    return state
end

-- Equip the registered weapon on the local hunter by patching the weapon piece id (+6) with a managed 2-byte patch
-- (restored automatically when the mod unloads/shuts down). kind/look/class/style are untouched: the lookup hook maps
-- the new id to the hunter's own weapon class data. Call on the game thread.
function M.weapon_equip(reg, opts)
    if not reg or not reg.id then return nil, "weapon_equip: no registered weapon" end
    local p, err = M.local_player()
    if not p then return nil, err or "local player not available" end
    if not p.kind or not M.ADDR.KINDS[p.kind] then return nil, "local hunter has no hunter weapon (kind " .. tostring(p.kind) .. ")" end
    if reg.kind and p.kind ~= reg.kind then return nil, "weapon class mismatch (weapon kind " .. tostring(p.kind) .. " vs " .. tostring(reg.kind) .. ")" end
    local want_level = opts and opts.level and math.floor(opts.level)
    local change_id = p.id ~= reg.id
    local change_level = want_level and want_level >= 0 and want_level ~= p.level
    if not change_id and not change_level then return true, p end
    if reg.equip_patch then rm.patch_remove(reg.equip_patch); reg.equip_patch = nil end
    if reg.level_patch then rm.patch_remove(reg.level_patch); reg.level_patch = nil end
    if opts and opts.look and opts.look >= 0 then
        local lh = rm.patch_add(p.piece + 8, string.char(opts.look % 256, math.floor(opts.look / 256) % 256), "mod-weapon look " .. reg.name)
        if lh then reg.look_patch = lh end
    end
    if change_id then
        local h, e = rm.patch_add(p.piece + 6, string.char(reg.id % 256, math.floor(reg.id / 256) % 256), "mod-weapon id " .. reg.name)
        if not h then return nil, e or "patch_add failed" end
        reg.equip_patch = h
    end
    -- Weapon upgrade level is the high bits of piece+4 u16: (level << 5) | kind. UI LV = level+1; attack/defense/name
    -- shown by the game follow this level (real game: level 0/1/2/3 -> LV1/2/3/4, attack 310/320/330/310).
    if change_level then
        local raw = r16(p.piece + 4) or 0
        local kind = raw % 32
        local lvl = want_level % 32
        local nraw = lvl * 32 + kind
        local lh, le = rm.patch_add(p.piece + 4, string.char(nraw % 256, math.floor(nraw / 256) % 256), "mod-weapon level " .. reg.name)
        if not lh then return nil, le or "level patch_add failed" end
        reg.level_patch = lh
    end
    reg.equipped_piece = p.piece
    reg.old_id = p.id
    rm.log("info", "content: equipped " .. reg.name .. " (id 0x" .. string.format("%x", reg.id) .. ") on hunter kind " .. p.kind .. " base id " .. p.id)
    return true, p
end

function M.weapon_unequip(reg)
    if not reg then return false end
    if reg.equip_patch then rm.patch_remove(reg.equip_patch); reg.equip_patch = nil end
    if reg.look_patch then rm.patch_remove(reg.look_patch); reg.look_patch = nil end
    if reg.level_patch then rm.patch_remove(reg.level_patch); reg.level_patch = nil end
    reg.equipped_piece = nil
    return true
end

function M.weapon_equipped(reg)
    if not reg or not reg.id then return false end
    local p = M.local_player()
    return p ~= nil and p.id == reg.id
end

return M
