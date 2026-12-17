-- Init for the test *runner* process. The config under test runs in separate
-- child Neovim processes (see nvim/tests/helpers.lua).
local tests = vim.fn.getcwd() .. "/nvim/tests"
vim.opt.rtp:prepend(tests .. "/.deps/mini.nvim")
vim.opt.rtp:prepend(tests)
package.path = tests .. "/?.lua;" .. package.path
require("mini.test").setup()
