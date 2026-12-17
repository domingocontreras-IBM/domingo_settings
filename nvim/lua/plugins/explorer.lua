-- neo-tree side panel, toggled with <leader>n. Keys inside the tree mirror the
-- Kiro IDE explorer keybindings (a/d/r/y/x/p, h/l, v to open to the side).
return {
  {
    "nvim-neo-tree/neo-tree.nvim",
    version = "^3",
    dependencies = { "nvim-lua/plenary.nvim", "MunifTanjim/nui.nvim", "nvim-mini/mini.nvim" },
    lazy = false, -- so `nvim .` opens the tree instead of netrw
    keys = {
      { "<leader>n", "<cmd>Neotree toggle left<cr>", desc = "Toggle file explorer" },
      { "<leader>N", "<cmd>Neotree reveal left<cr>", desc = "Reveal current file in explorer" },
    },
    opts = {
      close_if_last_window = true,
      popup_border_style = "rounded",
      enable_git_status = true,
      enable_diagnostics = true,
      window = {
        position = "left",
        width = 34,
        mappings = {
          ["<space>"] = "none", -- leave <leader> alone inside the tree
          ["l"] = "open",
          ["h"] = "close_node",
          ["<cr>"] = "open",
          ["v"] = "open_vsplit",
          ["s"] = "open_vsplit",
          ["S"] = "open_split",
          ["a"] = { "add", config = { show_path = "relative" } },
          ["A"] = "add_directory",
          ["d"] = "delete",
          ["r"] = "rename",
          ["y"] = "copy_to_clipboard",
          ["x"] = "cut_to_clipboard",
          ["p"] = "paste_from_clipboard",
          ["P"] = { "toggle_preview", config = { use_float = true } },
          ["R"] = "refresh",
          ["H"] = "toggle_hidden",
          ["?"] = "show_help",
        },
      },
      filesystem = {
        follow_current_file = { enabled = true, leave_dirs_open = true },
        use_libuv_file_watcher = true, -- new files from Kiro or the shell show up immediately
        hijack_netrw_behavior = "open_default",
        group_empty_dirs = false,
        filtered_items = {
          visible = true, -- anything "hidden" is still shown, just dimmed
          hide_dotfiles = false,
          hide_gitignored = false, -- shown, dimmed by NeoTreeGitIgnored
          never_show = { ".git", ".DS_Store" },
        },
      },
      default_component_configs = {
        indent = { with_expanders = true },
        git_status = {
          symbols = {
            added = "A",
            modified = "M",
            deleted = "D",
            renamed = "R",
            untracked = "U",
            ignored = "",
            unstaged = "",
            staged = "",
            conflict = "!",
          },
        },
      },
    },
  },
}
