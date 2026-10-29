-- mini.statusline layout:
--   MODE | repo  branch  +1 ~2 -0  diagnostics | path/to/file.py [+] ...  filetype | [3/12] line:col
local M = {}

--- Name of the git repo (top-level folder) for the current buffer.
function M.repo()
  local root = vim.fs.root(0, ".git") or vim.fs.root(vim.fn.getcwd(), ".git")
  return root and ("󰉋 " .. vim.fs.basename(root)) or ""
end

function M.setup()
  local sl = require("mini.statusline")
  sl.setup({
    use_icons = true,
    content = {
      active = function()
        local mode, mode_hl = sl.section_mode({ trunc_width = 100 })
        local repo = sl.is_truncated(80) and "" or M.repo()
        local git = sl.section_git({ trunc_width = 40 })
        local diff = sl.section_diff({ trunc_width = 75 })
        local diagnostics = sl.section_diagnostics({ trunc_width = 75 })
        local filename = sl.section_filename({ trunc_width = 140 })
        local fileinfo = sl.section_fileinfo({ trunc_width = 120 })
        local search = sl.section_searchcount({ trunc_width = 60 })
        if search ~= "" then search = "[" .. search .. "]" end
        local location = "%l:%v"
        return sl.combine_groups({
          { hl = mode_hl, strings = { mode } },
          { hl = "MiniStatuslineDevinfo", strings = { repo, git, diff, diagnostics } },
          "%<",
          { hl = "MiniStatuslineFilename", strings = { filename } },
          "%=",
          { hl = "MiniStatuslineFileinfo", strings = { fileinfo } },
          { hl = mode_hl, strings = { search, location } },
        })
      end,
    },
  })
end

return M
