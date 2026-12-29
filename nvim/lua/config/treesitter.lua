local M = {}

M.parsers = {
  "python",
  "lua",
  "luadoc",
  "bash",
  "json",
  "yaml",
  "toml",
  "markdown",
  "markdown_inline",
  "terraform",
  "hcl",
  "dockerfile",
  "csv",
  "tsv",
  "gitcommit",
  "git_rebase",
  "git_config",
  "gitignore",
  "gitattributes",
  "diff",
  "vim",
  "vimdoc",
  "query",
  "regex",
  "comment",
  "make",
  "ini",
}

function M.setup()
  local ts = require("nvim-treesitter")
  ts.setup({ install_dir = vim.fn.stdpath("data") .. "/site" })
  -- Async and a no-op for parsers that are already installed
  if not vim.g.config_test_mode then ts.install(M.parsers) end

  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("v2_treesitter", { clear = true }),
    callback = function(ev) M.start(ev.buf) end,
  })
  -- Buffers opened before this plugin loaded (e.g. `nvim file.py`)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then M.start(buf) end
  end
end

function M.start(buf)
  local ft = vim.bo[buf].filetype
  if ft == "" or ft == "csv" or ft == "tsv" then return end -- csvview colors CSV columns instead
  local lang = vim.treesitter.language.get_lang(ft)
    or vim.treesitter.language.get_lang(vim.split(ft, ".", { plain = true })[1])
  if lang and vim.treesitter.language.add(lang) then pcall(vim.treesitter.start, buf, lang) end
end

--- Used by `make bootstrap`: install missing parsers, move any at an old
--- revision to the one nvim-treesitter pins, and wait for both.
function M.install_sync()
  local ts = require("nvim-treesitter")
  ts.install(M.parsers):wait(600000)
  ts.update(M.parsers):wait(600000)
end

return M
