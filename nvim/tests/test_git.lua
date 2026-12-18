local H = require("helpers")
local child = H.new_child()

local repo
local function git(...) return H.sh(vim.list_extend({ "git", "-C", repo }, { ... })) end

-- Repo: README committed by "Test User", app.py committed by "Jane Doe", then
-- app.py edited (line 2 changed, line 5 added, line 4 deleted) and an untracked file.
local function setup_repo()
  repo = H.git_repo({ ["README.md"] = "# Demo\n" })
  vim.fn.writefile({ "one", "two", "three", "four", "five" }, repo .. "/app.py")
  git("add", "app.py")
  git("commit", "-q", "--author", "Jane Doe <jane@example.com>", "-m", "Add the app")
  vim.fn.writefile({ "one", "TWO changed", "three", "five", "six added" }, repo .. "/app.py")
  vim.fn.writefile({ "new" }, repo .. "/untracked.txt")
end

local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      setup_repo()
      child.setup({ cwd = repo })
    end,
    post_once = child.stop,
  },
})

local function open_app()
  child.cmd("edit app.py")
  H.wait(child, "vim.b.gitsigns_status_dict ~= nil", 10000)
  H.wait(child, "(vim.b.gitsigns_status_dict.changed or 0) > 0", 10000)
end

local function signs()
  return child.lua([[
    local out = {}
    for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true })) do
      local d = m[4]
      if d.sign_text and (d.sign_hl_group or ""):find("^GitSigns") then
        out[m[2] + 1] = { vim.trim(d.sign_text), d.sign_hl_group }
      end
    end
    return out
  ]])
end

local function blame_text(line)
  child.api.nvim_win_set_cursor(0, { line, 0 })
  child.cmd("doautocmd CursorMoved")
  local expr = [[(function()
    for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true })) do
      local vt = m[4].virt_text
      if vt and vt[1] and vt[1][2] == "GitSignsCurrentLineBlame" and m[2] + 1 == %d then return vt[1][1] end
    end
  end)()]]
  H.wait(child, string.format(expr, line) .. " ~= nil", 5000)
  return child.lua("return " .. string.format(expr, line))
end

-- Gutter -------------------------------------------------------------------------
T["gutter: solid bar for added, dashed bar for changed, mark for deleted"] = function()
  open_app()
  local s = signs()
  H.eq(s[2], { "┆", "GitSignsChange" })
  H.eq(s[5], { "▎", "GitSignsAdd" })
  -- line 4 ("four") was deleted between "three" and "five"
  local deleted = s[3] or s[4]
  H.eq(deleted and deleted[2]:find("Delete") ~= nil, true)
end

T["gutter colors: green added, blue changed, red deleted"] = function()
  local p = dofile(H.repo .. "/nvim/lua/theme/palette.lua")
  local fg = function(g)
    return child.lua_get(
      string.format("string.format('#%%06x', vim.api.nvim_get_hl(0, { name = %q, link = false }).fg)", g)
    )
  end
  H.eq(fg("GitSignsAdd"), p.green_br)
  H.eq(fg("GitSignsChange"), p.blue_br)
  H.eq(fg("GitSignsDelete"), p.red_br)
end

T["untracked files get added-line markers"] = function()
  child.cmd("edit untracked.txt")
  H.wait(child, "vim.b.gitsigns_status_dict ~= nil", 10000)
  H.wait(child, "next(vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true })) ~= nil", 5000)
  local s = signs()
  H.eq(s[1] and s[1][1], "▎")
end

-- Inline blame --------------------------------------------------------------------
T["blame: author, relative date and summary for committed lines"] = function()
  open_app()
  local text = blame_text(1)
  H.expect.no_equality(text:find("Jane Doe, ", 1, true), nil)
  H.expect.no_equality(text:find("ago • Add the app", 1, true), nil)
end

T["blame: 'Not Committed Yet' for changed lines"] = function()
  open_app()
  H.expect.no_equality(blame_text(2):find("Not Committed Yet", 1, true), nil)
end

T["blame is on by default and <leader>hb toggles it"] = function()
  open_app()
  H.eq(child.lua_get("require('gitsigns.config').config.current_line_blame"), true)
  child.type_keys(" hb")
  H.eq(child.lua_get("require('gitsigns.config').config.current_line_blame"), false)
end

