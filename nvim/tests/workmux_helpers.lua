-- A throwaway world for test_dev_tmux.lua and test_workmux.lua: a private tmux
-- server (TMUX_TMPDIR, addressed by socket path), a temp HOME and XDG dirs, a
-- PATH built from scratch with a fake kiro-cli and uv first, and the pinned
-- workmux. Your real tmux server, ~/.config/workmux, ~/.kiro and kiro-cli are
-- never reachable. A second private server ("outer") plays the terminal: a
-- client attached from its pane is what dev-tmux and workmux switch.
local H = require("helpers")
local L = require("locks")
local W = {}

local real_home = vim.env.HOME
local real_data = vim.env.XDG_DATA_HOME or (real_home .. "/.local/share")

W.lock = vim.tbl_filter(function(e) return e.name == "workmux" end, L.bins(L.read(H.repo .. "/deps.lock")))[1]
W.dir = L.bin_dir(real_home, W.lock)

function W.installed() return vim.fn.executable(W.dir .. "/workmux") == 1 end

function W.require_workmux()
  if not W.installed() then MiniTest.skip(("workmux %s isn't installed: run ./install.sh"):format(W.lock.version)) end
end

local function write_exe(path, lines)
  vim.fn.writefile(lines, path)
  vim.uv.fs_chmod(path, tonumber("755", 8))
end

--- Build the world. opts.workmux = false leaves workmux off PATH.
function W.setup(opts)
  opts = opts or {}
  local id = string.format("%d", vim.uv.hrtime() % 1000000)
  vim.fn.mkdir("/tmp/v2wm-" .. id, "p")
  local base = vim.uv.fs_realpath("/tmp/v2wm-" .. id) -- short: tmux and nvim socket paths max out at 104 chars
  W.base = base
  W.home = base .. "/h"
  local tmux_dir = string.format("%s/tmux-%d", base, vim.uv.getuid())
  W.server = tmux_dir .. "/default"
  W.outer_server = base .. "/outer"
  W.sockdir = base .. "/s"
  W.fakebin = base .. "/fakebin"
  W.hooks = base .. "/hooks"
  local zdot, tools = base .. "/zdot", base .. "/tools"
  vim.fn.mkdir(tmux_dir, "p", tonumber("700", 8))
  for _, d in ipairs({ W.sockdir, W.fakebin, W.hooks, zdot, tools, W.home .. "/.config/workmux" }) do
    vim.fn.mkdir(d, "p")
  end
  vim.uv.fs_symlink(H.repo .. "/nvim", W.home .. "/.config/nvim")
  vim.uv.fs_symlink(H.repo .. "/workmux/config.yaml", W.home .. "/.config/workmux/config.yaml")
  -- only nvim and tmux from their folders: Homebrew's bin also holds the real kiro-cli
  for _, tool in ipairs({ "nvim", "tmux" }) do
    vim.uv.fs_symlink(vim.fn.exepath(tool), tools .. "/" .. tool)
  end

  -- fixtures/kiro-cli-hooks.c, compiled once per run
  local fake_kiro = H.tmp .. "/kiro-cli-hooks/kiro-cli"
  if vim.fn.executable(fake_kiro) == 0 then
    vim.fn.mkdir(vim.fs.dirname(fake_kiro), "p")
    H.sh({ "cc", "-o", fake_kiro, H.tests .. "/fixtures/kiro-cli-hooks.c" })
  end
  vim.uv.fs_symlink(fake_kiro, W.fakebin .. "/kiro-cli")
  write_exe(W.fakebin .. "/uv", {
    "#!/bin/sh",
    'echo "$* $PWD" >>"' .. base .. '/uv.calls"',
    'exit "$(cat "' .. base .. '/uv.exit" 2>/dev/null || echo 0)"',
  })

  local path = { W.fakebin, H.repo .. "/bin" }
  if opts.workmux ~= false then table.insert(path, W.dir) end
  vim.list_extend(path, { tools, "/usr/bin", "/bin" })
  W.path = table.concat(path, ":")
  vim.fn.writefile({ "path=(" .. table.concat(path, " ") .. ")", "PROMPT='%# '", "unset HISTFILE" }, zdot .. "/.zshrc")

  W.env = {
    TMUX_TMPDIR = base,
    ZDOTDIR = zdot,
    SHELL = "/bin/zsh",
    PATH = W.path,
    HOME = W.home,
    XDG_CONFIG_HOME = W.home .. "/.config",
    XDG_STATE_HOME = W.home .. "/.local/state",
    XDG_CACHE_HOME = W.home .. "/.cache",
    XDG_DATA_HOME = real_data, -- nvim's plugins and Mason tools
    WORKMUX_NO_UPDATE_CHECK = "1",
    NV_SOCKET_DIR = W.sockdir,
    KIRO_FAKE_HOOKS = W.hooks,
    NVIM_V2_TEST = "1",
  }
