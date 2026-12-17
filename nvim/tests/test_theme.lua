local H = require("helpers")
local child = H.new_child()
local T = H.new_set(child)

-- WCAG relative luminance / contrast ratio
local function lum(hex)
  local c = {}
  for i = 0, 2 do
    local v = tonumber(hex:sub(2 + i * 2, 3 + i * 2), 16) / 255
    c[i + 1] = v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
  end
  return 0.2126 * c[1] + 0.7152 * c[2] + 0.0722 * c[3]
end
local function contrast(a, b)
  local la, lb = lum(a), lum(b)
  if la < lb then
    la, lb = lb, la
  end
  return (la + 0.05) / (lb + 0.05)
end

-- Resolved colors of a highlight group in the child, as "#rrggbb"
local function hl(name)
  return child.lua(
    [[
    local h = vim.api.nvim_get_hl(0, { name = ..., link = false })
    local f = function(v) return v and string.format("#%06x", v) or nil end
    return { fg = f(h.fg), bg = f(h.bg), sp = f(h.sp) }
  ]],
    { name }
  )
end

local function itermcolors()
  -- Read the iTerm preset with plutil so the test compares against the source of truth
  local json = H.sh({ "plutil", "-convert", "json", "-o", "-", H.repo .. "/iterm/Breadog.itermcolors" })
  local data = vim.json.decode(json)
  local out = {}
  for key, c in pairs(data) do
    out[key] = string.format(
      "#%02x%02x%02x",
      math.floor(c["Red Component"] * 255 + 0.5),
      math.floor(c["Green Component"] * 255 + 0.5),
      math.floor(c["Blue Component"] * 255 + 0.5)
    )
  end
  return out
end

T["colorscheme is breadog and light"] = function()
  H.eq(child.lua_get("vim.g.colors_name"), "breadog")
  H.eq(child.lua_get("vim.o.background"), "light")
  H.eq(child.lua_get("vim.o.termguicolors"), true)
end

T["palette matches the iTerm Breadog preset"] = function()
  local iterm = itermcolors()
  local p = dofile(H.repo .. "/nvim/lua/theme/palette.lua")
  H.eq(p.bg, iterm["Background Color"])
  H.eq(p.fg, iterm["Foreground Color"])
  -- p.search and p.link come from the iTerm profile (find highlight and link
  -- color), which the preset file does not store
  local ansi = {
    [1] = "red",
    [2] = "green",
    [3] = "yellow",
    [4] = "blue",
    [5] = "magenta",
    [6] = "cyan",
    [7] = "border",
    [8] = "fg_alt",
    [9] = "red_br",
    [10] = "green_br",
    [11] = "yellow_br",
    [12] = "blue_br",
    [13] = "magenta_br",
    [14] = "cyan_br",
    [15] = "bg_alt",
  }
  for i, key in pairs(ansi) do
    H.eq({ i, p[key] }, { i, iterm[string.format("Ansi %d Color", i)] })
  end
end

T["Normal uses the iTerm background and foreground"] = function()
  local p = dofile(H.repo .. "/nvim/lua/theme/palette.lua")
  H.eq(hl("Normal"), { fg = p.fg, bg = p.bg })
end

-- Readability: body text AAA (7:1), code and messages AA (4.5:1),
-- gutter signs and UI marks 3:1 (WCAG non-text contrast).
T["text contrast"] = MiniTest.new_set({
  parametrize = {
    { "Normal", 7 },
    { "CursorLineNr", 7 },
    { "Comment", 4.5 },
    { "String", 4.5 },
    { "Function", 4.5 },
    { "Keyword", 4.5 },
    { "Type", 4.5 },
    { "Number", 4.5 },
    { "@variable.builtin", 4.5 },
    { "@variable.parameter", 4.5 },
    { "DiagnosticError", 4.5 },
    { "DiagnosticWarn", 4.5 },
    { "DiagnosticInfo", 4.5 },
    { "DiagnosticHint", 4.5 },
    { "ErrorMsg", 4.5 },
    { "WarningMsg", 4.5 },
    { "Directory", 4.5 },
    { "GitSignsAdd", 3 },
    { "GitSignsChange", 3 },
    { "GitSignsDelete", 3 },
    { "DiagnosticSignError", 3 },
    { "DiagnosticSignWarn", 3 },
  },
})

T["text contrast"]["meets minimum against Normal background"] = function(group, min)
  local bg = hl("Normal").bg
  local fg = hl(group).fg
  local ratio = contrast(fg, bg)
  if ratio < min then error(string.format("%s %s on %s is %.2f:1, needs %.1f:1", group, fg, bg, ratio, min)) end
end

T["popup and selection text stay readable"] = function()
  local fg = hl("Normal").fg
  for _, group in ipairs({ "NormalFloat", "Pmenu", "PmenuSel", "Visual", "Search", "StatusLine", "CursorLine" }) do
    local bg = hl(group).bg
    local ratio = contrast(fg, bg)
    if ratio < 7 then error(string.format("text on %s (%s) is %.2f:1", group, bg, ratio)) end
  end
end

T["every highlight group resolves (no broken links)"] = function()
  local broken = child.lua([[
    local out = {}
    for name in pairs(require("theme.breadog").groups(require("theme.palette"))) do
      local h = vim.api.nvim_get_hl(0, { name = name, link = false })
      if next(h) == nil then table.insert(out, name) end
    end
    return out
  ]])
  H.eq(broken, {})
end

T[":terminal uses the iTerm ANSI colors"] = function()
  local iterm = itermcolors()
  for i = 0, 15 do
    H.eq({ i, child.lua_get("vim.g.terminal_color_" .. i) }, { i, iterm[string.format("Ansi %d Color", i)] })
  end
end

return T
