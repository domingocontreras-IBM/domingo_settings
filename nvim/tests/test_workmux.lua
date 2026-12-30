-- workmux/config.yaml and kiro/agents/workmux.json, run with the pinned
-- workmux in the throwaway world of workmux_helpers.lua (a private tmux server,
-- a temp HOME and XDG dirs, fake kiro-cli and uv). Cases that need workmux skip
-- when it isn't installed; test_dependencies.lua fails for that instead.
local H = require("helpers")
local W = require("workmux_helpers")

local agent_file = H.repo .. "/kiro/agents/workmux.json"
local config_file = H.repo .. "/workmux/config.yaml"
local tmux, wait_for = W.tmux, W.wait_for

local function agent() return vim.json.decode(table.concat(vim.fn.readfile(agent_file), "\n")) end

-- The repo's own tmux session, made the way dev-tmux makes it (cwd is the repo).
local function main_session(repo)
  local name = vim.fs.basename(repo)
  tmux("new-session", "-d", "-s", name, "-c", repo, "-x", "200", "-y", "50")
  return name
end

-- `workmux add -b <task>` from the repo, outside tmux, as dev-tmux runs it.
local function add(repo, task)
  return W.try({ "sh", "-c", "cd " .. vim.fn.shellescape(repo) .. " && workmux add -b " .. task .. " </dev/null" })
end

local function python_repo(name)
  local repo = W.git_repo(name, {
    [".gitignore"] = ".env*\n",
    ["pyproject.toml"] = '[project]\nname = "demo"\n',
  })
  vim.fn.writefile({ "SECRET=1" }, repo .. "/.env")
  vim.fn.writefile({ "LOCAL=1" }, repo .. "/.env.local")
  return repo
end

local function uv_calls()
  local path = W.base .. "/uv.calls"
  return vim.fn.filereadable(path) == 1 and vim.fn.readfile(path) or {}
end

local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      W.setup()
      tmux("-f", H.repo .. "/tmux/.tmux.conf", "new-session", "-d", "-s", "home", "-x", "200", "-y", "50")
    end,
    post_case = W.teardown,
  },
})

T["a new worktree gets Kiro left, nv top right, a shell bottom right, all in ~/worktrees/<repo>/<task>"] = function()
  W.require_workmux()
  local repo = W.git_repo("demo")
  local main = main_session(repo)
  W.attach(main)
  H.eq(W.type("=" .. main .. ":", "workmux add t1"), "0")
  wait_for(function() return vim.deep_equal(W.clients(), { "wm-t1" }) end, 10000, "client on wm-t1")
  local kiro, nv, shell = unpack(W.wait_for_layout("wm-t1", "t1"))
  local width = tonumber(vim.trim(tmux("display-message", "-p", "-t", "=wm-t1:", "#{window_width}")))
  H.eq(kiro.left, 0)
  H.eq(math.abs(kiro.width - width / 2) <= 1, true)
  H.eq({ nv.left, nv.top }, { kiro.width + 1, 0 })
  H.eq({ shell.left, shell.top > 0 }, { nv.left, true })
  H.eq(nv.height > shell.height, true)
  H.eq({ kiro.active, nv.cmd, shell.cmd }, { true, "nvim", "zsh" })
  H.neq(W.screen(kiro.id):find("args=chat --agent workmux", 1, true), nil)
  local wt = W.worktree(repo, "t1")
  for _, p in ipairs({ kiro, nv, shell }) do
    H.eq(p.path, wt)
  end
  H.eq(W.remote_expr("t1", "getcwd()"), wt)
  H.eq(vim.trim(W.run({ "git", "-C", wt, "branch", "--show-current" })), "t1")
end

T["copies .env files and runs uv sync only with a pyproject.toml"] = function()
  W.require_workmux()
  local repo = python_repo("py")
  H.eq(add(repo, "t1").code, 0)
  local wt = W.worktree(repo, "t1")
  H.eq(vim.fn.readfile(wt .. "/.env"), { "SECRET=1" })
  H.eq(vim.fn.readfile(wt .. "/.env.local"), { "LOCAL=1" })
  H.eq(uv_calls(), { "sync " .. wt })

  local plain = W.git_repo("plain")
  H.eq(add(plain, "t2").code, 0)
  H.eq(vim.fn.isdirectory(W.worktree(plain, "t2")), 1)
  H.eq(uv_calls(), { "sync " .. wt })
end

