-- bin/dev-tmux: Kiro on the left half, nv top right, a shell bottom right, and
-- new worktree sessions through workmux. Everything runs in the throwaway world
-- of workmux_helpers.lua: a private tmux server, a temp HOME, and fakes for
-- kiro-cli and uv.
local H = require("helpers")
local W = require("workmux_helpers")

local bin = H.repo .. "/bin"
local tmux, panes, screen, wait_for = W.tmux, W.panes, W.screen, W.wait_for

local prompt = "New worktree (n) or attach (a)? [n]"

-- Type dev-tmux into home's pane, as you would from inside tmux.
local function dev_tmux_inside(dir, args, answers)
  return W.type("=home:", string.format("cd %s && dev-tmux %s", vim.fn.shellescape(dir), args or ""), answers)
end

-- Run dev-tmux in a terminal that isn't inside tmux: no TMUX, no ~/.zshrc.
local function dev_tmux_outside(dir, args)
  local script = string.format(
    "cd %s && %s %s; echo outside-exit=$?; sleep 60",
    vim.fn.shellescape(dir),
    vim.fn.shellescape(bin .. "/dev-tmux"),
    args or ""
  )
  W.outer(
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

local function call(...) return W.try(vim.list_extend({ bin .. "/dev-tmux" }, { ... })) end

local function pane_ids(name)
  return vim.tbl_map(function(p) return p.id end, panes(name))
end

-- dev-tmux in `repo`, then the client back on home.
local function first_session(repo)
  W.attach("home")
  H.eq(dev_tmux_inside(repo), "0")
  local name = vim.fs.basename(repo)
  W.wait_for_layout(name)
  local client = vim.trim(tmux("list-clients", "-F", "#{client_name}"))
  tmux("switch-client", "-c", client, "-t", "=home")
  wait_for(function() return vim.deep_equal(W.clients(), { "home" }) end, 5000, "back on home")
  return pane_ids(name)
end

local function start(opts)
  W.setup(opts)
  tmux("-f", H.repo .. "/tmux/.tmux.conf", "new-session", "-d", "-s", "home", "-x", "200", "-y", "50")
end

local T = MiniTest.new_set({
  hooks = {
    pre_case = function() start() end,
    post_case = W.teardown,
  },
})

T["opens Kiro on the left half, nv top right and a shell bottom right"] = function()
  local repo = W.git_repo("layout")
  W.attach("home")
  H.eq(dev_tmux_inside(repo), "0")
  local kiro, nv, shell = unpack(W.wait_for_layout("layout"))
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
  local repo = W.git_repo("small")
  W.attach("home")
  tmux("split-window", "-h", "-l", "60", "-t", "=home:")
  tmux("split-window", "-v", "-l", "15", "-t", "=home:")
  H.eq(dev_tmux_inside(repo), "0")
  local kiro, _, shell = unpack(W.wait_for_layout("small"))
  local size = W.lines(tmux("display-message", "-p", "-t", "=small:", "#{window_width}\n#{window_height}"))
  local width, height = tonumber(size[1]), tonumber(size[2])
  H.eq(math.abs(kiro.width - width / 2) <= 1, true)
  H.eq(math.abs(shell.height - height * 0.4) <= 1, true)
end

T["focus starts on the Kiro pane"] = function()
  local repo = W.git_repo("focus")
  W.attach("home")
  dev_tmux_inside(repo)
  local kiro = W.wait_for_layout("focus")[1]
  H.eq(kiro.active, true)
  H.eq(vim.trim(tmux("display-message", "-p", "-t", "=focus:", "#{pane_id}")), kiro.id)
end

T["every pane starts in the repo root, even from a subfolder"] = function()
  local repo = W.git_repo("rooted")
  W.attach("home")
  dev_tmux_inside(repo .. "/sub")
  for _, p in ipairs(W.wait_for_layout("rooted")) do
    H.eq(p.path, repo)
  end
end

T["inside tmux it switches to the new session instead of nesting"] = function()
  local repo = W.git_repo("inside")
  W.attach("home")
  H.eq(dev_tmux_inside(repo), "0")
  W.wait_for_layout("inside")
  H.eq(W.clients(), { "inside" })
  H.eq(W.sessions(), { "home", "inside" })
  H.eq(vim.trim(tmux("display-message", "-p", "-t", "=home:", "#{pane_current_command}")), "zsh")
end

T["outside tmux it creates the session and attaches to it"] = function()
  local repo = W.git_repo("outside")
  dev_tmux_outside(repo)
  wait_for(function() return vim.deep_equal(W.clients(), { "outside" }) end, 10000, "client on outside")
  W.wait_for_layout("outside")
  H.eq(W.sessions(), { "home", "outside" })
end

T["answering a attaches to the existing session"] = function()
  W.require_workmux()
  local repo = W.git_repo("again")
  local first = first_session(repo)
  H.eq(dev_tmux_inside(repo, "", { { prompt, "a" } }), "0")
  H.neq(screen("=home:"):find("again already has a tmux session.", 1, true), nil)
  wait_for(function() return vim.deep_equal(W.clients(), { "again" }) end, 5000, "client on again")
  H.eq(W.sessions(), { "again", "home" })
  H.eq(pane_ids("again"), first)
  H.eq(#W.lines(tmux("list-windows", "-t", "=again:")), 1)
end

T["Enter and a task name open a new worktree session"] = function()
  W.require_workmux()
  local repo = W.git_repo("fresh")
  local first = first_session(repo)
  H.eq(dev_tmux_inside(repo, "", { { prompt, "" }, { "Task name:", "t1" } }), "0")
  wait_for(function() return vim.deep_equal(W.clients(), { "wm-t1" }) end, 10000, "client on wm-t1")
  W.wait_for_layout("wm-t1", "t1")
  H.eq(W.sessions(), { "fresh", "home", "wm-t1" })
  H.eq(pane_ids("fresh"), first)
  H.neq(W.socket("t1"), W.socket("fresh"))
  for _, p in ipairs(panes("wm-t1")) do
    H.eq(p.path, W.worktree(repo, "t1"))
  end
end

T["dev-tmux new <task> skips the question"] = function()
  W.require_workmux()
  local repo = W.git_repo("skip")
  first_session(repo)
  H.eq(dev_tmux_inside(repo, "new t2"), "0")
  wait_for(function() return vim.deep_equal(W.clients(), { "wm-t2" }) end, 10000, "client on wm-t2")
  H.eq(screen("=home:"):find(prompt, 1, true), nil)
  H.eq(W.sessions(), { "home", "skip", "wm-t2" })
end

T["dev-tmux new <task> outside tmux attaches to the worktree session"] = function()
  W.require_workmux()
  local repo = W.git_repo("away")
  dev_tmux_outside(repo, "new t2")
  wait_for(function() return vim.deep_equal(W.clients(), { "wm-t2" }) end, 15000, "client on wm-t2")
  W.wait_for_layout("wm-t2", "t2")
  H.eq(W.sessions(), { "away", "home", "wm-t2" })
end

T["dev-tmux new creates the main session first when there is none"] = function()
  W.require_workmux()
  local repo = W.git_repo("nomain")
  W.attach("home")
  H.eq(dev_tmux_inside(repo, "new t3"), "0")
  wait_for(function() return vim.deep_equal(W.clients(), { "wm-t3" }) end, 10000, "client on wm-t3")
  H.eq(W.sessions(), { "home", "nomain", "wm-t3" })
  W.wait_for_layout("nomain")
end

T["inside a worktree, dev-tmux works on the main checkout"] = function()
  W.require_workmux()
  local repo = W.git_repo("mainco")
  W.attach("home")
  H.eq(dev_tmux_inside(repo, "new t1"), "0")
  wait_for(function() return vim.deep_equal(W.clients(), { "wm-t1" }) end, 10000, "client on wm-t1")
  local shell = W.wait_for_layout("wm-t1", "t1")[3]
  H.eq(W.type(shell.id, "dev-tmux", { { prompt, "a" } }), "0")
  wait_for(function() return vim.deep_equal(W.clients(), { "mainco" }) end, 5000, "client on mainco")

  local client = vim.trim(tmux("list-clients", "-F", "#{client_name}"))
  tmux("switch-client", "-c", client, "-t", "=wm-t1")
  wait_for(function() return vim.deep_equal(W.clients(), { "wm-t1" }) end, 5000, "client back on wm-t1")
  tmux("kill-session", "-t", "=mainco")
  W.wait_for(function() return not W.remote_expr("mainco", "1") end, 5000, "mainco's nvim to exit")
  H.eq(W.type(shell.id, "dev-tmux"), "0")
  wait_for(function() return vim.deep_equal(W.clients(), { "mainco" }) end, 5000, "client on a new mainco")
  H.eq(W.sessions(), { "home", "mainco", "wm-t1" })
  for _, p in ipairs(W.wait_for_layout("mainco")) do
    H.eq(p.path, repo)
  end
end

T["rejects bad task names and an empty one"] = function()
  W.require_workmux()
  local repo = W.git_repo("names")
  first_session(repo)
  local spaced = W.try({ bin .. "/dev-tmux", "new", "a b" }, { cwd = repo })
  H.eq({ spaced.code, vim.trim(spaced.stderr) }, { 2, "dev-tmux: task names use letters, digits, - and _" })
  H.eq(dev_tmux_inside(repo, "", { { prompt, "n" }, { "Task name:", "feat/x" } }), "2")
  H.neq(screen("=home:"):find("dev-tmux: task names use letters, digits, - and _", 1, true), nil)
  tmux("send-keys", "-t", "=home:", "clear", "Enter")
  H.eq(dev_tmux_inside(repo, "", { { prompt, "" }, { "Task name:", "" } }), "1")
  H.neq(screen("=home:"):find("dev-tmux: no task name", 1, true), nil)
  local empty = W.try({ bin .. "/dev-tmux", "new", "" }, { cwd = repo })
  H.eq({ empty.code, vim.trim(empty.stderr) }, { 1, "dev-tmux: no task name" })
  H.eq(dev_tmux_inside(repo, "", { { prompt, "x" } }), "2")
  H.eq(W.sessions(), { "home", "names" })
  H.eq(W.worktrees(repo), { repo })
end

T["without workmux it attaches as before"] = function()
  W.teardown()
  start({ workmux = false })
  local repo = W.git_repo("nowm")
  local first = first_session(repo)
  H.eq(dev_tmux_inside(repo), "0")
  wait_for(function() return vim.deep_equal(W.clients(), { "nowm" }) end, 5000, "client on nowm")
  H.neq(screen("=home:"):find("dev-tmux: workmux isn't installed (run ./install.sh); attaching", 1, true), nil)
  H.eq(screen("=home:"):find(prompt, 1, true), nil)
  H.eq(pane_ids("nowm"), first)
  H.eq(W.sessions(), { "home", "nowm" })
end

T["a session whose name only starts with the repo name is not reused"] = function()
  local repo = W.git_repo("api")
  tmux("new-session", "-d", "-s", "api-old")
  W.attach("home")
  dev_tmux_inside(repo)
  wait_for(function() return vim.deep_equal(W.clients(), { "api" }) end, 5000, "client on api")
  H.eq(W.sessions(), { "api", "api-old", "home" })
end

T["outside a git repo the session is named after the folder, made safe for tmux"] = function()
  local dir = W.base .. "/plain folder.v2"
  vim.fn.mkdir(dir, "p")
  W.attach("home")
  H.eq(dev_tmux_inside(dir), "0")
  W.wait_for_layout("plain_folder_v2")
  H.eq(W.clients(), { "plain_folder_v2" })
  H.eq(panes("plain_folder_v2")[3].path, dir)

  local client = vim.trim(tmux("list-clients", "-F", "#{client_name}"))
  tmux("switch-client", "-c", client, "-t", "=home")
  wait_for(function() return vim.deep_equal(W.clients(), { "home" }) end, 5000, "back on home")
  H.eq(dev_tmux_inside(dir), "0") -- no worktree question outside git
  wait_for(function() return vim.deep_equal(W.clients(), { "plain_folder_v2" }) end, 5000, "client on plain_folder_v2")
  H.eq(screen("=home:"):find(prompt, 1, true), nil)
end

T["dev-tmux new outside a git repo opens nothing"] = function()
  W.require_workmux()
  local dir = W.base .. "/plain"
  vim.fn.mkdir(dir, "p")
  local res = W.try({ bin .. "/dev-tmux", "new", "t1" }, { cwd = dir })
  H.eq(W.sessions(), { "home" })
  H.eq({ res.code, vim.trim(res.stderr) }, { 1, "dev-tmux: new needs a git repo" })
end

T["the layout's nv leaves you in the new session when the repo's nvim is in another one"] = function()
  local repo = W.git_repo("busy")
  W.attach("home")
  tmux("send-keys", "-t", "=home:", "cd " .. vim.fn.shellescape(repo) .. " && nv", "Enter")
  wait_for(function() return W.remote_expr("busy", "1") == "1" end, 20000, "nvim in home")
  tmux("new-window", "-t", "=home:")
  H.eq(dev_tmux_inside(repo), "0")
  local nv = W.wait_for_layout("busy")[2]
  wait_for(function() return screen(nv.id):find("nvim is in tmux session home", 1, true) end, 10000, "nv's note")
  H.eq(W.clients(), { "busy" })
end

T["a # in the folder path is not read as a tmux format"] = function()
  vim.fn.mkdir(W.base .. "/hash#dir", "p") -- where the panes would land if ## were read as a format
  local dir = W.base .. "/hash##dir"
  vim.fn.mkdir(dir, "p")
  W.attach("home")
  H.eq(dev_tmux_inside(dir), "0")
  for _, p in ipairs(W.wait_for_layout("hash__dir")) do
    H.eq(p.path, dir)
  end
end

T["takes a folder argument"] = function()
  local repo = W.git_repo("argument")
  W.attach("home")
  H.eq(dev_tmux_inside(W.base, vim.fn.shellescape(repo)), "0")
  W.wait_for_layout("argument")
  H.eq(W.clients(), { "argument" })
end

T["quitting Kiro or nvim leaves a working shell in that pane"] = function()
  local repo = W.git_repo("shells")
  W.attach("home")
  dev_tmux_inside(repo)
  local kiro, nv = unpack(W.wait_for_layout("shells"))
  tmux("send-keys", "-t", kiro.id, "Enter") -- the fake kiro-cli exits on Enter
  W.remote_expr("shells", "execute('qa!')")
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
  local repo = W.git_repo("editor")
  W.attach("home")
  dev_tmux_inside(repo)
  local _, nv, shell = unpack(W.wait_for_layout("editor"))
  H.eq(W.remote_expr("editor", "get(g:, 'nv_tmux_pane', '')"), nv.id)
  tmux("select-pane", "-t", shell.id)
  tmux("send-keys", "-t", shell.id, "nv b.txt", "Enter")
  wait_for(function() return W.remote_expr("editor", "expand('%:t')") == "b.txt" end, 10000, "b.txt in nv's nvim")
  wait_for(function() return panes("editor")[2].active end, 5000, "focus on the nv pane")
  H.eq(panes("editor")[3].cmd, "zsh") -- no second nvim
end

T["rejects a missing folder and extra arguments"] = function()
  local usage = "usage: dev-tmux [dir]\n       dev-tmux new <task>"
  local missing = call(W.base .. "/nope")
  H.eq({ missing.code, vim.trim(missing.stderr) }, { 1, "dev-tmux: not a directory: " .. W.base .. "/nope" })
  local extra = call("a", "b")
  H.eq({ extra.code, vim.trim(extra.stderr) }, { 2, usage })
  local no_task = call("new")
  H.eq({ no_task.code, vim.trim(no_task.stderr) }, { 2, usage })
  H.eq(W.sessions(), { "home" })
end

return T
