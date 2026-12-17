-- lazy.nvim bootstrap and setup.
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
  local out = vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "--branch=stable",
    "https://github.com/folke/lazy.nvim.git",
    lazypath,
  })
  if vim.v.shell_error ~= 0 then error("Failed to clone lazy.nvim:\n" .. out) end
end
vim.opt.rtp:prepend(lazypath)

local root = vim.g.config_root
local test = vim.g.config_test_mode

-- lazy resets the runtimepath to the standard config dir. When this config is
-- loaded from somewhere else (tests use `-u`), keep its own dirs on the path.
local extra_paths = {}
if vim.uv.fs_realpath(vim.fn.stdpath("config")) ~= root then extra_paths = { root, root .. "/after" } end

require("lazy").setup({
  spec = {
    { "folke/lazy.nvim", version = "^11" },
    { import = "plugins" },
  },
  -- Pinning: plugins with release tags use `version = "^<major>"` (releases
  -- only, no breaking major bumps). Everything else tracks its default branch.
  -- lazy-lock.json records the exact commit of every plugin either way.
  defaults = { lazy = false, version = false },
  lockfile = root .. "/lazy-lock.json",
  install = { missing = not test, colorscheme = { "breadog" } },
  checker = { enabled = false },
  change_detection = { enabled = false },
  rocks = { enabled = false },
  ui = { border = "rounded" },
  performance = {
    rtp = {
      paths = extra_paths,
      disabled_plugins = { "gzip", "netrwPlugin", "tarPlugin", "tohtml", "tutor", "zipPlugin" },
    },
  },
})
