local home = require("home")

return {
  name = "Mini Split",
  api = 1,
  design = 480,
  fonts = {
    light = "fonts/Figtree-Light.ttf",
    regular = "fonts/Figtree-Regular.ttf",
    medium = "fonts/Figtree-Medium.ttf",
  },
  draw = home.draw,
}
