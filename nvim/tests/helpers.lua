-- Shared helpers for the config test suite (mini.test).
local H = {}

H.repo = vim.fn.getcwd()
H.tests = H.repo .. "/nvim/tests"
H.init = H.repo .. "/nvim/init.lua"
H.tmp = vim.uv.fs_realpath(vim.env.NVIM_V2_TEST_TMP or vim.fn.tempname()) or vim.env.NVIM_V2_TEST_TMP
H.expect = MiniTest.expect
H.eq = MiniTest.expect.equality
H.neq = MiniTest.expect.no_equality
H.case_timeout = 45000 -- ms; hard cap for one test case (see new_child)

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

--- Entry point used by `make test`. Any error while loading or running test
--- files exits with code 1 right away (otherwise headless nvim would stay open).
function H.run(file)
  local ok, err = pcall(function()
    if file and file ~= "" then return MiniTest.run_file(file) end
    MiniTest.run({
      collect = {
        find_files = function() return vim.fn.globpath(H.tests, "test_*.lua", true, true) end,
      },
    })
  end)
  if not ok then
    io.stderr:write("\nTest run error: " .. tostring(err) .. "\n")
    vim.cmd("cquit 1")
  end
end

--- Create a child Neovim that loads the real config.
--- child.setup({ args = {...}, cwd = "...", lines = 40, columns = 160, timeout = 45000 })
--- Each child kills itself after `timeout` ms (default 45s), so a stuck test
--- fails fast instead of hanging the suite.
function H.new_child()
  local child = MiniTest.new_child_neovim()

  child.setup = function(opts)
    opts = opts or {}
    if not vim.env.V2_CODEBOOK_CONFIG then H.dictionary() end
    local watchdog = string.format(
      "lua vim.defer_fn(function() io.stderr:write('test child timed out\\n'); os.exit(3) end, %d)",
      opts.timeout or H.case_timeout
    )
    local args = {
      "--cmd",
      string.format("set lines=%d columns=%d", opts.lines or 40, opts.columns or 160),
      "--cmd",
      capture,
      "--cmd",
      watchdog,
    }
    if opts.cwd then vim.list_extend(args, { "--cmd", "cd " .. vim.fn.fnameescape(opts.cwd) }) end
    vim.list_extend(args, { "-u", H.init })
    vim.list_extend(args, opts.args or {})
    child.restart(args, { connection_timeout = 20000 })
    H.wait(child, "vim.v.vim_did_enter == 1", 20000)
    -- A real terminal UI fires UIEnter, which triggers lazy.nvim's VeryLazy
    -- plugins (which-key, fzf-lua). Headless children have no UI, so fire it.
    child.lua("vim.api.nvim_exec_autocmds('UIEnter', { modeline = false })")
    H.wait(child, "package.loaded['which-key'] ~= nil and package.loaded['fzf-lua'] ~= nil", 10000)
  end

  return child
end

--- Wait until a Lua expression (evaluated in the child) is truthy. Fails the
--- test on timeout. Polls from the runner side with short RPC calls, so it
--- never nests a vim.wait() inside something the child is already waiting on
--- (e.g. synchronous formatting).
function H.wait(child, expr, timeout)
  timeout = timeout or 5000
  local check = "return (" .. expr .. ") and true or false"
  local deadline = vim.uv.now() + timeout
  while true do
    if child.lua(check) then return end
    if vim.uv.now() > deadline then error(string.format("Timed out after %dms waiting for: %s", timeout, expr), 2) end
    vim.uv.sleep(25)
    vim.uv.update_time()
  end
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
  local res = vim.system({ "cp", "-R", H.tests .. "/fixtures/" .. name, dest }):wait()
  assert(res.code == 0, res.stderr)
  return dest
end

--- Point codebook at a throwaway dictionary (the example file plus `words`),
--- so tests never read or write the personal codebook/codebook.toml.
--- Call before child.setup(); the child inherits the environment.
function H.dictionary(words)
  local path = string.format("%s/codebook-%d.toml", H.tmp, vim.uv.hrtime())
  local lines = vim.fn.readfile(H.repo .. "/codebook/codebook.example.toml")
  if words and #words > 0 then
    local quoted = vim.tbl_map(function(w) return string.format("%q", w) end, words)
    for i, line in ipairs(lines) do
      if line:match("^words") then lines[i] = line:gsub("%]%s*$", ", " .. table.concat(quoted, ", ") .. "]") end
    end
  end
  vim.fn.writefile(lines, path)
  vim.env.V2_CODEBOOK_CONFIG = path
  return path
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

--- Press <leader>cf and wait until the buffer equals the expected file.
--- (The first press also lazy-loads conform, so the result can arrive a moment later.)
function H.format_and_expect(child, expected_path)
  local expected = vim.fn.readfile(expected_path)
  child.type_keys(" cf")
  local ok = pcall(
    H.wait,
    child,
    "vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), " .. vim.inspect(expected) .. ")",
    10000
  )
  if not ok then H.eq(child.api.nvim_buf_get_lines(0, 0, -1, false), expected) end
end

--- Press keys like a user would (mappings apply). Unlike child.type_keys, this
--- does not fail on messages hidden with `silent!` inside plugins (gitsigns
--- runs `silent! foldopen!`, which sets v:errmsg without showing anything).
function H.press(child, keys) child.lua("vim.api.nvim_feedkeys(vim.keycode(...), 'mx', false)", { keys }) end

--- Drive an open fzf picker: wait until it has loaded `ready_text`, type
--- `query`, wait until the match count drops to `n` matches, then press <CR>.
--- Waiting at each step avoids losing keys typed before fzf is reading input.
function H.fzf_pick(child, ready_text, query, n)
  H.wait(child, "vim.bo.filetype == 'fzf'", 10000)
  local text = "table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\\n')"
  H.wait(child, string.format("%s:find(%q, 1, true) ~= nil", text, ready_text), 10000)
  child.type_keys(query)
  H.wait(child, string.format("%s:find(%q) ~= nil", text, " " .. (n or 1) .. "/%d+"), 10000)
  child.type_keys("<CR>")
end

return H
