return {
  -- Gutter markers (VS Code style) and inline blame on the cursor line
  {
    "lewis6991/gitsigns.nvim",
    version = "^2",
    event = { "BufReadPre", "BufNewFile" },
    opts = function() return require("config.git").gitsigns_opts() end,
  },

  -- VS Code style side-by-side diffs, for local changes and for branches/PRs
  {
    "esmuellert/codediff.nvim",
    version = "^4",
    cmd = "CodeDiff",
    dependencies = { "MunifTanjim/nui.nvim" },
    opts = function()
      local p = require("theme.palette")
      return {
        highlights = {
          line_insert = "DiffAdd",
          line_delete = "DiffDelete",
          char_insert = p.add_bg_strong,
          char_delete = p.delete_bg_strong,
        },
        -- <leader>n toggles the changed-files panel, matching the file explorer key
        keymaps = { view = { toggle_explorer = "<leader>n" } },
      }
    end,
  },

  -- GitHub PRs and review comments (uses the `gh` CLI login)
  {
    "pwntester/octo.nvim",
    cmd = "Octo",
    dependencies = { "nvim-lua/plenary.nvim", "ibhagwan/fzf-lua", "nvim-mini/mini.nvim" },
    opts = { picker = "fzf-lua", enable_builtin = true, default_merge_method = "squash", use_local_fs = true },
  },
}
