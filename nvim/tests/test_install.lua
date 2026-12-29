-- install.sh, run against a throwaway $HOME so the real one is never touched.
local H = require("helpers")
local T = MiniTest.new_set()

local home, brew_dir, fixture_lock, tarball, tarball_sha

-- A fake `brew` that records calls: install.sh must never pin the real Homebrew.
local fake_brew = [[#!/bin/bash
dir="$(dirname "$0")"
echo "$*" >>"$dir/calls"
case "$1 $2" in
  "list --pinned") cat "$dir/pinned" 2>/dev/null || true ;;
  "list --versions") grep "^$3 " "$dir/installed" || exit 1 ;;
  pin*) echo "$2" >>"$dir/pinned" ;;
  *) exit 1 ;;
esac
]]

local function run_install(env)
  return vim
    .system({ "bash", H.repo .. "/install.sh" }, {
      text = true,
      env = vim.tbl_extend(
        "force",
        { HOME = home, BREW = brew_dir .. "/brew", PATH = brew_dir .. ":/usr/bin:/bin", DEPS_LOCK = fixture_lock },
        env or {}
      ),
    })
    :wait(60000)
end

local function install(env)
  local res = run_install(env)
  if res.code ~= 0 then error(("install.sh failed (%d)\n%s%s"):format(res.code, res.stdout, res.stderr), 2) end
  return res.stdout
end

-- deps.lock's brew lines plus a `bin workmux 9.9.9` line served from a local
-- file, so no case downloads anything.
local function write_lock(sha)
  local lines = vim.tbl_filter(function(l) return l:match("^brew ") end, vim.fn.readfile(H.repo .. "/deps.lock"))
  table.insert(lines, ("bin workmux 9.9.9 file://%s %s"):format(tarball, sha))
  vim.fn.writefile(lines, fixture_lock)
end

local function lock_brews()
  local out = {}
  for _, line in ipairs(vim.fn.readfile(H.repo .. "/deps.lock")) do
    local name, version = line:match("^brew (%S+) (%S+)$")
    if name then out[name] = version end
  end
  return out
end

local function brew_calls()
  return vim.fn.filereadable(brew_dir .. "/calls") == 1 and vim.fn.readfile(brew_dir .. "/calls") or {}
end

local function count(lines, text)
  return #vim.tbl_filter(function(l) return l:find(text, 1, true) ~= nil end, lines)
end

local function backups() return vim.fn.glob(home .. "/.domingo_settings-backup-*", true, true) end

T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      home = string.format("%s/home-%d", H.tmp, vim.uv.hrtime())
      vim.fn.mkdir(home, "p")
      vim.fn.writefile({ "export EDITOR=vi" }, home .. "/.zshrc")
      brew_dir = home .. "-brew"
      vim.fn.mkdir(brew_dir, "p")
      vim.fn.writefile(vim.split(fake_brew, "\n"), brew_dir .. "/brew")
      vim.uv.fs_chmod(brew_dir .. "/brew", tonumber("755", 8))
      local installed = {}
      for name, version in pairs(lock_brews()) do
        table.insert(installed, name .. " " .. version)
      end
      vim.fn.writefile(installed, brew_dir .. "/installed")
      local src = home .. "-src"
      vim.fn.mkdir(src, "p")
      vim.fn.writefile({ "#!/bin/sh", "echo 'workmux 9.9.9'" }, src .. "/workmux")
      vim.uv.fs_chmod(src .. "/workmux", tonumber("755", 8))
      tarball = home .. "-workmux.tgz"
      H.sh({ "tar", "-czf", tarball, "-C", src, "workmux" })
      tarball_sha = vim.split(H.sh({ "shasum", "-a", "256", tarball }), " ")[1]
      fixture_lock = home .. "-deps.lock"
      write_lock(tarball_sha)
    end,
  },
})

local function bin_dir() return home .. "/.local/share/domingo_settings/bin/workmux-9.9.9" end

T["installs a release binary from deps.lock into a versioned folder and links it"] = function()
  local out = install()
  H.neq(out:find("get  workmux 9.9.9", 1, true), nil)
  H.eq(vim.fn.executable(bin_dir() .. "/workmux"), 1)
  H.eq(vim.uv.fs_readlink(home .. "/.local/bin/workmux"), bin_dir() .. "/workmux")
  H.eq(vim.trim(H.sh({ home .. "/.local/bin/workmux", "--version" })), "workmux 9.9.9")
end

T["a second run keeps the installed binary without downloading"] = function()
  install()
  vim.fn.delete(tarball)
  local out = install()
  H.neq(out:find("ok   workmux 9.9.9", 1, true), nil)
  H.eq(vim.uv.fs_readlink(home .. "/.local/bin/workmux"), bin_dir() .. "/workmux")
end

T["a checksum mismatch installs nothing"] = function()
  local wrong = string.rep("0", 64)
  write_lock(wrong)
  local res = run_install()
  H.neq(res.code, 0)
  H.neq(res.stderr:find(("has sha256 %s, deps.lock says %s"):format(tarball_sha, wrong), 1, true), nil)
  H.eq(vim.uv.fs_stat(bin_dir()), nil)
  H.eq(vim.uv.fs_lstat(home .. "/.local/bin/workmux"), nil)
end

