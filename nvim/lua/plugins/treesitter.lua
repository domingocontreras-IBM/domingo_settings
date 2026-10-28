return {
  {
    -- `main` is the rewrite for Neovim 0.12 (the old `master` branch is frozen).
    -- It only installs parsers; highlighting is started in config/treesitter.lua.
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    lazy = false, -- does not support lazy-loading
    build = ":TSUpdate",
    dependencies = { "mason-org/mason.nvim" }, -- tree-sitter CLI comes from Mason
    config = function() require("config.treesitter").setup() end,
  },
}
