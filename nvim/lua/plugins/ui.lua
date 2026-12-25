return {
  -- mini.nvim: icons (also used by neo-tree, barbar, fzf-lua) and the statusline.
  {
    "nvim-mini/mini.nvim",
    version = "^0.18",
    priority = 900, -- icons must be ready before barbar/neo-tree load
    config = function()
      require("mini.icons").setup()
      MiniIcons.mock_nvim_web_devicons() -- plugins asking for nvim-web-devicons get mini.icons
      require("config.statusline").setup()
    end,
  },

  -- Tab bar (VS Code style): click to switch, close keeps your split layout
  {
    "romgrk/barbar.nvim",
    version = "^1",
    dependencies = { "nvim-mini/mini.nvim" },
    init = function() vim.g.barbar_auto_setup = false end,
    opts = {
      animation = false,
      clickable = true,
      focus_on_close = "previous",
      insert_at_end = true,
      icons = {
        buffer_index = false,
        filetype = { enabled = true },
        pinned = { button = "", filename = true },
        modified = { button = "●" },
        separator = { left = "▎", right = "" },
        separator_at_end = false,
      },
      sidebar_filetypes = { ["neo-tree"] = { event = "BufWipeout", text = "Explorer" } },
      maximum_padding = 2,
      minimum_padding = 1,
    },
    config = function(_, opts)
      require("barbar").setup(opts)
      require("config.tabs").setup()
    end,
  },

  -- Popup listing available keys after <leader>
  {
    "folke/which-key.nvim",
    version = "^3",
    event = "VeryLazy",
    opts = {
      preset = "modern",
      delay = 300,
      icons = { mappings = false },
      spec = {
        { "<leader>b", group = "Tabs (buffers)" },
        { "<leader>c", group = "Code" },
        { "<leader>f", group = "Find" },
        { "<leader>g", group = "Go to" },
        { "<leader>h", group = "Git" },
        { "<leader>k", group = "Kiro" },
        { "<leader>t", group = "Toggles" },
      },
    },
  },

  -- Indent guides, with the current scope a little darker
  {
    "lukas-reineke/indent-blankline.nvim",
    version = "^3",
    main = "ibl",
    event = { "BufReadPost", "BufNewFile" },
    opts = {
      indent = { char = "│", tab_char = "│" },
      scope = { enabled = true, show_start = false, show_end = false },
      exclude = { filetypes = { "help", "lazy", "mason", "neo-tree", "csv", "tsv", "markdown", "codediff-explorer" } },
    },
  },

  -- Sticky scroll: the enclosing class/function stays at the top
  {
    "nvim-treesitter/nvim-treesitter-context",
    version = "^1",
    event = { "BufReadPost", "BufNewFile" },
    opts = { max_lines = 3, multiline_threshold = 1, mode = "cursor", trim_scope = "outer" },
  },
}
