return {
  {
    "saghen/blink.cmp",
    version = "^1", -- release tags ship a prebuilt fuzzy matcher
    opts = {
      -- With nothing preselected, Enter falls back to a newline until an item is picked
      keymap = {
        preset = "enter",
        ["<Tab>"] = { "select_and_accept", "fallback" },
        ["<S-Tab>"] = { "fallback" },
      },
      completion = {
        list = { selection = { preselect = false, auto_insert = false } },
        menu = { border = "rounded", auto_show = true },
        documentation = { auto_show = true, auto_show_delay_ms = 300, window = { border = "rounded" } },
        accept = { auto_brackets = { enabled = true } },
      },
      signature = { enabled = true, window = { border = "rounded" } },
      -- No snippets: no snippet source, and snippet items from servers are dropped
      sources = {
        default = { "lsp", "path", "buffer" },
        per_filetype = {
          markdown = { "lsp", "path" },
          text = { "lsp", "path" },
          gitcommit = { "lsp", "path" },
          octo = { "lsp", "path" },
        },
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
