local H = require("helpers")
local child = H.new_child()
local T = H.new_set(child)

local function opt(name) return child.lua_get("vim.o." .. name) end

T["IDE-style settings"] = function()
  H.eq(child.lua_get("vim.g.mapleader"), " ")
  H.eq(opt("clipboard"), "unnamedplus")
  H.eq(opt("ignorecase"), true)
  H.eq(opt("smartcase"), true)
  H.eq(opt("hlsearch"), true)
  H.eq(opt("incsearch"), true)
  H.eq(opt("mouse"), "a")
  H.eq(opt("swapfile"), false)
  H.eq(opt("undofile"), true)
  H.eq(opt("autoread"), true)
  H.eq(opt("signcolumn"), "yes")
  H.eq(opt("laststatus"), 3)
end

T["cursor is solid (no blink settings)"] = function()
  H.expect.no_equality(opt("guicursor"), "")
  H.eq(opt("guicursor"):find("blink") == nil, true)
end

T["ui2 message UI is enabled"] = function() H.eq(child.lua_get("require('vim._core.ui2').cfg.enable"), true) end

T["line numbers: absolute by default, <leader>tn toggles relative"] = function()
  H.eq(child.lua_get("vim.wo.number"), true)
  H.eq(child.lua_get("vim.wo.relativenumber"), false)
  child.type_keys(" tn")
  H.eq(child.lua_get("vim.wo.relativenumber"), true)
  H.eq(child.lua_get("vim.wo.number"), true)
  child.type_keys(" tn")
  H.eq(child.lua_get("vim.wo.relativenumber"), false)
end

T["<Esc> clears search highlight"] = function()
  child.api.nvim_buf_set_lines(0, 0, -1, false, { "foo bar foo" })
  child.type_keys("/foo<CR>")
  H.eq(child.lua_get("vim.v.hlsearch"), 1)
  child.type_keys("<Esc>")
  H.eq(child.lua_get("vim.v.hlsearch"), 0)
end

-- Indentation ---------------------------------------------------------------
local function indent_of(path)
  child.cmd("edit " .. vim.fn.fnameescape(path))
  return {
    sw = child.lua_get("vim.bo.shiftwidth"),
    ts = child.lua_get("vim.bo.tabstop"),
    et = child.lua_get("vim.bo.expandtab"),
  }
end

T["indentation per file type"] = MiniTest.new_set({
  parametrize = {
    { "main.py", 4 },
    { "script.sh", 4 },
    { "notes.txt", 4 },
    { "Makefile.txt", 4 },
    { "config.yaml", 2 },
    { "data.json", 2 },
    { "pyproject.toml", 2 },
    { "README.md", 2 },
    { "init.lua", 2 },
    { "main.tf", 2 },
    { "prod.tfvars", 2 },
    { "Dockerfile", 2 },
  },
})

T["indentation per file type"]["uses expected width"] = function(file, width)
  local dir = H.tmp .. "/indent-" .. vim.uv.hrtime()
  vim.fn.mkdir(dir, "p")
  H.eq(indent_of(dir .. "/" .. file), { sw = width, ts = width, et = true })
end

T[".editorconfig overrides the defaults"] = function()
  local dir = H.tmp .. "/editorconfig-" .. vim.uv.hrtime()
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile(
    { "root = true", "", "[*.{py,yaml}]", "indent_style = space", "indent_size = 3" },
    dir .. "/.editorconfig"
  )
  H.eq(indent_of(dir .. "/app.py").sw, 3)
  H.eq(indent_of(dir .. "/ci.yaml").sw, 3)
end

return T