-- Hunks ---------------------------------------------------------------------------
T["]h and [h jump between changes"] = function()
  open_app()
  child.api.nvim_win_set_cursor(0, { 1, 0 })
  H.press(child, "]h")
  H.wait(child, "vim.api.nvim_win_get_cursor(0)[1] == 2", 3000)
  H.press(child, "]h")
  H.wait(child, "vim.api.nvim_win_get_cursor(0)[1] ~= 2", 3000)
  H.press(child, "[h")
  H.wait(child, "vim.api.nvim_win_get_cursor(0)[1] == 2", 3000)
  H.eq(H.problems(child), {}) -- nothing visible to the user
end

T["<leader>hp previews and <leader>hr undoes a change"] = function()
  open_app()
  child.api.nvim_win_set_cursor(0, { 2, 0 })
  child.type_keys(" hp")
  H.wait(
    child,
    [[#vim.tbl_filter(function(w) return vim.api.nvim_win_get_config(w).relative ~= "" end, vim.api.nvim_list_wins()) > 0]],
    5000
  )
  child.cmd("wincmd p")
  child.cmd("fclose!")
  child.api.nvim_win_set_cursor(0, { 2, 0 })
  child.type_keys(" hr")
  H.wait(child, "vim.api.nvim_buf_get_lines(0, 1, 2, false)[1] == 'two'", 5000)
end

-- Changed files and diff view -------------------------------------------------------
T["<leader>hc lists changed and untracked files without a preview"] = function()
  child.cmd("edit README.md")
  child.type_keys(" hc")
  H.wait(child, "vim.bo.filetype == 'fzf'", 10000)
  H.wait(
    child,
    [[(function()
    local t = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
    return t:find("app.py", 1, true) and t:find("untracked.txt", 1, true)
  end)()]],
    10000
  )
  local text = table.concat(child.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
  H.eq(text:find("README.md", 1, true), nil) -- unchanged files are not listed
  local floats = child.lua_get([[#vim.tbl_filter(function(w)
    return vim.api.nvim_win_get_config(w).relative ~= "" and vim.bo[vim.api.nvim_win_get_buf(w)].filetype ~= "fzflua_backdrop"
  end, vim.api.nvim_list_wins())]])
  H.eq(floats, 1) -- list only, no preview window
  H.fzf_pick(child, "app.py", "app.py", 1)
  H.wait(child, "vim.fn.expand('%:t') == 'app.py'", 10000)
end

T["<leader>hd opens the diff view with the changed files"] = function()
  child.cmd("edit README.md")
  child.type_keys(" hd")
  H.wait(child, "vim.fn.tabpagenr('$') == 2", 10000)
  H.wait(
    child,
    [[(function()
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local b = vim.api.nvim_win_get_buf(w)
      local t = table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), "\n")
      if t:find("app.py", 1, true) and t:find("untracked.txt", 1, true) then return true end
    end
  end)()]],
    10000
  )
  H.eq(H.problems(child), {})
end

T["diff view uses the theme's diff colors"] = function()
  child.cmd("CodeDiff")
  H.wait(child, "vim.fn.tabpagenr('$') == 2", 10000)
  local p = dofile(H.repo .. "/nvim/lua/theme/palette.lua")
  local bg = function(g)
    return child.lua_get(
      string.format("string.format('#%%06x', vim.api.nvim_get_hl(0, { name = %q, link = false }).bg or 0)", g)
    )
  end
  H.eq(bg("CodeDiffLineInsert"), p.add_bg)
  H.eq(bg("CodeDiffCharInsert"), p.add_bg_strong)
  H.eq(bg("CodeDiffCharDelete"), p.delete_bg_strong)
end

-- <leader>hg ----------------------------------------------------------------------
-- Branch "feature" off main commits app.py (line 2 changed, line 6 added) and
-- README.md (line 1 changed); app.py line 4 is changed but not committed.
-- With origin, main is pushed to origin and the local main is deleted, so only
-- origin/main can be the base.
local function setup_branch(opts)
  opts = opts or {}
  git("checkout", "-q", "--", "app.py")
  if opts.origin then
    local origin = repo .. ".origin.git"
    H.sh({ "git", "clone", "-q", "--bare", repo, origin })
    git("remote", "add", "origin", origin)
    git("fetch", "-q", "origin")
  end
  git("checkout", "-q", "-b", "feature")
  vim.fn.writefile({ "one", "TWO on the branch", "three", "four", "five", "six on the branch" }, repo .. "/app.py")
  vim.fn.writefile({ "# Demo app" }, repo .. "/README.md")
  git("commit", "-q", "-am", "Change the app on a branch")
  if opts.origin then git("branch", "-q", "-D", "main") end
  vim.fn.writefile(
    { "one", "TWO on the branch", "three", "FOUR uncommitted", "five", "six on the branch" },
    repo .. "/app.py"
  )
