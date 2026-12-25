-- bin/dev-tmux: Kiro on the left half, nv top right, a shell bottom right.
-- TMUX_TMPDIR points at a throwaway folder, so dev-tmux's own `tmux` calls
-- reach a private server, never your real sessions. The tests address that
-- server by its socket path, never by the "default" label your real server
-- uses. A second private server ("outer") plays the terminal: a client
-- attached from its pane is what dev-tmux attaches or switches.
local H = require("helpers")

local bin = H.repo .. "/bin"
local base, sockdir, server, outer_server, env

local function run(cmd) return H.sh(cmd, { env = env }) end
local function tmux(...)
  return run(vim.list_extend({ "tmux", "-S", (assert(server, "no private tmux server")) }, { ... }))
end
local function outer(...)
  return run(
    vim.list_extend({ "tmux", "-S", (assert(outer_server, "no private tmux server")), "-f", "/dev/null" }, { ... })
  )
end
local function lines(s) return vim.split(vim.trim(s), "\n", { trimempty = true }) end

local function wait_for(fn, timeout, what)
  local deadline = vim.uv.now() + (timeout or 10000)
  while vim.uv.now() < deadline do
    local ok, res = pcall(fn)
    if ok and res then return end
    vim.uv.sleep(100)
    vim.uv.update_time()
  end
  error("timed out waiting for " .. (what or "condition"), 2)
end

local function sessions()
  local ok, out = pcall(tmux, "list-sessions", "-F", "#{session_name}")
  local names = ok and lines(out) or {}
  table.sort(names)
  return names
end

local function clients() return lines(tmux("list-clients", "-F", "#{client_session}")) end

local function panes(name)
  local out = {}
  local fmt = "#{pane_id}|#{pane_left}|#{pane_top}|#{pane_width}|#{pane_height}|#{pane_active}|"
    .. "#{pane_current_command}|#{pane_current_path}"
  for _, l in ipairs(lines(tmux("list-panes", "-t", "=" .. name .. ":", "-F", fmt))) do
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
  return out -- kiro, nv, shell
end

local function screen(pane) return tmux("capture-pane", "-p", "-J", "-t", pane) end

local function socket(name) return sockdir .. "/nvim-v2-" .. name .. ".sock" end

local function remote_expr(name, expr)
  local res = vim.system({ "nvim", "--server", socket(name), "--remote-expr", expr }, { text = true }):wait()
  return res.code == 0 and vim.trim(res.stdout) or nil
end

local function wait_for_layout(name)
  wait_for(function() return #panes(name) == 3 end, 10000, "three panes in " .. name)
  local p = panes(name)
  wait_for(function() return screen(p[1].id):find("fake-kiro-cli cwd=", 1, true) end, 15000, "fake kiro-cli")
  wait_for(function() return remote_expr(name, "1") == "1" end, 20000, "nv's nvim")
  return panes(name)
end

-- A client attached to "home", like a terminal you already have open in tmux.
local function attach_home()
  outer("new-session", "-d", "-s", "term", "-x", "200", "-y", "50", "env -u TMUX -u TMUX_PANE tmux attach -t '=home'")
  wait_for(function() return vim.deep_equal(clients(), { "home" }) end, 10000, "client on home")
end

-- Type dev-tmux into home's pane, as you would from inside tmux.
local function dev_tmux_inside(dir, args)
  local marker = string.format("devtmuxexit%d", vim.uv.hrtime())
  tmux(
    "send-keys",
    "-t",
    "=home:",
    string.format("cd %s && dev-tmux %s; echo %s=$?", vim.fn.shellescape(dir), args or "", marker),
    "Enter"
  )
  wait_for(function() return screen("=home:"):match(marker .. "=%d") end, 10000, "dev-tmux to return")
  return screen("=home:"):match(marker .. "=(%d+)")
end

-- Run dev-tmux in a terminal that isn't inside tmux: no TMUX, no ~/.zshrc.
local function dev_tmux_outside(dir, args)
  local script = string.format(
    "cd %s && %s %s; echo outside-exit=$?; sleep 60",
    vim.fn.shellescape(dir),
    vim.fn.shellescape(bin .. "/dev-tmux"),
    args or ""
  )
  outer(
    "new-session",
    "-d",
    "-s",
    "term",
    "-x",
    "200",
    "-y",
    "50",
    "env -u TMUX -u TMUX_PANE zsh -fc " .. vim.fn.shellescape(script)
  )
end

local function git_repo(name)
  local dir = H.git_repo()
  local named = vim.fs.dirname(dir) .. "/" .. name
  vim.uv.fs_rename(dir, named)
  vim.fn.mkdir(named .. "/sub", "p")
  vim.fn.writefile({ "beta" }, named .. "/b.txt")
  return named
end

local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      local id = string.format("%d", vim.uv.hrtime() % 1000000)
      base = "/tmp/v2dt-" .. id -- short: tmux and nvim socket paths max out at 104 chars
      local tmux_dir = string.format("%s/tmux-%d", base, vim.uv.getuid())
      server = tmux_dir .. "/default"
      outer_server = base .. "/outer"
      sockdir = base .. "/s"
      local zdot = base .. "/zdot"
      local fakebin = base .. "/fakebin"
      env = {
        TMUX = "",
        TMUX_PANE = "",
        TMUX_TMPDIR = base,
        ZDOTDIR = zdot,
        SHELL = "/bin/zsh",
        NV_SOCKET_DIR = sockdir,
        NVIM_V2_TEST = "1",
      }
      vim.fn.mkdir(tmux_dir, "p", tonumber("700", 8))
      for _, d in ipairs({ sockdir, zdot, fakebin }) do
        vim.fn.mkdir(d, "p")
      end
      vim.fn.writefile({
        "#!/bin/sh",
        'echo "fake-kiro-cli cwd=$PWD"',
        "read -r _",
      }, fakebin .. "/kiro-cli")
      vim.uv.fs_chmod(fakebin .. "/kiro-cli", tonumber("755", 8))
      -- the shell a user would have: nv sourced, dev-tmux and kiro-cli on PATH
      vim.fn.writefile({
        "path=(" .. fakebin .. " " .. bin .. " $path)",
        "source " .. H.repo .. "/bin/nv.zsh",
        "PROMPT='%# '",
      }, zdot .. "/.zshrc")
      tmux("-f", H.repo .. "/tmux/.tmux.conf", "new-session", "-d", "-s", "home", "-x", "200", "-y", "50")
    end,
    post_case = function()
      for _, sock in ipairs(vim.fn.glob(sockdir .. "/*.sock", true, true)) do
        vim.system({ "nvim", "--server", sock, "--remote-expr", "execute('qa!')" }):wait()
      end
      pcall(outer, "kill-server")
      pcall(tmux, "kill-server")
      vim.fn.delete(base, "rf")
      base, sockdir, server, outer_server, env = nil, nil, nil, nil, nil
    end,
  },
})

