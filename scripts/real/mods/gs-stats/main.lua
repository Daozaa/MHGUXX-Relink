local content = assert(load(rm.asset_read('lib/content.lua')))()
local function log(m) rm.log('info', 'gs-probe: ' .. m) end
local frame, done = 0, false
local function u32(a) return rm.guest_read_u32(a) or 0 end
rm.hook('game.update', rm.AROUND, 0, function(call)
  rm.call_next(call); frame = frame + 1
  if done or frame % 30 ~= 1 then return end
  local mgr = content.manager(); if not mgr then return end
  local s = content.weapon_stats(7, 1, 0)
  if not s then return end
  done = true
  local base_slot = r32 and nil
  local btab = u32(mgr + 20*4); local brows = u32(btab + 108); local base = brows + 1*40
  local ptr = rm.guest_call(content.ADDR.LOOKUP, mgr, 7, 1)
  log(string.format('weapon_stats base=0x%x start=%s; lookup=0x%x', base, tostring(s.level_start), ptr or 0))
  for _, p in ipairs({base, ptr or 0}) do
    if p ~= 0 then log(string.format('  ptr=0x%x words: %x %x %x %x %x %x %x %x %x %x', p, u32(p), u32(p+4), u32(p+8), u32(p+0xc), u32(p+0x10), u32(p+0x14), u32(p+0x18), u32(p+0x1c), u32(p+0x20), u32(p+0x24))) end
  end
end)
log('info', 'installed')