end

-- Gutter signs of the current buffer as "line text group", in line order
local function gutter()
  return child.lua([[
    local out = {}
    for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true })) do
      local d = m[4]
      if d.sign_text and (d.sign_hl_group or ""):find("^GitSigns") then
        table.insert(out, { m[2] + 1, string.format("%d %s %s", m[2] + 1, vim.trim(d.sign_text), d.sign_hl_group) })
      end
    end
    table.sort(out, function(a, b) return a[1] < b[1] end)
    return table.concat(vim.tbl_map(function(x) return x[2] end, out), ", ")
  ]])
end

local function wait_gutter(expected, timeout)
  local deadline = vim.uv.now() + (timeout or 10000)
  while gutter() ~= expected do
    if vim.uv.now() > deadline then H.eq(gutter(), expected) end
    vim.uv.sleep(25)
    vim.uv.update_time()
  end
end

local function notes(level)
  return child.lua(
    [[local level = ...
    local matching = vim.tbl_filter(function(n) return n.level == level end, _G.__notes)
    return vim.tbl_map(function(n) return n.msg end, matching)]],
    { level }
  )
end

local function gutter_base() return child.lua("return require('gitsigns.config').config.base or vim.NIL") end

local function short_merge_base(branch) return git("merge-base", branch, "HEAD"):sub(1, 7) end

local uncommitted_only = "4 ┆ GitSignsChange"
local branch_changes = "2 ┆ GitSignsChange, 4 ┆ GitSignsChange, 6 ▎ GitSignsAdd"

T["<leader>hg: the gutter shows the branch's committed changes and ]h follows them"] = function()
  setup_branch()
  open_app()
  wait_gutter(uncommitted_only)
  H.press(child, " hg")
  wait_gutter(branch_changes)
  H.eq(notes(vim.log.levels.INFO), { "Gutter: changes since main (" .. short_merge_base("main") .. ")" })
  child.api.nvim_win_set_cursor(0, { 1, 0 })
  for _, line in ipairs({ 2, 4, 6 }) do
    H.press(child, "]h")
    H.wait(child, "vim.api.nvim_win_get_cursor(0)[1] == " .. line, 3000)
  end
  H.eq(H.problems(child), {})
end

T["<leader>hg: files opened afterwards show the branch's changes too"] = function()
  setup_branch()
  H.press(child, " hg")
  child.cmd("edit README.md")
  wait_gutter("1 ┆ GitSignsChange")
  H.eq(H.problems(child), {})
end

T["<leader>hg again: the gutter goes back to uncommitted changes"] = function()
  setup_branch()
  open_app()
  H.press(child, " hg")
  wait_gutter(branch_changes)
  H.press(child, " hg")
  wait_gutter(uncommitted_only)
  H.eq(gutter_base(), vim.NIL)
  H.eq(notes(vim.log.levels.INFO)[2], "Gutter: your uncommitted changes")
  H.eq(H.problems(child), {})
end

T["<leader>hg: uses origin/main when the repo has a remote"] = function()
  setup_branch({ origin = true })
  open_app()
  wait_gutter(uncommitted_only)
  H.press(child, " hg")
  wait_gutter(branch_changes)
  H.eq(notes(vim.log.levels.INFO), { "Gutter: changes since origin/main (" .. short_merge_base("origin/main") .. ")" })
  H.eq(H.problems(child), {})
end

T["<leader>hg: warns once and keeps the normal gutter without a base branch"] = function()
  git("branch", "-m", "main", "feature")
  open_app()
  H.press(child, " hg")
  H.eq(notes(vim.log.levels.WARN), { "No base branch found" })
  H.eq(gutter_base(), vim.NIL)
  H.eq(H.problems(child), { "No base branch found" })
end

T["<leader>hg: warns once when the branch shares no history with main"] = function()
  git("checkout", "-q", "--orphan", "unrelated")
  git("commit", "-q", "-m", "Start over")
  open_app()
  H.press(child, " hg")
  H.eq(notes(vim.log.levels.WARN), { "No common history with main" })
  H.eq(gutter_base(), vim.NIL)
  H.eq(H.problems(child), { "No common history with main" })
end

T["<leader>hg: warns once outside a git repo"] = function()
  local dir = H.tmp .. "/not-a-repo-" .. vim.uv.hrtime()
  vim.fn.mkdir(dir, "p")
  child.cmd("cd " .. vim.fn.fnameescape(dir))
  H.press(child, " hg")
  H.eq(notes(vim.log.levels.WARN), { "No base branch found" })
  H.eq(gutter_base(), vim.NIL)
  H.eq(H.problems(child), { "No base branch found" })
