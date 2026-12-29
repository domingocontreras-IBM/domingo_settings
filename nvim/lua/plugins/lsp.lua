return {
  -- Mason installs every language server, linter, formatter and the
  -- tree-sitter CLI into ~/.local/share/nvim/mason (no Homebrew needed).
  {
    "mason-org/mason.nvim",
    version = "^2",
    priority = 200, -- before anything that needs Mason's bin dir on PATH
    opts = function()
      return {
        registries = { "github:mason-org/mason-registry@" .. require("config.tools").lock.registry },
        ui = { border = "rounded" },
      }
    end,
    config = function(_, opts)
      require("mason").setup(opts)
      require("config.mason_pip").setup()
    end,
  },
  {
    "WhoIsSethDaniel/mason-tool-installer.nvim",
    dependencies = { "mason-org/mason.nvim" },
    opts = function()
      return {
        -- A tool at any other version is reinstalled at the locked one on the next start
        ensure_installed = require("config.tools").ensure_installed(),
        run_on_start = not vim.g.config_test_mode,
        start_delay = 1000,
      }
    end,
  },
  {
    "neovim/nvim-lspconfig",
    version = "^2",
    dependencies = { "mason-org/mason.nvim", "saghen/blink.cmp" },
    config = function() require("config.lsp") end,
  },
}
