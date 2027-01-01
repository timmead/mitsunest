-- Mini Split: a dial for a mini-split the Nest controls remotely.
--
-- The coloured field's surface is the room's temperature and the dashed line
-- the target, so the gap between them closes as the room gets there. Badges
-- show the mode, the fan and the vanes.
--
-- Fields read from ui.nest.device, all optional:
--   ms_mode  "dry" or "fan": modes the Nest itself does not have
--   ms_fan   "auto", "quiet" or 1 to 4
--   ms_vane  "auto", "swing" or 1 (flat) to 5 (down)
--   ms_wide  "auto", "swing", "split" or 1 (far left) to 5 (far right); left
--            out for a unit without left-right vanes, which hides its badge
--   ms_running  false while "dry" or "fan" is set but idle
--   ms_error   a fault to show, such as "Error E6"; empty for none
--   ms_notice  a milder message, such as "Standby"; an error goes before it
--   ms_link  false while the mini-split cannot be reached
local anim = require("common:anim")
local color = require("common:color")
local geom = require("common:geom")
local P = require("palette")

local home = {}
local surface = anim.follower(P.level.glide, 0.2)

local function message(v)
  return type(v) == "string" and v ~= "" and v or nil
end

local function read(ui)
  local d = ui.nest and ui.nest.device
  d = type(d) == "table" and d or {}
  local extra = (d.ms_mode == "dry" or d.ms_mode == "fan") and d.ms_mode or nil
  return {
    mode = extra or ui.thermostat.mode,
    fan = tonumber(d.ms_fan) or d.ms_fan,
    vane = tonumber(d.ms_vane) or d.ms_vane,
    wide = tonumber(d.ms_wide) or d.ms_wide,
    running = d.ms_running ~= false,
    error = message(d.ms_error),
    notice = message(d.ms_notice),
    offline = d.ms_link == false,
  }
end

local function temp(v, unit)
  if unit == "F" then
    return string.format("%d", math.floor(v + 0.5))
  end
  return string.format("%.1f", math.floor(v * 2 + 0.5) / 2)
end

---------------------------------------------------------------------------
-- Icons, centred on (x, y)
---------------------------------------------------------------------------

local function flame(g, x, y, ink)
  local segs = {}
  for i = -1, 1 do
    local px, py
    for j = 0, 12 do
      local f = j / 12
      local qx, qy = x + i * 9 + math.sin(f * 2 * math.pi) * 2.6, y + 12 - f * 24
      if px then
        geom.push_line(segs, px, py, qx, qy)
      end
      px, py = qx, qy
    end
  end
  g:lines(segs, 2.8, ink)
end

local function flake(g, x, y, r, ink)
  local segs = {}
  for i = 0, 5 do
    local a = i * 60
    local ex, ey = geom.polar(0, r, a)
    local mx, my = geom.polar(0, r * 0.62, a)
    geom.push_line(segs, x, y, x + ex, y + ey)
    for _, side in ipairs({ -45, 45 }) do
      local bx, by = geom.polar(0, r * 0.32, a + side)
      geom.push_line(segs, x + mx, y + my, x + mx + bx, y + my + by)
    end
  end
  g:lines(segs, 2.4, ink)
end

local function drop(g, x, y, ink)
  g:circle(x, y + 4, 8.5, ink)
  g:polygon({ x, y - 14, x + 7.7, y + 0.4, x - 7.7, y + 0.4 }, ink)
end

