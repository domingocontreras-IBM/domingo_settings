-- Tab bar (barbar) keymaps, plus "move this tab into a split on the right".
local M = {}

--- Move the current buffer into a split on the right (VS Code "Move Editor
--- into Right Group"). The left window switches to the previous tab, so the
--- file is moved rather than duplicated. With only one tab, it just splits.
function M.move_to_side()
  local buf = vim.api.nvim_get_current_buf()
  local left = vim.api.nvim_get_current_win()
  local alt = vim.fn.bufnr("#")
  if alt == -1 or alt == buf or vim.fn.buflisted(alt) == 0 then
    alt = nil
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if b ~= buf and vim.bo[b].buflisted then alt = b end
    end
  end
  vim.cmd("rightbelow vsplit")
  if alt then vim.api.nvim_win_set_buf(left, alt) end
end

function M.setup()
  local map = vim.keymap.set
  map("n", "<S-h>", "<cmd>BufferPrevious<cr>", { desc = "Previous tab" })
  map("n", "<S-l>", "<cmd>BufferNext<cr>", { desc = "Next tab" })
  map("n", "<leader>bb", "<cmd>BufferPick<cr>", { desc = "Pick a tab by letter" })
  map("n", "<leader>bd", "<cmd>BufferClose<cr>", { desc = "Close tab (keep layout)" })
  map("n", "<leader>bD", "<cmd>BufferClose!<cr>", { desc = "Close tab, discard changes" })
  map("n", "<leader>bo", "<cmd>BufferCloseAllButCurrentOrPinned<cr>", { desc = "Close other tabs (keep pinned)" })
  map("n", "<leader>bp", "<cmd>BufferPin<cr>", { desc = "Pin / unpin tab" })
  map("n", "<leader>bh", "<cmd>BufferMovePrevious<cr>", { desc = "Move tab left" })
  map("n", "<leader>bl", "<cmd>BufferMoveNext<cr>", { desc = "Move tab right" })
  map("n", "<leader>bv", M.move_to_side, { desc = "Move tab to a split on the right" })
end

return M
