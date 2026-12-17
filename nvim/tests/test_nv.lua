-- bin/nv.zsh: one nvim per tmux session. Runs a private tmux server
-- (`tmux -L <name>`) so it never touches your real tmux sessions.
local H = require("helpers")
local T = MiniTest.new_set()

local server, dir, sockdir

local function tmux(...) return H.sh(vim.list_extend({ "tmux", "-L", server, "-f", "/dev/null" }, { ... })) end

local function nv_cmd(args)
  -- the shell a user would have: zsh with nv.zsh sourced
  return string.format(
    "zsh -fc %s",
    vim.fn.shellescape(
      string.format(
        "source %s; cd %s; nv %s; sleep 30",
        vim.fn.shellescape(H.repo .. "/bin/nv.zsh"),
        vim.fn.shellescape(dir),
        args
      )
    )
  )
end

local function socket() return sockdir .. "/nvim-v2-demo.sock" end

local function remote_expr(expr)
  local res = vim.system({ "nvim", "--server", socket(), "--remote-expr", expr }, { text = true }):wait()
  return res.code == 0 and vim.trim(res.stdout) or nil
end

local function wait_for(fn, timeout, what)
  local deadline = vim.uv.now() + (timeout or 10000)
  while vim.uv.now() < deadline do
    if fn() then return end
    vim.uv.sleep(100)
    vim.uv.update_time()
  end
  error("timed out waiting for " .. (what or "condition"))
end

local function nvim_pids()
  local res = vim.system({ "pgrep", "-f", "--", "nvim --listen " .. socket() }, { text = true }):wait()
  return vim.tbl_filter(function(l) return l ~= "" end, vim.split(res.stdout or "", "\n"))
end

-- Run a zsh -f script with nv.zsh sourced first; returns trimmed stdout.
local function zsh_with_nv(script, env)
  local source = "source " .. vim.fn.shellescape(H.repo .. "/bin/nv.zsh") .. "; "
  local res = vim.system({ "zsh", "-fc", source .. script }, { text = true, env = env }):wait()
  return vim.trim(res.stdout or "")
end

T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      server = "v2test" .. vim.uv.hrtime()
      dir = H.tmp .. "/nv-" .. vim.uv.hrtime()
      sockdir = "/tmp/v2nv-" .. (vim.uv.hrtime() % 1000000) -- short: socket paths max out at 104 chars
      vim.fn.mkdir(dir, "p")
      vim.fn.mkdir(sockdir, "p")
      vim.fn.writefile({ "alpha" }, dir .. "/a.txt")
      vim.fn.writefile({ "beta" }, dir .. "/b.txt")
    end,
    post_case = function()
      pcall(remote_expr, "execute('qa!')")
      pcall(tmux, "kill-server")
      vim.fn.delete(sockdir, "rf")
    end,
  },
})

local env = function()
  return {
    "-e",
    "NVIM_V2_TEST=1",
    "-e",
    "NV_SOCKET_DIR=" .. sockdir,
    "-e",
    "XDG_STATE_HOME=" .. H.tmp .. "/state",
  }
end

T["first nv starts nvim listening on the session socket"] = function()
  tmux(
    unpack(
      vim.list_extend(
        { "new-session", "-d", "-s", "demo", "-x", "160", "-y", "40" },
        vim.list_extend(env(), { nv_cmd("a.txt") })
      )
    )
  )
  wait_for(function() return remote_expr("1") == "1" end, 15000, "nvim socket")
  H.eq(remote_expr("expand('%:t')"), "a.txt")
end

T["second nv opens the file in the same nvim and focuses its pane"] = function()
  tmux(
    unpack(
      vim.list_extend(
        { "new-session", "-d", "-s", "demo", "-x", "160", "-y", "40" },
        vim.list_extend(env(), { nv_cmd("a.txt") })
      )
    )
  )
  wait_for(function() return remote_expr("1") == "1" end, 15000, "nvim socket")
  local nvim_pane = remote_expr("get(g:, 'nv_tmux_pane', '')")
  H.expect.no_equality(nvim_pane, "")

  tmux(unpack(vim.list_extend({ "new-window", "-t", "demo" }, vim.list_extend(env(), { nv_cmd("b.txt") }))))
  wait_for(function() return remote_expr("bufnr('b.txt')") ~= "-1" end, 10000, "b.txt in the first nvim")

  H.eq(remote_expr("expand('%:t')"), "b.txt")
  H.eq(#nvim_pids(), 1) -- still a single nvim
  wait_for(
    function() return vim.trim(tmux("display-message", "-p", "-t", "demo", "#{pane_id}")) == nvim_pane end,
    5000,
    "focus on nvim pane"
  )
end

T["a stale socket from a crashed nvim is replaced"] = function()
  vim.fn.writefile({}, socket()) -- a leftover non-socket file at that path
  tmux(
    unpack(
      vim.list_extend(
        { "new-session", "-d", "-s", "demo", "-x", "160", "-y", "40" },
        vim.list_extend(env(), { nv_cmd("a.txt") })
      )
    )
  )
  wait_for(function() return remote_expr("1") == "1" end, 15000, "nvim socket")
end

T["outside tmux nv is plain nvim"] = function()
  local probe = [[+'lua io.stdout:write(vim.v.servername:find("nvim%-v2") and "shared" or "plain")']]
  H.eq(zsh_with_nv("unset TMUX; nv --headless -u NONE " .. probe .. " +qa"), "plain")
end

-- Long tmux session names must not produce a socket path over the macOS limit
T["socket path stays under the 104-char limit"] = function()
  local long_name = string.rep("very-long-session-name-", 6)
  local macos_tmpdir = "/var/folders/ab/" .. string.rep("x", 30) .. "/T/" -- same length as a real one
  local sock = zsh_with_nv("tmux() { print -r -- " .. long_name .. " }; TMUX=x; _nv_socket", { TMPDIR = macos_tmpdir })
  H.eq(#sock <= 104, true)
  H.expect.no_equality(sock:find("nvim-v2-", 1, true), nil)
end

return T
