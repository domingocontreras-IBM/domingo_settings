-- Breadog palette, taken from iterm/Breadog.itermcolors (the iTerm default
-- profile). Values marked "derived" are blends of the iTerm colors, picked to
-- keep text readable (contrast is checked in nvim/tests/test_theme.lua).
return {
  -- iTerm: Background / Foreground / Cursor
  bg = "#f1ebe6",
  fg = "#362c24",
  fg_alt = "#514337", -- Ansi 8 (bright black)

  -- Backgrounds
  bg_alt = "#eae1da", -- Ansi 15 (bright white): side panels, inactive bars
  bg_dim = "#e1dad4", -- derived: floats, tab bar, popup menus
  cursorline = "#e7e1dc", -- derived
  sel = "#d4cdc7", -- derived: visual selection, current menu item
  whitespace = "#cec6c0", -- derived: indent guides, list chars
  border = "#baa99d", -- Ansi 7 (white)

  -- Text shades
  comment = "#74685e", -- derived, 4.6:1 on bg
  line_nr = "#a1978e", -- derived

  -- Ansi 1-6 (normal) and 9-14 (bright)
  red = "#b10b00",
  red_br = "#de1100",
  green = "#007232",
  green_br = "#008f40",
  yellow = "#8b4c00",
  yellow_br = "#ae6000",
  blue = "#005cb4",
  blue_br = "#0074e1",
  magenta = "#9b0097",
  magenta_br = "#c300bd",
  cyan = "#006a78",
  cyan_br = "#008697",

  -- iTerm: Match Background (find highlight) and Link colors
  search = "#fefb52",
  link = "#255ab5",

  -- derived tints for diff backgrounds and soft highlights
  add_bg = "#d4dcd0",
  add_bg_strong = "#c1d3c2",
  change_bg = "#d4dae0",
  change_bg_strong = "#c1cedc",
  delete_bg = "#e9d0ca",
  delete_bg_strong = "#e4beb8",
  warn_bg = "#e5d8ca",
  info_bg = "#d4dcd9",
}
