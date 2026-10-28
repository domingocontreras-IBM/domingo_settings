-- Init for the test *runner* process. The config under test runs in separate
-- child Neovim processes (see tests/helpers.lua).
local repo = vim.fn.getcwd()
vim.opt.rtp:prepend(repo .. "/tests/.deps/mini.nvim")
vim.opt.rtp:prepend(repo .. "/tests")
package.path = repo .. "/tests/?.lua;" .. package.path
require("mini.test").setup()
