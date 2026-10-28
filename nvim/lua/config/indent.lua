-- Per-filetype indentation helper, used by after/ftplugin/*.lua.
-- after/ftplugin runs after Neovim's own ftplugins, so these values win over
-- built-in "recommended style" settings. EditorConfig is applied later still,
-- so a repo's .editorconfig overrides everything here.
local M = {}

function M.set(width)
  vim.bo.expandtab = true
  vim.bo.shiftwidth = width
  vim.bo.tabstop = width
  vim.bo.softtabstop = width
end

-- File types that use 2 spaces. Everything else uses the global 4.
M.two_space = { "yaml", "json", "jsonc", "toml", "markdown", "lua", "terraform", "terraform-vars", "hcl", "dockerfile" }

return M
