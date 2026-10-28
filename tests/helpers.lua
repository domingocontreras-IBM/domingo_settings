-- Shared helpers for the v2 config test suite (mini.test).
local H = {}

H.repo = vim.fn.getcwd()
H.init = H.repo .. "/nvim/init.lua"
H.tmp = vim.env.NVIM_V2_TEST_TMP or vim.fn.tempname()
H.expect = MiniTest.expect
H.eq = MiniTest.expect.equality
H.neq = MiniTest.expect.no_equality

-- Runs before the config: records every vim.notify call and every error
-- message so tests can assert that startup was clean.
local capture = table.concat({
  "lua _G.__notes = {}",
  "local orig = vim.notify",
  "vim.notify = function(m, l, o)",
  "  table.insert(_G.__notes, { msg = tostring(m), level = l or vim.log.levels.INFO })",
  "  return orig(m, l, o)",
  "end",
}, "\n")

--- Entry point used by `make test`.
function H.run(file)
  if file and file ~= "" then
    return MiniTest.run_file(file)
  end
  MiniTest.run({
    collect = {
      find_files = function() return vim.fn.globpath("tests", "test_*.lua", true, true) end,
    },
  })
end

--- Create a child Neovim that loads the real config.
--- child.setup({ args = {...}, cwd = "...", lines = 40, columns = 160 })
function H.new_child()
  local child = MiniTest.new_child_neovim()

  child.setup = function(opts)
    opts = opts or {}
    local args = {
      "--cmd", string.format("set lines=%d columns=%d", opts.lines or 40, opts.columns or 160),
      "--cmd", capture,
    }
    if opts.cwd then vim.list_extend(args, { "--cmd", "cd " .. vim.fn.fnameescape(opts.cwd) }) end
    vim.list_extend(args, { "-u", H.init })
    vim.list_extend(args, opts.args or {})
    child.restart(args, { connection_timeout = 20000 })
    H.wait(child, "vim.v.vim_did_enter == 1", 20000)
  end

  return child
end

--- Wait (inside the child) until a Lua expression is truthy. Fails the test on timeout.
function H.wait(child, expr, timeout)
  timeout = timeout or 5000
  local ok = child.lua(
    string.format("return vim.wait(%d, function() return (%s) and true or false end, 20)", timeout, expr)
  )
  if not ok then error(string.format("Timed out after %dms waiting for: %s", timeout, expr), 2) end
end

--- Notifications at WARN level or above recorded since startup.
function H.problems(child)
  return child.lua([[
    local out = {}
    for _, n in ipairs(_G.__notes or {}) do
      if n.level >= vim.log.levels.WARN then table.insert(out, n.msg) end
    end
    local msgs = vim.api.nvim_exec2("messages", { output = true }).output
    for line in msgs:gmatch("[^\n]+") do
      if line:match("^E%d+:") or line:match("[Ee]rror") then table.insert(out, line) end
    end
    return out
  ]])
end

--- Copy a fixture directory into the per-run temp dir and return its path.
function H.fixture(name)
  local dest = string.format("%s/fixtures/%s-%d", H.tmp, name, vim.uv.hrtime())
  vim.fn.mkdir(vim.fn.fnamemodify(dest, ":h"), "p")
  local res = vim.system({ "cp", "-R", H.repo .. "/tests/fixtures/" .. name, dest }):wait()
  assert(res.code == 0, res.stderr)
  return dest
end

--- Run a shell command (list form), assert success, return stdout.
function H.sh(cmd, opts)
  local res = vim.system(cmd, vim.tbl_extend("force", { text = true }, opts or {})):wait()
  if res.code ~= 0 then
    error(string.format("Command failed (%d): %s\n%s", res.code, table.concat(cmd, " "), res.stderr), 2)
  end
  return res.stdout
end

--- Make an empty git repo with one committed file, return its path.
function H.git_repo(files)
  local dir = string.format("%s/repos/repo-%d", H.tmp, vim.uv.hrtime())
  vim.fn.mkdir(dir, "p")
  local git = function(...) return H.sh(vim.list_extend({ "git", "-C", dir }, { ... })) end
  git("init", "-q", "-b", "main")
  git("config", "user.email", "test@example.com")
  git("config", "user.name", "Test User")
  git("config", "commit.gpgsign", "false")
  for path, content in pairs(files or { ["README.md"] = "hello\n" }) do
    vim.fn.mkdir(vim.fn.fnamemodify(dir .. "/" .. path, ":h"), "p")
    vim.fn.writefile(vim.split(content, "\n", { plain = true }), dir .. "/" .. path, "b")
  end
  git("add", "-A")
  git("commit", "-q", "-m", "initial commit")
  return dir
end

--- Standard test set with a fresh child per case.
function H.new_set(child, setup_opts, extra)
  return MiniTest.new_set(vim.tbl_deep_extend("force", {
    hooks = {
      pre_case = function() child.setup(type(setup_opts) == "function" and setup_opts() or setup_opts) end,
      post_once = child.stop,
    },
  }, extra or {}))
end

return H
