-- Core keymaps (plugin keymaps live with their plugin spec).
-- Every mapping here is listed in KEYMAPS.md; nvim/tests/test_keymaps.lua checks that.
local map = vim.keymap.set

-- Clear search highlights
map("n", "<Esc>", "<cmd>nohlsearch<CR><Esc>", { desc = "Clear search highlight" })

-- Toggles
map(
  "n",
  "<leader>tn",
  function() vim.wo.relativenumber = not vim.wo.relativenumber end,
  { desc = "Toggle relative line numbers" }
)

-- Keep the selection when indenting in visual mode
map("v", "<", "<gv", { desc = "Indent left (keep selection)" })
map("v", ">", ">gv", { desc = "Indent right (keep selection)" })

-- Diagnostics
map("n", "<leader>cd", function() vim.diagnostic.open_float({ scope = "line" }) end, { desc = "Show line diagnostics" })

-- Keymap cheatsheet in a split on the right
map(
  "n",
  "<leader>?",
  function() vim.cmd("vsplit " .. vim.fn.fnameescape(vim.fs.joinpath(vim.fs.dirname(vim.g.config_root), "KEYMAPS.md"))) end,
  { desc = "Open keymap cheatsheet" }
)

-- Git keymaps (<leader>h): config/git.lua
require("config.git").keymaps()

-- Kiro keymaps (<leader>k): config/kiro.lua
require("config.kiro").keymaps()
