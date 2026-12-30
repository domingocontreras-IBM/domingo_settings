-- bin/nv: one nvim per git checkout. Runs a private tmux server
-- (`tmux -L <name>`) so it never touches your real tmux sessions.
local H = require("helpers")

local nv = H.repo .. "/bin/nv"
local server, sockdir, base

local function tmux(...) return H.sh(vim.list_extend({ "tmux", "-L", server, "-f", "/dev/null" }, { ... })) end

-- A pane that runs nv by its path, with no ~/.zshrc, then stays open.
local function nv_cmd(dir, args)
  return "zsh -fc "
    .. vim.fn.shellescape(
      string.format("cd %s; %s %s; sleep 30", vim.fn.shellescape(dir), vim.fn.shellescape(nv), args or "")
    )
end

local function env()
  return { "-e", "NVIM_V2_TEST=1", "-e", "NV_SOCKET_DIR=" .. sockdir, "-e", "XDG_STATE_HOME=" .. H.tmp .. "/state" }
end

local function session(name, cmd)
  tmux(
    unpack(
      vim.list_extend({ "new-session", "-d", "-s", name, "-x", "160", "-y", "40" }, vim.list_extend(env(), { cmd }))
    )
  )
end

local function sockets()
  local out = vim.tbl_map(vim.fs.basename, vim.fn.glob(sockdir .. "/nvim-v2-*.sock", true, true))
  table.sort(out)
  return out
end

local function remote_expr(sock, expr)
  local res = vim.system({ "nvim", "--server", sock, "--remote-expr", expr }, { text = true }):wait(5000)
  return res.code == 0 and vim.trim(res.stdout) or nil
end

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

-- Wait until `n` nvims listen in sockdir; returns their socket paths, sorted.
local function wait_for_nvims(n)
  wait_for(function()
    local live = vim.tbl_filter(function(s) return remote_expr(sockdir .. "/" .. s, "1") == "1" end, sockets())
    return #live == n and #sockets() == n
  end, 20000, n .. " nvim(s)")
  return vim.tbl_map(function(s) return sockdir .. "/" .. s end, sockets())
end

local function nvim_pids(sock)
  local res = vim.system({ "pgrep", "-f", "--", "nvim --listen " .. sock }, { text = true }):wait()
  return vim.tbl_filter(function(l) return l ~= "" end, vim.split(res.stdout or "", "\n"))
end

local function git_repo(name)
  local dir = H.git_repo()
  local named = string.format("%s/nv-repos-%d/%s", H.tmp, vim.uv.hrtime(), name)
  vim.fn.mkdir(vim.fs.dirname(named), "p")
  vim.uv.fs_rename(dir, named)
  vim.fn.mkdir(named .. "/sub", "p")
  vim.fn.writefile({ "alpha" }, named .. "/a.txt")
  vim.fn.writefile({ "beta" }, named .. "/sub/b.txt")
  return named
end

-- The socket nv would start nvim on, from a fake nvim that prints its arguments.
-- `opts.session` is the tmux session a fake tmux reports; opts.env adds variables.
local function socket_for(dir, opts)
  opts = opts or {}
  local fake = base .. "/fakebin"
  vim.fn.mkdir(fake, "p")
  vim.fn.writefile({ "#!/bin/sh", "printf '%s\\n' \"$@\"" }, fake .. "/nvim")
  vim.fn.writefile({ "#!/bin/sh", 'echo "$FAKE_TMUX_SESSION"' }, fake .. "/tmux")
  vim.uv.fs_chmod(fake .. "/nvim", tonumber("755", 8))
  vim.uv.fs_chmod(fake .. "/tmux", tonumber("755", 8))
  local res = vim
    .system({ nv }, {
      cwd = dir,
      text = true,
      env = vim.tbl_extend("force", {
        PATH = fake .. ":/usr/bin:/bin",
        TMUX = "fake",
        FAKE_TMUX_SESSION = opts.session or "s1",
        NV_SOCKET_DIR = sockdir,
      }, opts.env or {}),
    })
    :wait(5000)
  local args = vim.split(res.stdout or "", "\n", { trimempty = true })
  H.eq(args[1], "--listen")
  return args[2]
end

local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      server = "v2test" .. vim.uv.hrtime()
      base = string.format("%s/nv-%d", H.tmp, vim.uv.hrtime())
      sockdir = "/tmp/v2nv-" .. (vim.uv.hrtime() % 1000000) -- short: socket paths max out at 104 chars
      vim.fn.mkdir(base, "p")
      vim.fn.mkdir(sockdir, "p")
    end,
    post_case = function()
      for _, s in ipairs(sockets()) do
        pcall(remote_expr, sockdir .. "/" .. s, "execute('qa!')")
      end
      pcall(tmux, "kill-server")
      vim.fn.delete(sockdir, "rf")
    end,
  },
})

