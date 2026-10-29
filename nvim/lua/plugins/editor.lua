return {
  -- Ctrl-h/j/k/l move between nvim splits and tmux panes (the tmux side is
  -- in tmux/.tmux.conf). Outside tmux they just move between splits.
  {
    "christoomey/vim-tmux-navigator",
    lazy = false,
    init = function() vim.g.tmux_navigator_no_mappings = 1 end,
    config = function()
      local map = vim.keymap.set
      map("n", "<C-h>", "<cmd>TmuxNavigateLeft<cr>", { desc = "Move to split/pane on the left" })
      map("n", "<C-j>", "<cmd>TmuxNavigateDown<cr>", { desc = "Move to split/pane below" })
      map("n", "<C-k>", "<cmd>TmuxNavigateUp<cr>", { desc = "Move to split/pane above" })
      map("n", "<C-l>", "<cmd>TmuxNavigateRight<cr>", { desc = "Move to split/pane on the right" })
    end,
  },

  -- Auto-close brackets and quotes
  {
    "windwp/nvim-autopairs",
    version = "^0.10",
    event = "InsertEnter",
    opts = { check_ts = true, disable_filetype = { "TelescopePrompt", "fzf", "neo-tree-popup" } },
  },

  -- CSV/TSV: colored, aligned columns (on by default, <leader>tc toggles)
  {
    "hat0uma/csvview.nvim",
    version = "^1",
    ft = { "csv", "tsv" },
    cmd = { "CsvViewEnable", "CsvViewDisable", "CsvViewToggle" },
    keys = {
      { "<leader>tc", "<cmd>CsvViewToggle<cr>", desc = "Toggle CSV table view" },
    },
    opts = {
      parser = { comments = { "#", "//" } },
      view = { display_mode = "border", spacing = 2, header_lnum = 1, sticky_header = { enabled = true } },
    },
    config = function(_, opts)
      require("csvview").setup(opts)
      local function enable(buf)
        local csvview = require("csvview")
        if not csvview.is_enabled(buf) then csvview.enable(buf) end
      end
      vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("v2_csv", { clear = true }),
        pattern = { "csv", "tsv" },
        callback = function(ev) enable(ev.buf) end,
      })
      if vim.tbl_contains({ "csv", "tsv" }, vim.bo.filetype) then enable(0) end
    end,
  },
}
