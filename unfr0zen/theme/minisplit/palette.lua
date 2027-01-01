-- Colours, sizes and timings, in units of a 480-unit dial.
return {
  bg = "#16191d",
  ink = "#ffffff",
  soft = "#c3c9d0",
  faint = "#7d8690",
  warn = "#f2b84b",
  -- The field's colour while the unit runs in each mode, and at rest.
  field = {
    heat = { run = "#d4582f", rest = "#5b3427" },
    cool = { run = "#2f74c8", rest = "#26405f" },
    dry = { run = "#1f9187", rest = "#22504d" },
    fan = { run = "#56636f", rest = "#39424a" },
    ["heat-cool"] = { run = "#56636f", rest = "#39424a" },
    eco = { run = "#3c8a55", rest = "#2a4a35" },
  },
  -- The target sits on a fixed line; the field's surface is the room,
  -- `per_degree` units from it for each °F of difference.
  level = { line = 200, per_degree = 5, min = 172, max = 228, glide = 0.25 },
  badge = { y = 88, r = 34, gap = 90, label = 25, scale = 1.24 },
  -- The same with a fourth badge, for units with left-right vanes.
  badge4 = { y = 90, r = 30, gap = 74, label = 24, scale = 1.1 },
  number = { size = 150, base = 340 },
  room = { size = 26, y = 388 },
}
