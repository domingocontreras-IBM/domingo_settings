-- fzf-lua: files, grep, buffers, command palette. "telescope" profile gives
-- the floating window with a scrollable list and a code preview.
local function fzf(cmd, opts)
  return function() require("fzf-lua")[cmd](opts) end
end

return {
  {
    "ibhagwan/fzf-lua",
    dependencies = { "nvim-mini/mini.nvim" },
    event = "VeryLazy", -- loads right after startup so it can take over vim.ui.select
    cmd = "FzfLua",
    keys = {
      { "<leader>ff", fzf("files"), desc = "Find files" },
      { "<leader>fg", fzf("live_grep"), desc = "Search text in project" },
      { "<leader>fw", fzf("grep_cword"), desc = "Search word under cursor" },
      { "<leader>fw", fzf("grep_visual"), mode = "v", desc = "Search selection" },
      { "<leader>fb", fzf("buffers"), desc = "Find open tabs (buffers)" },
      { "<leader>fr", fzf("oldfiles", { cwd_only = true }), desc = "Recent files (this project)" },
      { "<leader>f/", fzf("blines"), desc = "Search lines in this file" },
      { "<leader>fp", fzf("commands"), desc = "Command palette" },
      { "<leader>fk", fzf("keymaps"), desc = "Search keymaps" },
      { "<leader>fh", fzf("helptags"), desc = "Search help" },
      { "<leader>fd", fzf("diagnostics_document"), desc = "Diagnostics in this file" },
      { "<leader>fD", fzf("diagnostics_workspace"), desc = "Diagnostics in project" },
      { "<leader>fs", fzf("lsp_document_symbols"), desc = "Symbols in this file" },
      { "<leader>fS", fzf("lsp_live_workspace_symbols"), desc = "Symbols in project" },
      { "<leader>fR", fzf("resume"), desc = "Resume last search" },
      -- LSP lists in the picker (scroll results with a preview)
      {
        "<leader>gr",
        fzf("lsp_references", { ignore_current_line = true, includeDeclaration = false }),
        desc = "Find references (usages)",
      },
      { "<leader>gi", fzf("lsp_implementations"), desc = "Go to implementation" },
    },
    opts = {
      "telescope",
      fzf_colors = true, -- take colors from the colorscheme
      winopts = { height = 0.85, width = 0.85, preview = { layout = "horizontal", horizontal = "right:55%" } },
      files = {
        -- dotfiles included, .gitignored files and .git excluded (like VS Code's Cmd+P)
        rg_opts = [[--color=never --hidden --files -g "!.git"]],
        fd_opts = [[--color=never --hidden --type f --type l --exclude .git]],
      },
      grep = {
        rg_opts = [[--column --line-number --no-heading --color=always --smart-case --hidden -g "!.git" --max-columns=4096 -e]],
      },
      lsp = { jump1 = true },
    },
    config = function(_, opts)
      local fzf_lua = require("fzf-lua")
      fzf_lua.setup(opts)
      fzf_lua.register_ui_select() -- code actions and other choices use the picker
    end,
  },
}
