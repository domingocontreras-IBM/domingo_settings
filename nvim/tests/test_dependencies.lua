-- Every Homebrew dependency is installed at its deps.lock version and pinned,
-- and CI's actions and tool versions are pinned too. A missing tool (e.g.
-- ripgrep) otherwise shows up as subtle behavior changes, like the file picker
-- listing gitignored files.
local H = require("helpers")
local L = require("locks")
local T = MiniTest.new_set()

local lock = L.read(H.repo .. "/deps.lock")

local function brew_line(file)
  for _, line in ipairs(vim.fn.readfile(H.repo .. "/" .. file)) do
    local pkgs = line:match("^brew install ([^#]+)")
    if pkgs then
      local out = vim.split(vim.trim(pkgs), "%s+")
      table.sort(out)
      return out
    end
  end
  error("no `brew install` line in " .. file)
end

local function lock_names()
  local out = vim.tbl_map(function(e) return e.name end, L.brews(lock))
  table.sort(out)
  return out
end

local binaries = { neovim = "nvim", ripgrep = "rg" }

T["every brew dependency and git are on PATH"] = function()
  local missing = {}
  for _, pkg in ipairs(brew_line("DEPENDENCIES.md")) do
    local bin = binaries[pkg] or pkg
    if vim.fn.executable(bin) == 0 then table.insert(missing, pkg) end
  end
  if vim.fn.executable("git") == 0 then table.insert(missing, "git (xcode-select --install)") end
  H.eq(missing, {})
end

T["neovim is 0.12 or newer"] = function() H.eq(vim.fn.has("nvim-0.12"), 1) end

T["deps.lock, DEPENDENCIES.md and README.md list the same Homebrew packages"] = function()
  H.eq({ "DEPENDENCIES.md", brew_line("DEPENDENCIES.md") }, { "DEPENDENCIES.md", lock_names() })
  H.eq({ "README.md", brew_line("README.md") }, { "README.md", lock_names() })
end

T["every deps.lock line is a known kind with all its fields"] = function()
  local bad = {}
  for _, e in ipairs(lock) do
    if L.kinds[e.kind] ~= #e.fields then
      table.insert(
        bad,
        ("deps.lock line %d: %q is not `brew <formula> <version>`"):format(e.line, table.concat(e.fields, " "))
      )
    end
  end
  H.eq(bad, {})
end

T["Homebrew packages are at their deps.lock versions and pinned"] = function()
  local installed, pinned = L.brew_state(lock_names())
  H.eq(L.brew_problems(lock, installed, pinned), {})
end

T["drift messages name the package, both versions, and the fix"] = function()
  local entries = {
    { kind = "brew", name = "tmux", version = "3.7c" },
    { kind = "brew", name = "fzf", version = "0.74.5" },
    { kind = "brew", name = "gh", version = "2.101.0" },
    { kind = "brew", name = "node", version = "26.8.2" },
  }
  local installed = { tmux = { "3.8a" }, gh = { "2.101.0" }, node = { "26.8.2", "26.9.0" } }
  H.eq(L.brew_problems(entries, installed, { tmux = true, node = true }), {
    "tmux: deps.lock has 3.7c, Homebrew has 3.8a. If you upgraded on purpose, run make lock; Homebrew can't go back to 3.7c.",
    "fzf: not installed. Run brew install fzf, then make lock if it isn't 0.74.5.",
    "gh: not pinned, so brew upgrade would move it. Run brew pin gh.",
    "node: several versions installed (26.8.2 26.9.0). Run brew cleanup node.",
  })
end

T["CI pins its actions to commits and uses the locked nvim and stylua"] = function()
  local problems = {}
  local brew_nvim
  for _, e in ipairs(lock) do
    if e.name == "neovim" then brew_nvim = "v" .. e.version:gsub("_%d+$", "") end
  end
  local mason = vim.json.decode(table.concat(vim.fn.readfile(H.repo .. "/nvim/mason-lock.json"), "\n"))
  for _, file in ipairs(vim.fn.glob(H.repo .. "/.github/workflows/*.yml", true, true)) do
    local name = vim.fs.basename(file)
    for n, line in ipairs(vim.fn.readfile(file)) do
      local uses = line:match("uses:%s*(%S+)")
      local sha = uses and uses:match("@(%x+)$")
      if uses and (not sha or #sha ~= 40) then
        table.insert(
          problems,
          ("%s:%d: %s is not pinned to a commit SHA (git ls-remote the tag)"):format(name, n, uses)
        )
      end
      local runs_on = line:match("runs%-on:%s*(%S+)")
      if runs_on and runs_on:match("%-latest$") then
        table.insert(problems, ("%s:%d: runs-on %s floats; name the image version"):format(name, n, runs_on))
      end
      local nvim = line:match("NVIM_VERSION:%s*(%S+)")
      if nvim and nvim ~= brew_nvim then
        table.insert(
          problems,
          ("%s:%d: NVIM_VERSION is %s, deps.lock neovim is %s. Set NVIM_VERSION: %s"):format(
            name,
            n,
            nvim,
            brew_nvim,
            brew_nvim
          )
        )
      end
      local stylua = line:match("STYLUA_VERSION:%s*(%S+)")
      if stylua and stylua ~= mason.tools.stylua then
        table.insert(
          problems,
          ("%s:%d: STYLUA_VERSION is %s, nvim/mason-lock.json stylua is %s. Set STYLUA_VERSION: %s"):format(
            name,
            n,
            stylua,
            mason.tools.stylua,
            mason.tools.stylua
          )
        )
      end
    end
  end
  H.eq(problems, {})
end

return T