end

local function nvim_sockets() return vim.fn.glob(W.sockdir .. "/*.sock", true, true) end

function W.teardown()
  for _, sock in ipairs(nvim_sockets()) do
    vim.system({ "nvim", "--server", sock, "--remote-expr", "execute('qa!')" }):wait(5000)
  end
  pcall(W.outer, "kill-server")
  pcall(W.tmux, "kill-server")
  -- nvim writes its shada as it exits: wait for every nvim of this world
  -- (`nvim --listen <base>/s/...`) to be gone, so nothing lands after the delete.
  -- One still starting when the server died can miss its hangup: stop it.
  local function stragglers()
    return vim.trim(vim.system({ "pgrep", "-f", "--", W.base .. "/" }, { text = true }):wait().stdout or "") ~= ""
  end
  if not pcall(W.wait_for, function() return not stragglers() end, 3000, "nvims to exit") then
    vim.system({ "pkill", "-f", "--", W.base .. "/" }):wait()
    pcall(W.wait_for, function() return not stragglers() end, 3000, "nvims to stop")
  end
  vim.fn.delete(W.base, "rf")
  W.base, W.home, W.server, W.outer_server, W.sockdir, W.env = nil, nil, nil, nil, nil, nil
end

--- Run a command in the world (no TMUX or TMUX_PANE); assert success, return stdout.
function W.run(cmd, opts)
  return H.sh(
    vim.list_extend({ "env", "-u", "TMUX", "-u", "TMUX_PANE" }, cmd),
    vim.tbl_extend("force", { env = W.env }, opts or {})
  )
end

--- Same, but return the vim.system result instead of failing.
function W.try(cmd, opts)
  return vim
    .system(
      vim.list_extend({ "env", "-u", "TMUX", "-u", "TMUX_PANE" }, cmd),
      vim.tbl_extend("force", { text = true, env = W.env }, opts or {})
    )
    :wait(30000)
end

function W.tmux(...)
  return W.run(vim.list_extend({ "tmux", "-S", (assert(W.server, "no private tmux server")) }, { ... }))
end

function W.outer(...)
  return W.run(
    vim.list_extend({ "tmux", "-S", (assert(W.outer_server, "no private tmux server")), "-f", "/dev/null" }, { ... })
  )
end

function W.lines(s) return vim.split(vim.trim(s), "\n", { trimempty = true }) end

function W.wait_for(fn, timeout, what)
  local deadline = vim.uv.now() + (timeout or 10000)
  while vim.uv.now() < deadline do
    local ok, res = pcall(fn)
    if ok and res then return end
    vim.uv.sleep(100)
    vim.uv.update_time()
  end
  error("timed out waiting for " .. (what or "condition"), 2)
end

function W.sessions()
  local ok, out = pcall(W.tmux, "list-sessions", "-F", "#{session_name}")
  local names = ok and W.lines(out) or {}
  table.sort(names)
  return names
end

function W.clients() return W.lines(W.tmux("list-clients", "-F", "#{client_session}")) end

