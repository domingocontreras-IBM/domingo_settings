-- Autosave like VS Code's "afterDelay": write 1s after the last change (also
-- while typing), and immediately when leaving the buffer or Neovim.
-- Writing never formats (see plugins/format.lua).
return {
  {
    "okuuva/auto-save.nvim",
    event = "VeryLazy",
    cmd = "ASToggle",
    keys = {
      { "<leader>ta", "<cmd>ASToggle<cr>", desc = "Toggle autosave" },
    },
    opts = {
      enabled = true,
      debounce_delay = 1000,
      trigger_events = {
        immediate_save = { "BufLeave", "FocusLost", "QuitPre", "VimSuspend" },
        defer_save = { "InsertLeave", "TextChanged", "TextChangedI" },
        cancel_deferred_save = {},
      },
      condition = function(buf) return require("config.autoreload").should_autosave(buf) end,
      write_all_buffers = false,
      noautocmd = false,
    },
  },
}
