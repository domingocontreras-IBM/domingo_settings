-- Everything Mason installs, grouped by where it is used.
local M = {}

M.by_use = {
  python = { "basedpyright", "ruff" },
  spelling = { "codebook" },
  lua = { "lua-language-server", "stylua" },
  terraform = { "terraform-ls", "tflint" },
  yaml_json_toml = { "yaml-language-server", "json-lsp", "taplo" },
  markdown = { "marksman", "prettier" },
  docker = { "dockerfile-language-server", "docker-compose-language-service", "hadolint" },
  bash = { "bash-language-server", "shellcheck", "shfmt" },
  treesitter = { "tree-sitter-cli" },
}

M.mason = {}
for _, group in pairs(M.by_use) do
  vim.list_extend(M.mason, group)
end
table.sort(M.mason)

M.lock = vim.json.decode(table.concat(vim.fn.readfile(vim.g.config_root .. "/mason-lock.json"), "\n"))

--- mason-tool-installer entries: every tool at its mason-lock.json version.
function M.ensure_installed()
  return vim.tbl_map(function(name) return { name, version = M.lock.tools[name] } end, M.mason)
end

-- Language servers enabled with vim.lsp.enable (nvim-lspconfig names)
M.servers = {
  "basedpyright",
  "ruff",
  "codebook",
  "lua_ls",
  "terraformls",
  "tflint",
  "yamlls",
  "jsonls",
  "taplo",
  "marksman",
  "dockerls",
  "docker_compose_language_service",
  "bashls",
}

return M