--- Panes of a session's first window, sorted kiro, nv, shell.
function W.panes(name)
  local out = {}
  local fmt = "#{pane_id}|#{pane_left}|#{pane_top}|#{pane_width}|#{pane_height}|#{pane_active}|"
    .. "#{pane_current_command}|#{pane_current_path}"
  for _, l in ipairs(W.lines(W.tmux("list-panes", "-t", "=" .. name .. ":", "-F", fmt))) do
    local f = vim.split(l, "|", { plain = true })
    table.insert(out, {
      id = f[1],
      left = tonumber(f[2]),
      top = tonumber(f[3]),
      width = tonumber(f[4]),
      height = tonumber(f[5]),
      active = f[6] == "1",
      cmd = f[7],
      path = f[8],
    })
  end
  table.sort(out, function(a, b) return a.left < b.left or (a.left == b.left and a.top < b.top) end)
  return out
end

function W.screen(pane) return W.tmux("capture-pane", "-p", "-J", "-t", pane) end

--- The nvim socket nv made for a checkout (or session) label, or "".
function W.socket(label) return vim.fn.glob(W.sockdir .. "/nvim-v2-" .. label .. "-*.sock", true, true)[1] or "" end

function W.remote_expr(label, expr)
  local res = vim.system({ "nvim", "--server", W.socket(label), "--remote-expr", expr }, { text = true }):wait(5000)
  return res.code == 0 and vim.trim(res.stdout) or nil
end

--- Wait for Kiro left, nv top right (its nvim listening for `label`), and a shell.
function W.wait_for_layout(name, label)
  W.wait_for(function() return #W.panes(name) == 3 end, 10000, "three panes in " .. name)
  local p = W.panes(name)
  W.wait_for(function() return W.screen(p[1].id):find("fake-kiro-cli cwd=", 1, true) end, 15000, "fake kiro-cli")
  W.wait_for(function() return W.remote_expr(label or name, "1") == "1" end, 20000, "nv's nvim")
  return W.panes(name)
end

--- A client attached to `name`, like a terminal you already have open in tmux.
function W.attach(name)
  W.outer(
    "new-session",
    "-d",
    "-s",
    "term",
    "-x",
    "200",
    "-y",
    "50",
    "env -u TMUX -u TMUX_PANE tmux attach -t '=" .. name .. "'"
  )
  W.wait_for(function() return vim.deep_equal(W.clients(), { name }) end, 10000, "client on " .. name)
end

--- Type `cmd` into a pane, answer each { prompt, keys } once its prompt shows,
--- and return cmd's exit code.
function W.type(target, cmd, answers)
  local marker = string.format("cmdexit%d", vim.uv.hrtime())
  W.tmux("send-keys", "-t", target, cmd .. "; echo " .. marker .. "=$?", "Enter")
  for _, a in ipairs(answers or {}) do
    W.wait_for(function() return W.screen(target):find(a[1], 1, true) end, 10000, "prompt " .. a[1])
    if a[2] ~= "" then W.tmux("send-keys", "-t", target, "-l", a[2]) end
    W.tmux("send-keys", "-t", target, "Enter")
  end
  W.wait_for(function() return W.screen(target):match(marker .. "=%d") end, 20000, cmd .. " to return")
  return W.screen(target):match(marker .. "=(%d+)")
end

--- A git repo named `name` (one commit, plus sub/ and b.txt).
function W.git_repo(name, files)
  local dir = H.git_repo(files)
  local named = W.base .. "/r/" .. name
  vim.fn.mkdir(W.base .. "/r", "p")
  vim.uv.fs_rename(dir, named)
  vim.fn.mkdir(named .. "/sub", "p")
  vim.fn.writefile({ "beta" }, named .. "/b.txt")
  return named
end

function W.worktree(repo, task) return W.home .. "/worktrees/" .. vim.fs.basename(repo) .. "/" .. task end

function W.worktrees(repo)
  local out = {}
  for _, l in ipairs(W.lines(W.run({ "git", "-C", repo, "worktree", "list", "--porcelain" }))) do
    local p = l:match("^worktree (.*)$")
    if p then table.insert(out, p) end
  end
  return out
end

return W
