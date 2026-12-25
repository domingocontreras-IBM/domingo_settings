-- install.sh, run against a throwaway $HOME so the real one is never touched.
local H = require("helpers")
local T = MiniTest.new_set()

local home

local function install() return H.sh({ "bash", H.repo .. "/install.sh" }, { env = { HOME = home } }) end

local function count(lines, text)
  return #vim.tbl_filter(function(l) return l:find(text, 1, true) ~= nil end, lines)
end

local function backups() return vim.fn.glob(home .. "/.domingo_settings-backup-*", true, true) end

T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      home = string.format("%s/home-%d", H.tmp, vim.uv.hrtime())
      vim.fn.mkdir(home, "p")
      vim.fn.writefile({ "export EDITOR=vi" }, home .. "/.zshrc")
    end,
  },
})

T["links nvim and tmux configs to this checkout"] = function()
  install()
  H.eq(vim.uv.fs_readlink(home .. "/.config/nvim"), H.repo .. "/nvim")
  H.eq(vim.uv.fs_readlink(home .. "/.tmux.conf"), H.repo .. "/tmux/.tmux.conf")
end

T["adds the nv source line and alias to .zshrc, keeping what was there"] = function()
  install()
  local zshrc = vim.fn.readfile(home .. "/.zshrc")
  H.eq(zshrc[1], "export EDITOR=vi")
  H.eq(count(zshrc, 'source "' .. H.repo .. '/bin/nv.zsh"'), 1)
  H.eq(count(zshrc, "alias nvim=nv"), 1)
end

T["links dev-tmux into ~/.local/bin"] = function()
  install()
  H.eq(vim.uv.fs_readlink(home .. "/.local/bin/dev-tmux"), H.repo .. "/bin/dev-tmux")
end

T["a new shell finds dev-tmux on PATH"] = function()
  install()
  H.eq(count(vim.fn.readfile(home .. "/.zshrc"), "# domingo_settings: commands in ~/.local/bin"), 1)
  local found = H.sh(
    { "zsh", "-fc", "source ~/.zshrc; whence -p dev-tmux" },
    { env = { HOME = home, PATH = "/usr/bin:/bin" } }
  )
  H.eq(vim.trim(found), home .. "/.local/bin/dev-tmux")
end

T["installs the fonts"] = function()
  install()
  for _, font in ipairs(vim.fn.glob(H.repo .. "/fonts/*.ttf", true, true)) do
    H.eq(vim.fn.filereadable(home .. "/Library/Fonts/" .. vim.fs.basename(font)), 1)
  end
end

T["running it again changes nothing"] = function()
  install()
  local zshrc = vim.fn.readfile(home .. "/.zshrc")
  install()
  H.eq(vim.fn.readfile(home .. "/.zshrc"), zshrc)
  H.eq(backups(), {})
end

T["backs up a file it replaces and writes a working restore.sh"] = function()
  vim.fn.writefile({ "set -g mouse off" }, home .. "/.tmux.conf")
  install()
  local dirs = backups()
  H.eq(#dirs, 1)
  H.eq(vim.fn.readfile(dirs[1] .. "/.tmux.conf"), { "set -g mouse off" })
  H.sh({ "bash", dirs[1] .. "/restore.sh" })
  H.eq(vim.uv.fs_readlink(home .. "/.tmux.conf"), nil)
  H.eq(vim.fn.readfile(home .. "/.tmux.conf"), { "set -g mouse off" })
end

return T