T["opens Kiro on the left half, nv top right and a shell bottom right"] = function()
  local repo = git_repo("layout")
  attach_home()
  H.eq(dev_tmux_inside(repo), "0")
  local kiro, nv, shell = unpack(wait_for_layout("layout"))
  local width = tonumber(vim.trim(tmux("display-message", "-p", "-t", "=layout:", "#{window_width}")))
  H.eq(kiro.left, 0)
  H.eq(math.abs(kiro.width - width / 2) <= 1, true)
  H.eq({ nv.left, nv.top }, { kiro.width + 1, 0 })
  H.eq({ shell.left, shell.top > 0 }, { nv.left, true })
  H.eq(nv.height > shell.height, true) -- about 60/40
  H.eq(nv.cmd, "nvim")
  H.eq(shell.cmd, "zsh")
  H.eq(screen(kiro.id):find("fake-kiro-cli cwd=" .. repo, 1, true) ~= nil, true)
end

T["inside tmux the layout fits the terminal, not the pane dev-tmux ran in"] = function()
  local repo = git_repo("small")
  attach_home()
  tmux("split-window", "-h", "-l", "60", "-t", "=home:")
  tmux("split-window", "-v", "-l", "15", "-t", "=home:")
  H.eq(dev_tmux_inside(repo), "0")
  local kiro, _, shell = unpack(wait_for_layout("small"))
  local size = lines(tmux("display-message", "-p", "-t", "=small:", "#{window_width}\n#{window_height}"))
  local width, height = tonumber(size[1]), tonumber(size[2])
  H.eq(math.abs(kiro.width - width / 2) <= 1, true)
  H.eq(math.abs(shell.height - height * 0.4) <= 1, true)
end

T["focus starts on the Kiro pane"] = function()
  local repo = git_repo("focus")
  attach_home()
  dev_tmux_inside(repo)
  local kiro = wait_for_layout("focus")[1]
  H.eq(kiro.active, true)
  H.eq(vim.trim(tmux("display-message", "-p", "-t", "=focus:", "#{pane_id}")), kiro.id)
end

T["every pane starts in the repo root, even from a subfolder"] = function()
  local repo = git_repo("rooted")
  attach_home()
  dev_tmux_inside(repo .. "/sub")
  for _, p in ipairs(wait_for_layout("rooted")) do
    H.eq(p.path, repo)
  end
end

T["inside tmux it switches to the new session instead of nesting"] = function()
  local repo = git_repo("inside")
  attach_home()
  H.eq(dev_tmux_inside(repo), "0")
  wait_for_layout("inside")
  H.eq(clients(), { "inside" })
  H.eq(sessions(), { "home", "inside" })
  H.eq(vim.trim(tmux("display-message", "-p", "-t", "=home:", "#{pane_current_command}")), "zsh")
end