end

-- Statusline and tree ---------------------------------------------------------------
T["statusline shows branch and change counts"] = function()
  open_app()
  H.wait(child, "vim.b.gitsigns_head == 'main'", 5000)
  local line = child.lua_get("vim.api.nvim_eval_statusline(vim.o.statusline, {}).str")
  H.expect.no_equality(line:find("main", 1, true), nil)
  H.expect.no_equality(line:find("+1", 1, true), nil)
  H.expect.no_equality(line:find("~1", 1, true), nil)
end

-- <leader>hD -------------------------------------------------------------------------
local function make_origin()
  local origin = repo .. ".origin.git"
  H.sh({ "git", "clone", "-q", "--bare", repo, origin })
  git("remote", "add", "origin", origin)
  git("fetch", "-q", "origin")
  return origin
end

local function commit(dir, file)
  vim.fn.writefile({ file }, dir .. "/" .. file)
  H.sh({ "git", "-C", dir, "add", file })
  H.sh({ "git", "-C", dir, "commit", "-q", "-m", "Add " .. file })
end

-- Types into the prompt like a user: keys after the default text, then <CR>.
local function diff_against(keys)
  child.type_keys(" hD")
  H.wait(child, "vim.fn.mode() == 'c'", 5000)
  local default = child.fn.getcmdline()
  child.type_keys((keys or "") .. "<CR>")
  return default
end

local function diff_lists(file)
  return string.format(
    [[(function()
    local tabs = vim.api.nvim_list_tabpages()
    if #tabs ~= 2 then return false end
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(tabs[2])) do
      local b = vim.api.nvim_win_get_buf(w)
      if table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), "\n"):find(%q, 1, true) then return true end
    end
    return false
  end)()]],
    file
  )
end

T["<leader>hD diffs against the merge base, so later commits on main don't show"] = function()
  make_origin()
  git("switch", "-q", "-c", "feature")
  commit(repo, "feature.txt")
  git("switch", "-q", "main")
  commit(repo, "later.txt")
  git("push", "-q", "origin", "main")
  git("switch", "-q", "feature")
  local default = diff_against()
  H.wait(child, diff_lists("feature.txt"), 10000)
  H.eq(child.lua_get(diff_lists("later.txt")), false)
  H.eq(default, "origin/main...")
  H.eq(H.problems(child), {})
end

T["<leader>hD fetches origin first"] = function()
  local origin = make_origin()
  local other = repo .. ".other"
  local identity = { "-c", "user.name=Other", "-c", "user.email=other@example.com", "-c", "commit.gpgsign=false" }
  H.sh(vim.list_extend({ "git", "clone", "-q" }, vim.list_extend(identity, { origin, other })))
  commit(other, "pushed.txt")
  H.sh({ "git", "-C", other, "push", "-q", "origin", "main" })
  local tip = vim.trim(H.sh({ "git", "-C", other, "rev-parse", "HEAD" }))
  H.neq(vim.trim(git("rev-parse", "origin/main")), tip)
  diff_against()
  H.wait(child, diff_lists("app.py"), 10000)
  H.eq(vim.trim(git("rev-parse", "origin/main")), tip)
  H.eq(H.problems(child), {})
end

T["<leader>hD without an origin remote diffs against main... quietly"] = function()
  H.eq(diff_against(), "main...")
  H.wait(child, diff_lists("app.py"), 10000)
  H.eq(H.problems(child), {})
end