-- Three swept blades round a hub.
local function blades(g, x, y, r, ink)
  for i = 0, 2 do
    g:save()
    g:translate(x, y)
    g:rotate(i * 120)
    local pts = {}
    for j = 0, 20 do
      local a = j / 20 * 2 * math.pi
      pts[#pts + 1] = r * 0.2 + math.cos(a) * r * 0.32
      pts[#pts + 1] = -r * 0.56 + math.sin(a) * r * 0.44
    end
    g:polygon(pts, ink)
    g:restore()
  end
  g:circle(x, y, r * 0.17, ink)
end

local function power(g, x, y, ink)
  g:arc(x, y + 1, 11, 35, 325, 2.8, ink)
  g:line(x, y - 13, x, y - 1, 2.8, ink, true)
end

local function mode_icon(g, x, y, mode, ink)
  if mode == "heat" then
    flame(g, x, y, ink)
  elseif mode == "cool" then
    flake(g, x, y, 14, ink)
  elseif mode == "dry" then
    drop(g, x, y, ink)
  elseif mode == "fan" then
    blades(g, x, y, 15, ink)
  elseif mode == "off" then
    power(g, x, y, ink)
  else
    g:text("A", x, y + 1, { font = "medium", size = 28, color = ink, align = "center", baseline = "middle" })
  end
end

-- The fan over its speed: four bars, or a word where there is no speed.
local function fan_icon(g, x, y, fan, ink)
  blades(g, x, y - 5, 14.5, ink)
  local n = type(fan) == "number" and fan or 0
  for i = 1, 4 do
    local h = 2.5 + i * 1.6
    g:rect(x - 13 + (i - 1) * 7, y + 19 - h, 5, h, i <= n and ink or color.with_alpha(ink, 0.28), 1)
  end
end

-- The indoor unit from the side: its outlet, the five positions faint and
-- the one in use bold; an arc with a head at each end for swing.
local function vane_icon(g, x, y, vane, ink)
  local ox, oy = x - 12, y - 10
  local function blade(i, width, ink_)
    local a = math.rad((i - 1) * 20)
    g:line(ox + math.cos(a) * 7, oy + math.sin(a) * 7, ox + math.cos(a) * 27, oy + math.sin(a) * 27, width, ink_, true)
  end
  if vane == "auto" then
    g:line(x - 12, y - 13, x + 12, y - 13, 3, ink, true)
    g:text("A", x, y + 5, { font = "medium", size = 25, color = ink, align = "center", baseline = "middle" })
    return
  end
  g:circle(ox, oy, 3.2, ink)
  local all = vane == "swing"
  for i = 1, 5 do
    if not all and i ~= vane then
      blade(i, 1.6, color.with_alpha(ink, 0.3))
    end
  end
  if vane == "swing" then
    blade(1, 2.6, ink)
    blade(5, 2.6, ink)
    -- Angles run clockwise from 12 o'clock: 90 is flat, 170 is down.
    g:arc(ox, oy, 19, 104, 156, 2.2, ink)
    for _, e in ipairs({ { 104, -1 }, { 156, 1 } }) do
      local tx, ty = geom.polar(0, 19, e[1] + e[2] * 9)
      local ax, ay = geom.polar(0, 14.5, e[1])
      local bx, by = geom.polar(0, 23.5, e[1])
      g:polygon({ ox + tx, oy + ty, ox + ax, oy + ay, ox + bx, oy + by }, ink)
    end
  elseif type(vane) == "number" then
    blade(math.max(1, math.min(5, vane)), 4.2, ink)
  end
end

-- The indoor unit from above: air leaves its outlet at the top, one of five
-- ways, both ways at once for split, or across an arc for swing.
local function wide_icon(g, x, y, wide, ink)
  local oy = y - 12
  if wide == "auto" then
    g:line(x - 12, y - 13, x + 12, y - 13, 3, ink, true)
    g:text("A", x, y + 5, { font = "medium", size = 25, color = ink, align = "center", baseline = "middle" })
    return
  end
  local function blade(i, width, ink_)
    local at = 240 - (i - 1) * 30
    local x1, y1 = geom.polar(0, 7, at)
    local x2, y2 = geom.polar(0, 25, at)
    g:line(x + x1, oy + y1, x + x2, oy + y2, width, ink_, true)
  end
  g:circle(x, oy, 3.2, ink)
  if wide == "swing" then
    blade(1, 2.6, ink)
    blade(5, 2.6, ink)
    g:arc(x, oy, 18, 142, 218, 2.2, ink)
    for _, e in ipairs({ { 142, -1 }, { 218, 1 } }) do
      local tx, ty = geom.polar(0, 18, e[1] + e[2] * 11)
      local ax, ay = geom.polar(0, 13.5, e[1])
      local bx, by = geom.polar(0, 22.5, e[1])
      g:polygon({ x + tx, oy + ty, x + ax, oy + ay, x + bx, oy + by }, ink)
    end
    return
  end
  for i = 1, 5 do
    local on = i == wide or (wide == "split" and (i == 1 or i == 5))
    blade(i, on and 4.2 or 1.6, on and ink or color.with_alpha(ink, 0.3))
  end
end

local NAMES = { ["heat-cool"] = "Auto", heat = "Heat", cool = "Cool", dry = "Dry", fan = "Fan", eco = "Eco", off = "Off" }

local function word(v)
  if type(v) == "number" then
    return tostring(v)
  end
  return v and tr(v:sub(1, 1):upper() .. v:sub(2)) or "–"
end

local function badges(g, c, s)
  local four = s.wide ~= nil
  local B = four and P.badge4 or P.badge
  local first = c - B.gap * (four and 1.5 or 1)
  local function badge(x, icon, value, label, live)
    local ink = live and P.ink or P.faint
    g:ring(x, B.y, B.r, 2, color.with_alpha(ink, live and 0.85 or 0.45))
    g:save()
    g:translate(x, B.y)
    g:scale(B.scale)
    icon(g, 0, 0, value, ink)
    g:restore()
    g:text(label, x, B.y + B.r + B.label, { font = "medium", size = 21, color = live and P.soft or P.faint, align = "center" })
  end
  local live = not s.offline
  badge(first, mode_icon, s.mode, tr(NAMES[s.mode] or s.mode), live)
  badge(first + B.gap, fan_icon, s.fan, s.fan and word(s.fan) or tr("Fan"), live and s.fan ~= nil)
  badge(first + 2 * B.gap, vane_icon, s.vane, s.vane and word(s.vane) or tr("Vane"), live and s.vane ~= nil)
  if four then
    badge(first + 3 * B.gap, wide_icon, s.wide, word(s.wide), live)
  end
end

---------------------------------------------------------------------------
-- The screen
---------------------------------------------------------------------------

-- The field, drawn once in white with a slow swell for its surface, then
-- tinted and moved to the room's level.
local SWELL = 7
local function field(g, size, y, ink)
  g:layer("field", "1", function(l)
    local pts = { size, size, 0, size }
    for i = 0, 60 do
      local f = i / 60
      pts[#pts + 1] = f * size
      pts[#pts + 1] = SWELL + 1 + math.sin(f * 2 * math.pi + 0.9) * SWELL
    end
    l:polygon(pts, "#ffffff")
  end)
  g:save()
  g:translate(0, math.floor(y - SWELL - 1 + 0.5))
  g:paint_layer("field", ink)
  g:restore()
  g:rect(0, y + size - 40, size, 60, ink)
end

local function numbers(g, c, t, s)
  local N = P.number
  if s.mode == "off" then
    g:text(tr("Off"), c, N.base - 6, { font = "light", size = 118, color = P.ink, align = "center" })
  elseif s.mode == "fan" then
    g:text(temp(t.current, t.unit), c, N.base, { font = "light", size = N.size, color = P.ink, align = "center" })
  elseif s.mode == "heat-cool" then
    for _, e in ipairs({ { "low", c - 88 }, { "high", c + 88 } }) do
      local dim = t.range and t.range ~= e[1]
      g:text(temp(t[e[1]], t.unit), e[2], N.base - 16, { font = "light", size = t.unit == "F" and 104 or 80,
        color = dim and P.faint or P.ink, align = "center" })
    end
    g:rect(c - 9, N.base - 52, 18, 3, P.soft, 1.5)
  else
    local text = temp(t.target, t.unit)
    local whole, half = text:match("^(%d+)%.?(%d*)$")
    if half == "0" then
      half = ""
    end
    local style = { font = "light", size = N.size, color = P.ink }
    local w = g:measure(whole, style)
    g:text(whole, c - w / 2, N.base, style)
    if half and half ~= "" then
      g:text("." .. half, c + w / 2 + 2, N.base, { font = "light", size = N.size * 0.42, color = P.ink })
    end
  end
end

-- A message on a pill of its own, readable over any field, no wider than the
-- round screen is there: smaller type first, then cut short.
local function pill(g, c, y, text, fill, ink)
  local room, size = 300, 25
  local style = { font = "medium", size = size, color = ink, align = "center", baseline = "middle" }
  local w = g:measure(text, style)
  if w > room then
    style.size = math.max(19, size * room / w)
    w = g:measure(text, style)
    while w > room and #text > 1 do
      text = text:gsub("[^\128-\191][\128-\191]*$", "")
      w = g:measure(text .. "…", style)
      if w <= room then
        text = text .. "…"
      end
    end
  end
  g:rect(c - w / 2 - 17, y - 19, w + 34, 38, fill, 19)
  g:text(text, c, y + 1, style)
end

local function caption(g, c, t, s)
  local y = P.room.y
  local text = s.mode == "fan" and tr("Room") or tr("Room") .. " " .. temp(t.current, t.unit) .. "°"
  if t.range then
    text = tr(t.range_editing and "Press to set" or "Press to change")
  end
  local alert = s.offline and tr("Mini-split offline") or s.error
  if alert or s.notice then
    pill(g, c, y - 8, alert or s.notice, alert and P.warn or P.ink, P.bg)
    if not s.offline then
      g:text(text, c, y + 40, { font = "medium", size = 21, color = P.ink, align = "center" })
    end
    return
  end
  g:text(text, c, y, { font = "medium", size = P.room.size, color = P.ink, align = "center" })
  if t.humidity then
    g:text(string.format("%d%%", math.floor(t.humidity + 0.5)), c, y + 32,
      { font = "regular", size = 21, color = color.with_alpha(P.ink, 0.75), align = "center" })
  end
end

function home.draw(gfx, ui)
  local t, s = ui.thermostat, read(ui)
  local size = ui.dial.size
  local c, L = size / 2, P.level
  gfx:clear(P.bg)

  local moving = false
  local tone = P.field[s.mode]
  if tone and not s.offline then
    -- Dry and fan-only are not Nest modes, so only the mini-split can say
    -- whether they run.
    local on = t.hvac ~= "idle"
    if s.mode == "dry" or s.mode == "fan" then
      on = s.running
    end
    on = on and not s.error
    local has_target = s.mode ~= "fan" and s.mode ~= "heat-cool"
    local off_by = has_target and (t.target - t.current) * (t.unit == "C" and 1.8 or 1) or 0
    local y
    y, moving = surface(anim.clamp(L.line + off_by * L.per_degree, L.min, L.max), ui.now)
    field(gfx, size, y, on and tone.run or tone.rest)
    if has_target then
      local dashes = {}
      for x = 12, size - 12, 14 do
        geom.push_line(dashes, x, L.line, x + 6, L.line)
      end
      gfx:lines(dashes, 2, color.with_alpha(P.ink, 0.5))
    end
  end

  local B = P.badge
  local top, h = B.y - B.r - 4, B.r * 2 + B.label + 14
  local key = table.concat({ s.mode, tostring(s.fan), tostring(s.vane), tostring(s.wide), tostring(s.offline) }, "|")
  gfx:layer("badges", key, function(g)
    g:translate(0, -top)
    badges(g, c, s)
  end, size, h)
  gfx:save()
  gfx:translate(0, top)
  gfx:paint_layer("badges", "#ffffff")
  gfx:restore()

  numbers(gfx, c, t, s)
  caption(gfx, c, t, s)
  return moving
end

return home
