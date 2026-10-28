-- Entry point for the v2 Neovim config.
-- Resolve this file's real directory so the config works both through the
-- ~/.config/nvim symlink and when loaded directly with `-u` (tests).
local source = debug.getinfo(1, "S").source:sub(2)
local root = vim.uv.fs_realpath(vim.fn.fnamemodify(source, ":p:h"))
vim.g.config_root = root
vim.opt.rtp:prepend(root)
vim.opt.rtp:append(root .. "/after")

-- True when running under the test suite (`make test`). Only used to turn off
-- network actions (plugin installs, tool installs) so tests never hang.
vim.g.config_test_mode = vim.env.NVIM_V2_TEST == "1"

require("config.options")
vim.cmd.colorscheme("breadog")
require("config.lazy")
require("config.keymaps")
require("config.autocmds")
