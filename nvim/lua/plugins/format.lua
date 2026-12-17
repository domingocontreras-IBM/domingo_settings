-- Formatting runs only from <leader>cf (never on save, since autosave writes
-- every second). Linting for file types without a language server.
local function ruff_command(_, ctx)
  local py = require("config.python")
  return py.ruff(py.root(ctx.filename))
end

-- Default style flags unless the project has its own config file
local function unless_config(files, args)
  return function(_, ctx)
    if vim.fs.find(files, { upward = true, path = ctx.dirname })[1] then return {} end
    return args
  end
end

return {
  {
    "stevearc/conform.nvim",
    version = "^9",
    cmd = "ConformInfo",
    keys = {
      {
        "<leader>cf",
        function() require("conform").format({ async = false, timeout_ms = 5000, lsp_format = "fallback" }) end,
        mode = { "n", "v" },
        desc = "Format file (Python: fix + sort imports + format)",
      },
    },
    opts = {
      formatters_by_ft = {
        -- ruff safe fixes, then import sorting, then formatting (all read pyproject.toml)
        python = { "ruff_fix", "ruff_organize_imports", "ruff_format" },
        lua = { "stylua" },
        yaml = { "prettier" },
        json = { "prettier" },
        jsonc = { "prettier" },
        markdown = { "prettier" },
        toml = { "taplo" },
        terraform = { "terraform_fmt" },
        ["terraform-vars"] = { "terraform_fmt" },
        hcl = { "terraform_fmt" },
        sh = { "shfmt" },
        bash = { "shfmt" },
      },
      formatters = {
        ruff_fix = { command = ruff_command },
        ruff_organize_imports = { command = ruff_command },
        ruff_format = { command = ruff_command },
        -- 2-space Lua / 4-space shell, unless the project configures its own style
        stylua = {
          prepend_args = unless_config(
            { "stylua.toml", ".stylua.toml", ".editorconfig" },
            { "--indent-type", "Spaces", "--indent-width", "2" }
          ),
        },
        shfmt = { prepend_args = unless_config({ ".editorconfig" }, { "-i", "4", "-ci" }) },
      },
      notify_on_error = true,
    },
  },
  {
    "mfussenegger/nvim-lint",
    event = { "BufReadPost", "BufNewFile" },
    config = function()
      local lint = require("lint")
      lint.linters_by_ft = { dockerfile = { "hadolint" } }
      -- FileType (not BufRead) so the file type is known when linting runs
      vim.api.nvim_create_autocmd({ "FileType", "BufWritePost", "InsertLeave" }, {
        group = vim.api.nvim_create_augroup("v2_lint", { clear = true }),
        callback = function() lint.try_lint() end,
      })
      vim.schedule(function() lint.try_lint() end)
    end,
  },
}