T["outside tmux it creates the session and attaches to it"] = function()
  local repo = git_repo("outside")
  dev_tmux_outside(repo)
  wait_for(function() return vim.deep_equal(clients(), { "outside" }) end, 10000, "client on outside")
  wait_for_layout("outside")
  H.eq(sessions(), { "home", "outside" })
end

T["running it again goes back to the session instead of making another"] = function()
  local repo = git_repo("again")
  attach_home()
  dev_tmux_inside(repo)
  local first = wait_for_layout("again")
  local client = vim.trim(tmux("list-clients", "-F", "#{client_name}"))
  tmux("switch-client", "-c", client, "-t", "=home")
  wait_for(function() return vim.deep_equal(clients(), { "home" }) end, 5000, "back on home")
  H.eq(dev_tmux_inside(repo), "0")
  wait_for(function() return vim.deep_equal(clients(), { "again" }) end, 5000, "client on again")
  H.eq(sessions(), { "again", "home" })
  H.eq(vim.tbl_map(function(p) return p.id end, panes("again")), vim.tbl_map(function(p) return p.id end, first))
  H.eq(#lines(tmux("list-windows", "-t", "=again:")), 1)
end

T["a session whose name only starts with the repo name is not reused"] = function()
  local repo = git_repo("api")
  tmux("new-session", "-d", "-s", "api-old")
  attach_home()
  dev_tmux_inside(repo)
  wait_for(function() return vim.deep_equal(clients(), { "api" }) end, 5000, "client on api")
  H.eq(sessions(), { "api", "api-old", "home" })
end

T["outside a git repo the session is named after the folder, made safe for tmux"] = function()
  local dir = base .. "/plain folder.v2"
  vim.fn.mkdir(dir, "p")
  dir = vim.uv.fs_realpath(dir)
  attach_home()
  H.eq(dev_tmux_inside(dir), "0")
  wait_for_layout("plain_folder_v2")
  H.eq(clients(), { "plain_folder_v2" })
  H.eq(panes("plain_folder_v2")[3].path, dir)
end

T["a # in the folder path is not read as a tmux format"] = function()
  vim.fn.mkdir(base .. "/hash#dir", "p") -- where the panes would land if ## were read as a format
  local dir = base .. "/hash##dir"
  vim.fn.mkdir(dir, "p")
  dir = vim.uv.fs_realpath(dir)
  attach_home()
  H.eq(dev_tmux_inside(dir), "0")
  for _, p in ipairs(wait_for_layout("hash__dir")) do
    H.eq(p.path, dir)
  end
end

T["takes a folder argument"] = function()
  local repo = git_repo("argument")
  attach_home()
  H.eq(dev_tmux_inside(base, vim.fn.shellescape(repo)), "0")
  wait_for_layout("argument")
  H.eq(clients(), { "argument" })
end

T["quitting Kiro or nvim leaves a working shell in that pane"] = function()
  local repo = git_repo("shells")
  attach_home()
  dev_tmux_inside(repo)
  local kiro, nv = unpack(wait_for_layout("shells"))
  tmux("send-keys", "-t", kiro.id, "Enter") -- the fake kiro-cli exits on Enter
  remote_expr("shells", "execute('qa!')")
  for _, id in ipairs({ kiro.id, nv.id }) do
    wait_for(
      function() return vim.trim(tmux("display-message", "-p", "-t", id, "#{pane_current_command}")) == "zsh" end,
      5000,
      "shell in " .. id
    )
    tmux("send-keys", "-t", id, "echo still-$((20 + 22))", "Enter")
    wait_for(function() return screen(id):find("still-42", 1, true) end, 5000, "shell answers in " .. id)
  end
end

T["nv in the bottom pane opens files in the top-right nvim"] = function()
  local repo = git_repo("editor")
  attach_home()
  dev_tmux_inside(repo)
  local _, nv, shell = unpack(wait_for_layout("editor"))
  H.eq(remote_expr("editor", "get(g:, 'nv_tmux_pane', '')"), nv.id)
  tmux("send-keys", "-t", shell.id, "nv b.txt", "Enter")
  wait_for(function() return remote_expr("editor", "expand('%:t')") == "b.txt" end, 10000, "b.txt in nv's nvim")
  wait_for(function() return panes("editor")[2].active end, 5000, "focus on the nv pane")
  H.eq(panes("editor")[3].cmd, "zsh") -- no second nvim
end

T["rejects a missing folder and extra arguments"] = function()
  local function call(...)
    return vim.system(vim.list_extend({ bin .. "/dev-tmux" }, { ... }), { text = true, env = env }):wait()
  end
  local missing = call(base .. "/nope")
  H.eq({ missing.code, vim.trim(missing.stderr) }, { 1, "dev-tmux: not a directory: " .. base .. "/nope" })
  local extra = call("a", "b")
  H.eq({ extra.code, vim.trim(extra.stderr) }, { 2, "usage: dev-tmux [dir]" })
  H.eq(sessions(), { "home" })
end

return T