T["links nvim and tmux configs to this checkout"] = function()
  install()
  H.eq(vim.uv.fs_readlink(home .. "/.config/nvim"), H.repo .. "/nvim")
  H.eq(vim.uv.fs_readlink(home .. "/.tmux.conf"), H.repo .. "/tmux/.tmux.conf")
end

T["links the workmux config and the Kiro agent"] = function()
  install()
  H.eq(vim.uv.fs_readlink(home .. "/.config/workmux/config.yaml"), H.repo .. "/workmux/config.yaml")
  H.eq(vim.uv.fs_readlink(home .. "/.kiro/agents/workmux.json"), H.repo .. "/kiro/agents/workmux.json")
end

T["adds alias nvim=nv once and no nv.zsh source line, keeping what was there"] = function()
  install()
  install()
  local zshrc = vim.fn.readfile(home .. "/.zshrc")
  H.eq(zshrc[1], "export EDITOR=vi")
  H.eq(count(zshrc, "nv.zsh"), 0)
  H.eq(count(zshrc, "alias nvim=nv"), 1)
end

T["a .zshrc from an older install gets no second alias or PATH line"] = function()
  local old = {
    "export EDITOR=vi",
    "# domingo_settings: nv helper (open files in this tmux session's nvim)",
    '[[ -f "' .. H.repo .. '/bin/nv.zsh" ]] && source "' .. H.repo .. '/bin/nv.zsh"',
    "# domingo_settings: `nvim` reuses this tmux session's nvim (see nv above; plain nvim: `command nvim`)",
    "alias nvim=nv",
    "# domingo_settings: commands in ~/.local/bin (dev-tmux)",
    '[[ ":$PATH:" == *":$HOME/.local/bin:"* ]] || export PATH="$HOME/.local/bin:$PATH"',
  }
  vim.fn.writefile(old, home .. "/.zshrc")
  install()
  H.eq(vim.fn.readfile(home .. "/.zshrc"), old)
end

T["links dev-tmux and nv into ~/.local/bin"] = function()
  install()
  H.eq(vim.uv.fs_readlink(home .. "/.local/bin/dev-tmux"), H.repo .. "/bin/dev-tmux")
  H.eq(vim.uv.fs_readlink(home .. "/.local/bin/nv"), H.repo .. "/bin/nv")
end

T["a new shell finds dev-tmux and nv on PATH"] = function()
  install()
  H.eq(count(vim.fn.readfile(home .. "/.zshrc"), "# domingo_settings: commands in ~/.local/bin"), 1)
  local found = H.sh(
    { "zsh", "-fc", "source ~/.zshrc; whence -p dev-tmux nv" },
    { env = { HOME = home, PATH = "/usr/bin:/bin" } }
  )
  H.eq(vim.split(vim.trim(found), "\n"), { home .. "/.local/bin/dev-tmux", home .. "/.local/bin/nv" })
end

T["installs the fonts"] = function()
  install()
  for _, font in ipairs(vim.fn.glob(H.repo .. "/fonts/*.ttf", true, true)) do
    H.eq(vim.fn.filereadable(home .. "/Library/Fonts/" .. vim.fs.basename(font)), 1)
  end
end

T["running it again changes nothing"] = function()
  install()
  local zshrc = vim.fn.readfile(home .. "/.zshrc")
  install()
  H.eq(vim.fn.readfile(home .. "/.zshrc"), zshrc)
  H.eq(backups(), {})
end

T["pins every Homebrew package in deps.lock, once"] = function()
  install()
  install()
  local pins = vim.tbl_filter(function(c) return c:match("^pin ") end, brew_calls())
  table.sort(pins)
  local want = vim.tbl_map(function(name) return "pin " .. name end, vim.tbl_keys(lock_brews()))
  table.sort(want)
  H.eq(pins, want)
  for _, call in ipairs(brew_calls()) do
    H.eq({ call, call:match("^list %-%-") ~= nil or call:match("^pin ") ~= nil }, { call, true })
  end
end

T["warns about a version that differs from deps.lock and skips a missing package"] = function()
  local lock = lock_brews()
  vim.fn.writefile({ "tmux 9.9" }, brew_dir .. "/installed")
  local out = install()
  H.expect.no_equality(out:find("warn tmux is 9.9, deps.lock says " .. lock.tmux, 1, true), nil)
  H.expect.no_equality(out:find("skip fzf (not installed: brew install fzf)", 1, true), nil)
end

T["skips the Homebrew pins when brew isn't on PATH"] = function()
  local out = install({ BREW = "brew", PATH = "/usr/bin:/bin" })
  H.expect.no_equality(out:find("skip Homebrew pins (no brew on PATH)", 1, true), nil)
  H.eq(brew_calls(), {})
end

T["backs up a file it replaces and writes a working restore.sh"] = function()
  vim.fn.writefile({ "set -g mouse off" }, home .. "/.tmux.conf")
  install()
  local dirs = backups()
  H.eq(#dirs, 1)
  H.eq(vim.fn.readfile(dirs[1] .. "/.tmux.conf"), { "set -g mouse off" })
  H.sh({ "bash", dirs[1] .. "/restore.sh" })
  H.eq(vim.uv.fs_readlink(home .. "/.tmux.conf"), nil)
  H.eq(vim.fn.readfile(home .. "/.tmux.conf"), { "set -g mouse off" })
end

return T