T["<leader>hD warns once when the fetch fails and still opens the diff"] = function()
  make_origin()
  git("remote", "set-url", "origin", repo .. ".missing.git")
  diff_against()
  H.wait(child, diff_lists("app.py"), 10000)
  local problems = H.problems(child)
  H.eq(#problems, 1)
  H.neq(problems[1]:find("last fetched state", 1, true), nil)
end

T["<leader>hD passes a typed ref through unchanged"] = function()
  git("tag", "v1")
  commit(repo, "after-tag.txt")
  diff_against("<C-u>v1")
  H.wait(child, diff_lists("after-tag.txt"), 10000)
  H.eq(H.problems(child), {})
end

T["<leader>hD does nothing on cancel or empty input"] = function()
  H.eq(child.lua_get("package.loaded.codediff == nil"), true)
  child.type_keys(" hD")
  H.wait(child, "vim.fn.mode() == 'c'", 5000)
  child.type_keys("<Esc>")
  H.wait(child, "vim.fn.mode() == 'n'", 5000)
  diff_against("<C-u>")
  H.wait(child, "vim.fn.mode() == 'n'", 5000)
  -- the CodeDiff command lazy-loads codediff, so it is still unloaded if nothing ran
  H.eq(child.lua_get("package.loaded.codediff == nil"), true)
  H.eq(child.fn.tabpagenr("$"), 1)
end

-- Default branch ---------------------------------------------------------------------
local function default_branch(cwd)
  return child.lua("return require('config.git').default_branch(...) or vim.NIL", { cwd or repo })
end

local function add_origin()
  local origin = repo .. ".origin.git"
  H.sh({ "git", "clone", "-q", "--bare", repo, origin })
  git("remote", "add", "origin", origin)
  git("fetch", "-q", "origin")
  return origin
end

-- origin/main must win over a local master: a PR targets the remote's branch
T["default branch: prefers origin/main over a local master"] = function()
  add_origin()
  git("remote", "set-head", "origin", "--delete")
  git("branch", "master")
  H.eq(default_branch(), "origin/main")
end

T["default branch: origin's HEAD when git knows it"] = function()
  add_origin()
  git("remote", "set-head", "origin", "main")
  H.eq(default_branch(), "origin/main")
end

T["default branch: follows origin's HEAD even when it isn't main"] = function()
  local origin = add_origin()
  git("push", "-q", "origin", "main:develop")
  H.sh({ "git", "-C", origin, "symbolic-ref", "HEAD", "refs/heads/develop" })
  git("remote", "set-head", "origin", "--auto")
  H.eq(default_branch(), "origin/develop")
end

T["default branch: origin/main when origin's HEAD is unknown"] = function()
  add_origin()
  git("remote", "set-head", "origin", "--delete")
  H.eq(default_branch(), "origin/main")
end

T["default branch: local main without a remote"] = function() H.eq(default_branch(), "main") end

T["default branch: local master"] = function()
  git("branch", "-m", "main", "master")
  H.eq(default_branch(), "master")
end

T["default branch: nil outside a git repo"] = function()
  local dir = H.tmp .. "/not-a-repo-" .. vim.uv.hrtime()
  vim.fn.mkdir(dir, "p")
  H.eq(default_branch(dir), vim.NIL)
end

-- GitHub ---------------------------------------------------------------------------
-- octo runs `gh auth status` as soon as it loads, which talks to GitHub. A stub
-- gh first on the child's PATH keeps the tests offline and logs every call.
local function stub_gh()
  local bin = string.format("%s/gh-stub-%d", H.tmp, vim.uv.hrtime())
  vim.fn.mkdir(bin, "p")
  local log = bin .. "/calls.log"
  vim.fn.writefile({ "#!/bin/sh", string.format("echo \"$*\" >> '%s'", log) }, bin .. "/gh")
  vim.uv.fs_chmod(bin .. "/gh", tonumber("755", 8))
  child.lua("vim.env.PATH = ... .. ':' .. vim.env.PATH", { bin })
  return log
end

local function load_octo()
  local log = stub_gh()
  child.lua("require('lazy').load({ plugins = { 'octo.nvim' } })")
  H.wait(child, string.format("vim.fn.filereadable(%q) == 1", log), 5000)
  return log
end

T["octo is set up for GitHub PRs through gh and fzf-lua"] = function()
  stub_gh()
  child.cmd("Octo")
  child.type_keys("<Esc>")
  H.eq(child.lua_get("require('octo.config').values.picker"), "fzf-lua")
  H.eq(child.lua_get("vim.fn.exists(':Octo')"), 2)
  H.eq(vim.fn.executable("gh"), 1)
end

T["octo reviews show the real file on the right side"] = function()
  load_octo()
  H.eq(child.lua_get("require('octo.config').values.use_local_fs"), true)
end

T["octo's BufEnter hook stays quiet in normal buffers with no review open"] = function()
  local log = load_octo()
  H.eq(child.lua_get("#vim.api.nvim_get_autocmds({ group = 'octo_autocmds', event = 'BufEnter', pattern = '*' })"), 1)
  child.lua("vim.v.errmsg = ''")
  child.cmd("edit app.py")
  child.cmd("edit README.md")
  child.cmd("vsplit untracked.txt")
  child.cmd("wincmd p")
  child.cmd("buffer app.py")
  child.cmd("tabnew README.md")
  child.cmd("tabprevious")
  H.eq(H.problems(child), {})
  H.eq(child.lua_get("vim.v.errmsg"):lower():find("octo", 1, true), nil)
  H.eq(vim.fn.readfile(log), { "auth status" })
end

return T
