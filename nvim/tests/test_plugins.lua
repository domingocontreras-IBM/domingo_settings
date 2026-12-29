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
    local head = lock[name] and git(p.dir, "rev-parse", "HEAD")
    if not lock[name] then
      table.insert(wrong, name .. ": not in lazy-lock.json")
    elseif head ~= lock[name].commit then
      table.insert(
        wrong,
        ("%s: lazy-lock.json has %s, installed %s. Run make bootstrap (or :Lazy restore)."):format(
          name,
          lock[name].commit,
          head
        )
      )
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

T["Mason tools are at their mason-lock.json versions"] = function()
  local problems = child.lua([[
    local tools = require("config.tools")
    local registry = require("mason-registry")
    local out = {}
    local want_source = "github:mason-org/mason-registry@" .. tools.lock.registry
    local sources = require("mason.settings").current.registries
    if #sources ~= 1 or sources[1] ~= want_source then
      table.insert(out, "Mason registries are " .. vim.inspect(sources) .. ", expected { " .. want_source .. " }")
    end
    local info = vim.fn.stdpath("data") .. "/mason/registries/github/mason-org/mason-registry/info.json"
    local ok, data = pcall(function() return vim.json.decode(table.concat(vim.fn.readfile(info), "\n")) end)
    local have = ok and data.version or "nothing"
    if have ~= tools.lock.registry then
      table.insert(out, ("Mason registry: mason-lock.json has %s, installed %s. Run make bootstrap."):format(tools.lock.registry, have))
    end
    for _, name in ipairs(tools.mason) do
      local want = tools.lock.tools[name]
      local got = registry.get_package(name):get_installed_version()
      if not want then
        table.insert(out, ("%s: in config/tools.lua but not in nvim/mason-lock.json. Add \"%s\": \"%s\"."):format(name, name, got or "<version>"))
      elseif got ~= want then
        table.insert(out, ("%s: mason-lock.json has %s, installed %s. Run make bootstrap to install %s, or set \"%s\" in nvim/mason-lock.json to keep it."):format(name, want, got or "nothing", want, got or want))
      end
    end
    for name in pairs(tools.lock.tools) do
      if not vim.tbl_contains(tools.mason, name) then
        table.insert(out, name .. ": in nvim/mason-lock.json but not in config/tools.lua. Remove it from the lock.")
      end
    end
    table.sort(out)
    return out
  ]])
  H.eq(problems, {})
end

T["treesitter parsers are at the revisions nvim-treesitter pins"] = function()
  local problems = child.lua([[
    local parsers = require("nvim-treesitter.parsers")
    local dir = vim.fn.stdpath("data") .. "/site/parser-info/"
    local out = {}
    for _, lang in ipairs(require("config.treesitter").parsers) do
      local want = parsers[lang] and parsers[lang].install_info and parsers[lang].install_info.revision
      local f = io.open(dir .. lang .. ".revision")
      local got = f and vim.trim(f:read("*a")) or "nothing"
      if f then f:close() end
      if not want then
        table.insert(out, lang .. ": nvim-treesitter has no fixed revision for it, so it would track a branch")
      elseif got ~= want then
        table.insert(out, ("%s: nvim-treesitter pins %s, installed %s. Run make bootstrap."):format(lang, want, got))
      end
    end
    return out
  ]])
  H.eq(problems, {})
end

T["codediff's diff library matches the plugin version"] = function()
  local dir = plugins()["codediff.nvim"].dir
  local version = vim.trim(vim.fn.readfile(dir .. "/VERSION")[1])
  local want = ("libvscode_diff_%s.dylib"):format(version)
  local found = vim.tbl_map(vim.fs.basename, vim.fn.glob(dir .. "/libvscode_diff_*.dylib", true, true))
  local problems = {}
  if not vim.tbl_contains(found, want) then
    table.insert(
      problems,
      ("codediff.nvim %s needs %s, found %s. Run make bootstrap."):format(
        version,
        want,
        #found > 0 and table.concat(found, ", ") or "nothing"
      )
    )
  end
  H.eq(problems, {})
end

T["make bootstrap moves parsers at an old revision to the pinned one"] = function()
  local calls = child.lua([[
    local ts = require("nvim-treesitter")
    local calls = {}
    local function record(name)
      return function(langs)
        table.insert(calls, { name, #langs })
        return { wait = function() end }
      end
    end
    ts.install, ts.update = record("install"), record("update")
    require("config.treesitter").install_sync()
    return calls
  ]])
  local n = #child.lua_get("require('config.treesitter').parsers")
  H.eq(calls, { { "install", n }, { "update", n } })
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