T["a failing uv sync still opens the session"] = function()
  W.require_workmux()
  local repo = python_repo("py")
  vim.fn.writefile({ "1" }, W.base .. "/uv.exit")
  local res = add(repo, "t1")
  H.eq(res.code, 0)
  H.neq((res.stdout .. res.stderr):find("uv sync failed: run it again in the shell pane", 1, true), nil)
  H.eq(vim.tbl_contains(W.sessions(), "wm-t1"), true)
  W.wait_for_layout("wm-t1", "t1")
end

T["never checks for updates, never asks about nerd fonts"] = function()
  W.require_workmux()
  local config = vim.fn.readfile(config_file)
  H.eq(vim.tbl_contains(config, "auto_update_check: false"), true)
  H.eq(vim.tbl_contains(config, "nerdfont: true"), true)
  -- A cached "newer version" that workmux would announce if its update check
  -- were on, checked just now so it never goes to the network.
  local cache = W.home .. "/.cache/workmux/update_check.json"
  vim.fn.mkdir(vim.fs.dirname(cache), "p")
  local seeded = { ('{"latest_version":"9.9.9","last_checked":%d,"notify_count":0}'):format(os.time()) }
  vim.fn.writefile(seeded, cache)

  local repo = W.git_repo("demo")
  local main = main_session(repo)
  -- a terminal on stdin, where first-run questions would show, and no opt-out variable
  H.eq(W.type("=" .. main .. ":", "unset WORKMUX_NO_UPDATE_CHECK; workmux add -b t1"), "0")
  H.eq(W.screen("=" .. main .. ":"):find("Update available", 1, true), nil)
  H.eq(vim.fn.readfile(cache), seeded)
  H.eq(vim.fn.readfile(config_file), config)
  H.eq(vim.uv.fs_readlink(W.home .. "/.config/workmux/config.yaml"), config_file)
  H.eq(vim.tbl_contains(W.sessions(), "wm-t1"), true)
end

T["workmux remove keeps a worktree with uncommitted changes"] = function()
  W.require_workmux()
  local repo = W.git_repo("demo")
  H.eq(add(repo, "t1").code, 0)
  local wt = W.worktree(repo, "t1")
  vim.fn.writefile({ "work in progress" }, wt .. "/notes.txt")
  local res = W.try({ "sh", "-c", "cd " .. vim.fn.shellescape(repo) .. " && workmux remove t1 </dev/null" })
  H.eq(res.code, 1)
  H.neq((res.stdout .. res.stderr):find("uncommitted changes", 1, true), nil)
  H.eq(vim.fn.readfile(wt .. "/notes.txt"), { "work in progress" })
  H.eq(vim.tbl_contains(W.sessions(), "wm-t1"), true)
end

T["the Kiro agent hooks mark the pane working, then done"] = function()
  W.require_workmux()
  for _, hook in ipairs(agent().hooks) do
    vim.fn.writefile({ hook.action.command }, W.hooks .. "/" .. hook.trigger)
  end
  local repo = W.git_repo("demo")
  H.eq(add(repo, "t1").code, 0)
  local kiro = W.wait_for_layout("wm-t1", "t1")[1]
  local function status()
    local out = vim.json.decode(W.run({ "workmux", "status", "--all", "--json" }))
    return out.agents[1] or {}
  end
  local function fire(trigger)
    tmux("send-keys", "-t", kiro.id, trigger, "Enter")
    wait_for(function() return W.screen(kiro.id):find("fired " .. trigger .. " rc=0", 1, true) end, 10000, trigger)
  end

  fire("agentSpawn")
  fire("userPromptSubmit")
  wait_for(function() return status().status == "working" end, 5000, "working")
  H.eq({ status().agent_kind, status().pane_id }, { "kiro-cli", kiro.id })
  fire("stop")
  wait_for(function() return status().status == "done" end, 5000, "done")
end

T["the Kiro agent keeps the format Kiro won't rewrite"] = function()
  local a = agent()
  H.eq(vim.islist(a.hooks), true)
  local triggers = {}
  for _, hook in ipairs(a.hooks) do
    H.eq({ type(hook.name), hook.action.type }, { "string", "command" })
    H.eq(vim.startswith(hook.action.command, "workmux "), true)
    table.insert(triggers, hook.trigger)
  end
  H.eq(triggers, { "agentSpawn", "userPromptSubmit", "stop" })
  H.eq(a.allowedTools, nil)
  H.eq(a.toolsSettings, nil)
  H.eq({ a.tools, a.includeMcpJson }, { { "*" }, true })
end

return T
