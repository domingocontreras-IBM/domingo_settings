-- Language servers. Base configs come from nvim-lspconfig (lsp/*.lua); this
-- file only adds overrides. Binaries come from Mason (see config/tools.lua).
local py = require("config.python")
local tools = require("config.tools")

-- Completion capabilities for every server
vim.lsp.config("*", {
  capabilities = require("blink.cmp").get_lsp_capabilities(),
})

-- Python ----------------------------------------------------------------------
-- basedpyright: types, hover, go-to-definition. Uses the project's .venv.
vim.lsp.config("basedpyright", {
  settings = {
    basedpyright = {
      disableOrganizeImports = true, -- ruff sorts imports
      analysis = {
        typeCheckingMode = "standard", -- same strictness as Pylance "standard"
        autoSearchPaths = true,
        useLibraryCodeForTypes = true,
        diagnosticMode = "openFilesOnly",
      },
    },
    python = {},
  },
  before_init = function(_, config)
    local python = py.venv_bin(config.root_dir, "python")
    if python then config.settings.python.pythonPath = python end
  end,
})

-- ruff: lint diagnostics and code actions. Prefers the project's own ruff so
-- results match CI; pyproject.toml settings win over editor settings.
vim.lsp.config("ruff", {
  cmd = function(dispatchers, config)
    return vim.lsp.rpc.start({ py.ruff(config.root_dir), "server" }, dispatchers, {
      cwd = config.cmd_cwd or config.root_dir,
      env = config.cmd_env,
    })
  end,
  init_options = { settings = { configurationPreference = "filesystemFirst" } },
  on_attach = function(client)
    client.server_capabilities.hoverProvider = false -- basedpyright handles hover
  end,
})

-- Spelling ----------------------------------------------------------------------
-- codebook: one global dictionary in this repo (codebook/codebook.toml). Both
-- config paths point at it so "Add to dictionary" never creates per-project files.
-- The word list is personal and gitignored; a fresh clone starts from the example.
local codebook_dir = vim.fs.joinpath(vim.fs.dirname(vim.g.config_root), "codebook")
local dictionary = vim.env.V2_CODEBOOK_CONFIG or vim.fs.joinpath(codebook_dir, "codebook.toml")
if not vim.uv.fs_stat(dictionary) then
  vim.fn.mkdir(vim.fs.dirname(dictionary), "p")
  vim.uv.fs_copyfile(vim.fs.joinpath(codebook_dir, "codebook.example.toml"), dictionary)
end
vim.lsp.config("codebook", {
  filetypes = {
    "python",
    "lua",
    "markdown",
    "text",
    "toml",
    "yaml",
    "sh",
    "bash",
    "gitcommit",
  },
  init_options = {
    globalConfigPath = dictionary,
    configPath = dictionary,
  },
})

-- Other languages -------------------------------------------------------------
vim.lsp.config("lua_ls", {
  settings = {
    Lua = {
      runtime = { version = "LuaJIT" },
      diagnostics = { globals = { "vim", "MiniTest" } },
      workspace = { checkThirdParty = false, library = { vim.env.VIMRUNTIME } },
      telemetry = { enable = false },
      format = { enable = false }, -- stylua formats
    },
  },
})

vim.lsp.config("yamlls", {
  settings = { yaml = { keyOrdering = false, format = { enable = false } } },
})

vim.lsp.enable(tools.servers)

-- Diagnostics: gutter signs + underline; full message as virtual lines under
-- the cursor line only; no end-of-line text.
local sev = vim.diagnostic.severity
vim.diagnostic.config({
  virtual_text = false,
  virtual_lines = { current_line = true },
  underline = true,
  update_in_insert = false,
  severity_sort = true,
  signs = {
    text = { [sev.ERROR] = "", [sev.WARN] = "", [sev.INFO] = "", [sev.HINT] = "󰌵" },
  },
  float = { border = "rounded", source = true },
})

-- Keymaps (global so they are listed in which-key even before a server attaches)
local map = vim.keymap.set
map("n", "<leader>gd", vim.lsp.buf.definition, { desc = "Go to definition" })
map("n", "<leader>gD", vim.lsp.buf.declaration, { desc = "Go to declaration" })
map("n", "<leader>gt", vim.lsp.buf.type_definition, { desc = "Go to type definition" })
-- <leader>gr (references) and <leader>gi (implementations) open in the picker: plugins/picker.lua
map({ "n", "v" }, "<leader>ca", vim.lsp.buf.code_action, { desc = "Code action (quick fix, add word)" })
map("n", "<leader>cr", vim.lsp.buf.rename, { desc = "Rename symbol" })
map("n", "<leader>ch", vim.lsp.buf.hover, { desc = "Hover documentation" })
map("n", "]d", function() vim.diagnostic.jump({ count = 1, float = false }) end, { desc = "Next diagnostic" })
map("n", "[d", function() vim.diagnostic.jump({ count = -1, float = false }) end, { desc = "Previous diagnostic" })
