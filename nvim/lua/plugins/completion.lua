return {
  {
    "saghen/blink.cmp",
    version = "^1", -- release tags ship a prebuilt fuzzy matcher
    opts = {
      -- VS Code style: Enter or Tab accepts, arrows/C-n/C-p move
      keymap = {
        preset = "enter",
        ["<Tab>"] = { "accept", "fallback" },
        ["<S-Tab>"] = { "fallback" },
      },
      completion = {
        list = { selection = { preselect = true, auto_insert = false } },
        menu = { border = "rounded", auto_show = true },
        documentation = { auto_show = true, auto_show_delay_ms = 300, window = { border = "rounded" } },
        accept = { auto_brackets = { enabled = true } },
      },
      signature = { enabled = true, window = { border = "rounded" } },
      -- No snippets: no snippet source, and snippet items from servers are dropped
      sources = {
        default = { "lsp", "path", "buffer" },
        providers = {
          lsp = {
            transform_items = function(_, items)
              local snippet = require("blink.cmp.types").CompletionItemKind.Snippet
              return vim.tbl_filter(function(item) return item.kind ~= snippet end, items)
            end,
          },
        },
      },
      fuzzy = { implementation = "prefer_rust_with_warning" },
    },
  },
}