T["first nv in a git repo starts nvim on the checkout's socket"] = function()
  local repo = git_repo("demo")
  session("demo", nv_cmd(repo, "a.txt"))
  local sock = wait_for_nvims(1)[1]
  H.expect.no_equality(vim.fs.basename(sock):match("^nvim%-v2%-demo%-%x%x%x%x%x%x%x%x%.sock$"), nil)
  H.eq(remote_expr(sock, "expand('%:t')"), "a.txt")
end

T["second nv in the same checkout opens the file in the same nvim and focuses its pane"] = function()
  local repo = git_repo("demo")
  session("demo", nv_cmd(repo, "a.txt"))
  local sock = wait_for_nvims(1)[1]
  local nvim_pane = remote_expr(sock, "get(g:, 'nv_tmux_pane', '')")
  H.neq(nvim_pane, "")
  vim.system({ "tmux", "-L", server, "-C", "attach", "-t", "=demo" }, { stdin = true })
  wait_for(function() return vim.trim(tmux("list-clients", "-F", "#{client_session}")) == "demo" end, 5000, "client")

  tmux(
    unpack(vim.list_extend({ "new-window", "-t", "demo" }, vim.list_extend(env(), { nv_cmd(repo .. "/sub", "b.txt") })))
  )
  wait_for(function() return remote_expr(sock, "bufnr('b.txt')") ~= "-1" end, 10000, "b.txt in the first nvim")

  H.eq(remote_expr(sock, "expand('%:t')"), "b.txt")
  H.eq(#nvim_pids(sock), 1)
  H.eq(#sockets(), 1)
  wait_for(
    function() return vim.trim(tmux("display-message", "-p", "-t", "demo", "#{pane_id}")) == nvim_pane end,
    5000,
    "focus on nvim pane"
  )
end

T["two worktrees of one repo get two nvims"] = function()
  local repo = git_repo("demo")
  local wt = vim.fs.dirname(repo) .. "/wt2"
  H.sh({ "git", "-C", repo, "worktree", "add", "-q", "-b", "wt2", wt })
  session("demo", nv_cmd(repo, "a.txt"))
  wait_for_nvims(1)
  tmux(unpack(vim.list_extend({ "split-window", "-t", "demo" }, vim.list_extend(env(), { nv_cmd(wt, "a.txt") }))))
  local socks = wait_for_nvims(2)
  H.expect.no_equality(vim.fs.basename(socks[1]):match("^nvim%-v2%-demo%-"), nil)
  H.expect.no_equality(vim.fs.basename(socks[2]):match("^nvim%-v2%-wt2%-"), nil)
  H.eq(remote_expr(socks[2], "getcwd()"), wt)
end

T["nv in another session switches the client to the checkout's nvim"] = function()
  local repo = git_repo("demo")
  session("A", nv_cmd(repo, "a.txt"))
  local sock = wait_for_nvims(1)[1]
  local nvim_pane = remote_expr(sock, "get(g:, 'nv_tmux_pane', '')")
  session("B", "zsh -f")
  -- a control-mode client stands in for a terminal attached to B
  vim.system({ "tmux", "-L", server, "-C", "attach", "-t", "=B" }, { stdin = true })
  local function client() return vim.trim(tmux("list-clients", "-F", "#{client_session}")) end
  wait_for(function() return client() == "B" end, 5000, "client on B")

  tmux(
    "send-keys",
    "-t",
    "=B:",
    string.format("cd %s && %s sub/b.txt", vim.fn.shellescape(repo), vim.fn.shellescape(nv)),
    "Enter"
  )
  wait_for(function() return remote_expr(sock, "expand('%:t')") == "b.txt" end, 10000, "b.txt in A's nvim")
  wait_for(function() return client() == "A" end, 5000, "client on A")
  H.eq(vim.trim(tmux("display-message", "-p", "-t", "=A:", "#{pane_id}")), nvim_pane)
  H.eq(#sockets(), 1)
end

T["nv in a pane nobody is looking at opens the file but leaves the client where it is"] = function()
  local repo = git_repo("demo")
  session("A", nv_cmd(repo, "a.txt"))
  local sock = wait_for_nvims(1)[1]
  session("B", "zsh -f")
  vim.system({ "tmux", "-L", server, "-C", "attach", "-t", "=B" }, { stdin = true })
  local function client() return vim.trim(tmux("list-clients", "-F", "#{client_session}")) end
  wait_for(function() return client() == "B" end, 5000, "client on B")

  local args = vim.list_extend({ "split-window", "-d", "-P", "-F", "#{pane_id}", "-t", "=B:" }, env())
  local hidden = vim.trim(tmux(unpack(vim.list_extend(args, { nv_cmd(repo, "sub/b.txt") }))))
  wait_for(function() return remote_expr(sock, "expand('%:t')") == "b.txt" end, 10000, "b.txt in A's nvim")
  wait_for(
    function() return tmux("capture-pane", "-p", "-t", hidden):find("nvim is in tmux session A", 1, true) end,
    5000,
    "nv's note"
  )
  H.eq(client(), "B")

  args = vim.list_extend({ "new-window", "-d", "-P", "-F", "#{pane_id}", "-t", "=B:" }, env())
  local background = vim.trim(tmux(unpack(vim.list_extend(args, { nv_cmd(repo, "a.txt") }))))
  wait_for(function() return remote_expr(sock, "expand('%:t')") == "a.txt" end, 10000, "a.txt in A's nvim")
  wait_for(
    function() return tmux("capture-pane", "-p", "-t", background):find("nvim is in tmux session A", 1, true) end,
    5000,
    "nv's note from a background window"
  )
  H.eq(client(), "B")
  H.eq(#sockets(), 1)
end

T["nv in a session no terminal shows doesn't change another session's window"] = function()
  local repo = git_repo("demo")
  session("A", nv_cmd(repo, "a.txt"))
  local sock = wait_for_nvims(1)[1]
  tmux(unpack(vim.list_extend({ "new-window", "-t", "=A:" }, vim.list_extend(env(), { "zsh -f" }))))
  vim.system({ "tmux", "-L", server, "-C", "attach", "-t", "=A" }, { stdin = true })
  local function client() return vim.trim(tmux("list-clients", "-F", "#{client_session}")) end
  wait_for(function() return client() == "A" end, 5000, "client on A")
  local function window() return vim.trim(tmux("display-message", "-p", "-t", "=A:", "#{window_index}")) end
  local shown = window()

  session("B", nv_cmd(repo, "sub/b.txt"))
  wait_for(function() return remote_expr(sock, "expand('%:t')") == "b.txt" end, 10000, "b.txt in A's nvim")
  wait_for(
    function() return tmux("capture-pane", "-p", "-t", "=B:"):find("nvim is in tmux session A", 1, true) end,
    5000,
    "nv's note"
  )
  H.eq({ client(), window() }, { "A", shown })
end

T["long, similar repo names don't share an nvim"] = function()
  local prefix = "a-very-long-repository-name-that-"
  local one, two = git_repo(prefix .. "one"), git_repo(prefix .. "two")
  local a, b = socket_for(one), socket_for(two)
  H.neq(a, b)
  H.eq(socket_for(one .. "/sub"), a)
end

T["outside a git repo, one nvim per tmux session"] = function()
  local dir = base .. "/plain"
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ "alpha" }, dir .. "/a.txt")
  vim.fn.writefile({ "beta" }, dir .. "/b.txt")
  session("one", nv_cmd(dir, "a.txt"))
  wait_for_nvims(1)
  session("two", nv_cmd(dir, "a.txt"))
  local socks = wait_for_nvims(2)
  H.expect.no_equality(vim.fs.basename(socks[1]):match("^nvim%-v2%-one%-%x+%.sock$"), nil)
  H.expect.no_equality(vim.fs.basename(socks[2]):match("^nvim%-v2%-two%-%x+%.sock$"), nil)

  tmux(unpack(vim.list_extend({ "new-window", "-t", "one" }, vim.list_extend(env(), { nv_cmd(dir, "b.txt") }))))
  wait_for(function() return remote_expr(socks[1], "expand('%:t')") == "b.txt" end, 10000, "b.txt in one's nvim")
  H.eq(#sockets(), 2)
end

T["a stale socket file is replaced"] = function()
  local repo = git_repo("demo")
  local sock = socket_for(repo)
  vim.fn.writefile({}, sock) -- a leftover non-socket file at that path
  session("demo", nv_cmd(repo, "a.txt"))
  H.eq(wait_for_nvims(1), { sock })
end

T["the socket path stays under the 104-character limit"] = function()
  local repo = git_repo(string.rep("very-long-repo-name-", 4))
  local macos_tmpdir = "/var/folders/ab/" .. string.rep("x", 30) .. "/T/" -- same length as a real one
  local sock = socket_for(repo, { env = { NV_SOCKET_DIR = "", TMPDIR = macos_tmpdir } })
  H.eq(vim.startswith(sock, macos_tmpdir .. "nvim-v2-very-long-repo-name-very-"), true)
  H.eq(#sock <= 104, true)
  local fallback = socket_for(repo, { env = { NV_SOCKET_DIR = "/tmp/" .. string.rep("d", 80) } })
  H.eq(vim.startswith(fallback, "/tmp/nvim-v2-"), true)
  H.eq(#fallback <= 104, true)
end

T["works without ~/.zshrc"] = function()
  local repo = git_repo("demo")
  session("demo", "/bin/sh -c " .. vim.fn.shellescape(string.format("cd '%s' && '%s' a.txt; sleep 30", repo, nv)))
  local sock = wait_for_nvims(1)[1]
  H.eq(remote_expr(sock, "expand('%:t')"), "a.txt")
end

T["outside tmux nv is plain nvim"] = function()
  local probe = [[+lua io.stdout:write(vim.v.servername:find("nvim%-v2") and "shared" or "plain")]]
  local res = vim
    .system({ "env", "-u", "TMUX", nv, "--headless", "-u", "NONE", probe, "+qa" }, { text = true })
    :wait(10000)
  H.eq(vim.trim(res.stdout), "plain")
end

return T
