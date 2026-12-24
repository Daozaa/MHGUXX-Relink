local content = assert(load(rm.asset_read('lib/content.lua')))()
local reg, err = content.register_weapon{ id=0x7f01, base_id=1, kind=7, name='图标测试大剑', stats={attack=777, defense=88, affinity=25, slots=2, kire_type=135, kire_level=10} }
local frame, patched, hits = 0, false, 0
local function log(m) rm.log('info', 'icon-test10: ' .. m) end
local function u32(a) return rm.guest_read_u32(a) or 0 end
local function fdec(a)
  local u = u32(a)
  local s = 1; if u >= 2147483648 then s = -1; u = u - 2147483648 end
  local e = math.floor(u / 8388608); local m = u - e * 8388608
  if e == 0 or e == 255 then return 0.0 end
  return s * (1 + m / 8388608) * (2 ^ (e - 127))
end
local function fenc(v)
  local sign = 0; if v < 0 then sign = 2147483648; v = -v end
  if v == 0 then return 0 end
  local e = math.floor(math.log(v) / math.log(2)); local m = v / (2 ^ e) - 1
  return sign + (e + 127) * 8388608 + math.floor(m * 8388608 + 0.5)
end
log('register=' .. tostring(reg ~= nil) .. ' err=' .. tostring(err))
rm.hook('game.update', rm.AROUND, 0, function(call)
  rm.call_next(call); frame = frame + 1
  if patched or frame % 30 ~= 1 then return end
  local p = content.local_player(); if not p then return end
  patched = true
  -- equip the custom GS clone: kind=7 (GS) in low 5 bits of piece+4, id=0x7f01 at piece+6
  local raw = (p.level or 0) * 32 + 7
  rm.patch_add(p.piece + 4, string.char(raw % 256, math.floor(raw / 256) % 256), 'icon-test10 kind7')
  rm.patch_add(p.piece + 6, string.char(0x01, 0x7f), 'icon-test10 id 7f01')
  log(string.format('patched piece=0x%x -> GS kind7 id=0x7f01', p.piece))
end)
-- remap the GS icon cells (0,324..28,352) to the Long Sword icon cells (196,324..224,352)
rm.hook(0xc4fb58, rm.BEFORE, 0, function(call)
  local p = rm.call_arg(call, 1)
  local x0, y0, x1, y1 = fdec(p), fdec(p+4), fdec(p+8), fdec(p+12)
  if math.abs(x0) < 1 and math.abs(y0-324) < 1 and math.abs(x1-28) < 1 and math.abs(y1-352) < 1 then
    rm.guest_write_u32(p, fenc(196.0)); rm.guest_write_u32(p+4, fenc(324.0)); rm.guest_write_u32(p+8, fenc(224.0)); rm.guest_write_u32(p+12, fenc(352.0))
    hits = hits + 1
    if hits <= 5 then log(string.format('remap GS icon -> LS icon on el=0x%x hits=%d', rm.call_arg(call,0), hits)) end
  end
end)
log('info', 'icon-test10 installed')
