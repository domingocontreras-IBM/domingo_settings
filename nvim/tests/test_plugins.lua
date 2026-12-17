-- Plugin pinning: what's installed matches lazy-lock.json, plugins with
-- release tags are on a release, and anything tracking a branch is listed here
-- on purpose (adding a new plugin forces a decision).
local H = require("helpers")
local child = H.new_child()
local T = H.new_set(child)

-- Plugins without release tags: they track their default branch and are held
-- at an exact commit by lazy-lock.json.
local tracks_branch = {
  ["auto-save.nvim"] = true,
  ["fzf-lua"] = true,
  ["mason-tool-installer.nvim"] = true,
  ["nui.nvim"] = true,
  ["nvim-lint"] = true,
  ["nvim-treesitter"] = true, -- `main` branch (0.12 rewrite)
  ["octo.nvim"] = true,
  ["plenary.nvim"] = true,
  ["vim-tmux-navigator"] = true,
}

local function plugins()
  return child.lua([[
    local out = {}
    for name, p in pairs(require("lazy.core.config").plugins) do
      out[name] = { dir = p.dir, version = p.version or false, branch = p.branch or false }
    end
    return out
  ]])
end

local function git(dir, ...) return vim.trim(H.sh(vim.list_extend({ "git", "-C", dir }, { ... }))) end

T["every plugin is at its lazy-lock.json commit"] = function()
  local lock = vim.json.decode(table.concat(vim.fn.readfile(H.repo .. "/nvim/lazy-lock.json"), "\n"))
  local wrong = {}
  for name, p in pairs(plugins()) do
    if not lock[name] then
      table.insert(wrong, name .. ": not in lazy-lock.json")
    elseif git(p.dir, "rev-parse", "HEAD") ~= lock[name].commit then
      table.insert(wrong, name .. ": installed commit differs from lazy-lock.json (run :Lazy restore)")
    end
  end
  for name in pairs(lock) do
    if not plugins()[name] then table.insert(wrong, name .. ": in lazy-lock.json but not configured") end
  end
  table.sort(wrong)
  H.eq(wrong, {})
end

T["plugins with release tags are pinned to a release"] = function()
  local problems = {}
  for name, p in pairs(plugins()) do
    if p.version then
      local tag = vim
        .system({ "git", "-C", p.dir, "describe", "--tags", "--exact-match", "HEAD" }, { text = true })
        :wait()
      if tag.code ~= 0 then table.insert(problems, name .. " (" .. p.version .. "): HEAD is not a release tag") end
    elseif not tracks_branch[name] and name ~= "lazy.nvim" then
      table.insert(problems, name .. ": no version pin and not in the tracks_branch list")
    end
  end
  table.sort(problems)
  H.eq(problems, {})
end

T["lazy.nvim itself is on a release"] = function()
  local dir = plugins()["lazy.nvim"].dir
  local tag = vim.system({ "git", "-C", dir, "describe", "--tags", "--exact-match", "HEAD" }, { text = true }):wait()
  H.eq(tag.code, 0)
end

T["the old config's replaced plugins are gone"] = function()
  local gone = {
    "Comment.nvim",
    "nvim-cmp",
    "LuaSnip",
    "none-ls.nvim",
    "telescope.nvim",
    "nvim-tmux-navigation",
    "lualine.nvim",
    "catppuccin",
  }
  local installed = plugins()
  for _, name in ipairs(gone) do
    H.eq({ name, installed[name] }, { name, nil })
  end
end

return T
