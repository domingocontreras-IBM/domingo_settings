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
    local ok = L.kinds[e.kind] == #e.fields
    if ok and e.kind == "bin" then
      ok = vim.startswith(e.url, "https://") and e.sha256:match("^" .. string.rep("%x", 64) .. "$") ~= nil
    end
    if not ok then
      table.insert(
        bad,
        ("deps.lock line %d: %q is not `brew <formula> <version>` or `bin <name> <version> <https-url> <sha256>`"):format(
          e.line,
          table.concat(e.fields, " ")
        )
      )
    end
  end
  H.eq(bad, {})
end

T["release binaries are installed at their deps.lock versions"] = function()
  H.eq(L.bin_problems(lock, vim.env.HOME), {})
end

T["release binary drift messages name the binary, the versions, and the fix"] = function()
  local e = { kind = "bin", name = "workmux", version = "0.1.290" }
  local function fake_home(version, link_to)
    local home = string.format("%s/drift-home-%d", H.tmp, vim.uv.hrtime())
    local dir = L.bin_dir(home, e)
    vim.fn.mkdir(dir, "p")
    vim.fn.mkdir(home .. "/.local/bin", "p")
    vim.fn.writefile({ "#!/bin/sh", "echo 'workmux " .. version .. "'" }, dir .. "/workmux")
    vim.uv.fs_chmod(dir .. "/workmux", tonumber("755", 8))
    if link_to then vim.uv.fs_symlink(link_to(home, dir), home .. "/.local/bin/workmux") end
    return home
  end
  H.eq(L.bin_problems({ e }, fake_home("0.1.290")), { "workmux: not installed. Run ./install.sh." })

  local other
  local wrong_link = fake_home("0.1.290", function(home)
    other = home .. "/elsewhere/workmux"
    vim.fn.mkdir(vim.fs.dirname(other), "p")
    vim.fn.writefile({ "#!/bin/sh" }, other)
    return other
  end)
  H.eq(L.bin_problems({ e }, wrong_link), {
    ("workmux: ~/.local/bin/workmux points to %s, not workmux-0.1.290. Run ./install.sh."):format(
      vim.uv.fs_realpath(other)
    ),
  })

  local updated = fake_home("0.2.0", function(_, dir) return dir .. "/workmux" end)
  H.eq(L.bin_problems({ e }, updated), {
    'workmux: --version says "workmux 0.2.0", deps.lock has 0.1.290. Run ./install.sh, and don\'t use workmux update.',
  })
  H.eq(L.bin_problems({ e }, fake_home("0.1.290", function(_, dir) return dir .. "/workmux" end)), {})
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
