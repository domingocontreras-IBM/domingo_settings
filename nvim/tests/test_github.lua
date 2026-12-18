local H = require("helpers")
local child = H.new_child()

local repo, origin, fake
local function git(...) return H.sh(vim.list_extend({ "git", "-C", repo }, { ... })) end

local prs = {
  {
    number = 7,
    title = "Add the feature",
    author = { login = "jane" },
    headRefName = "feature",
    baseRefName = "release",
    isDraft = false,
  },
  {
    number = 8,
    title = "Rewrite everything",
    author = { login = "bob" },
    headRefName = "rewrite",
    baseRefName = "main",
    isDraft = true,
  },
}

-- A `gh` that records its arguments and working directory, then replies with
-- the canned stdout, stderr and exit code written by `gh_reply`.
local function make_fake_gh()
  local dir = string.format("%s/fake-gh-%d", H.tmp, vim.uv.hrtime())
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({
    "#!/bin/sh",
    'dir="$(dirname "$0")"',
    'printf "%s\\n" "$@" > "$dir/args"',
    'pwd -P > "$dir/cwd"',
    '[ -f "$dir/delay" ] && sleep "$(cat "$dir/delay")"',
    'cat "$dir/stdout" 2>/dev/null',
    'cat "$dir/stderr" >&2 2>/dev/null',
    'exit "$(cat "$dir/code" 2>/dev/null || echo 0)"',
  }, dir .. "/gh")
  vim.uv.fs_chmod(dir .. "/gh", tonumber("755", 8))
  return dir
end

local function gh_reply(opts)
  vim.fn.writefile(vim.split(opts.stdout or "", "\n"), fake .. "/stdout")
  vim.fn.writefile(vim.split(opts.stderr or "", "\n"), fake .. "/stderr")
  vim.fn.writefile({ tostring(opts.code or 0) }, fake .. "/code")
  if opts.delay then vim.fn.writefile({ tostring(opts.delay) }, fake .. "/delay") end
end

-- Repo on main with a local bare origin that has PR #7 as refs/pull/7/head
-- (a commit adding feature.py on top of release), the way GitHub exposes PRs.
-- origin's main is one commit ahead of release, so the fetched base shows
-- whether the PR's own base was passed on or codediff fell back to main.
local function setup_repo()
  repo = H.git_repo({ ["README.md"] = "# Demo\n" })
  origin = repo .. ".origin.git"
  H.sh({ "git", "clone", "-q", "--bare", repo, origin })
  git("remote", "add", "origin", origin)
  git("push", "-q", "origin", "main:release")
  vim.fn.writefile({ "later" }, repo .. "/later.txt")
  git("add", "later.txt")
  git("commit", "-q", "-m", "Later work on main")
  git("push", "-q", "origin", "main")
  git("fetch", "-q", "origin")
  git("checkout", "-q", "-b", "feature", "origin/release")
  vim.fn.writefile({ "print('feature')" }, repo .. "/feature.py")
  git("add", "feature.py")
  git("commit", "-q", "-m", "Add the feature")
  git("push", "-q", "origin", "feature:refs/pull/7/head")
  git("checkout", "-q", "main")
  git("branch", "-q", "-D", "feature")
end

local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      setup_repo()
      fake = make_fake_gh()
      gh_reply({ stdout = vim.json.encode(prs) })
      local path = vim.env.PATH
      vim.env.PATH = fake .. ":" .. path
      local ok, err = pcall(child.setup, { cwd = repo })
      vim.env.PATH = path
      if not ok then error(err) end
    end,
    post_once = child.stop,
  },
})

local fzf_text = "table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\\n')"

local function wait_for_list()
  H.wait(child, "vim.bo.filetype == 'fzf'", 10000)
  H.wait(child, fzf_text .. ":find('#8', 1, true) ~= nil", 10000)
  return child.lua_get(fzf_text)
end

local function notes() return child.lua_get("_G.__notes") end

local function press_hP()
  child.lua("_G.__notes = {}")
  child.type_keys(" hP")
end

local function codediff_refs() return vim.trim(git("for-each-ref", "--format=%(refname)", "refs/codediff")) end

T["<leader>hP lists open PRs without a preview, drafts marked"] = function()
  press_hP()
  local text = wait_for_list()
  H.neq(text:find("#7  Add the feature  (jane, feature)", 1, true), nil)
  H.neq(text:find("#8  [draft] Rewrite everything  (bob, rewrite)", 1, true), nil)
  local floats = child.lua_get([[#vim.tbl_filter(function(w)
    return vim.api.nvim_win_get_config(w).relative ~= "" and vim.bo[vim.api.nvim_win_get_buf(w)].filetype ~= "fzflua_backdrop"
  end, vim.api.nvim_list_wins())]])
  H.eq(floats, 1)
end

T["<leader>hP asks gh for open PRs from the current directory"] = function()
  press_hP()
  wait_for_list()
  H.eq(
    vim.fn.readfile(fake .. "/args"),
    { "pr", "list", "--json", "number,title,author,headRefName,baseRefName,isDraft", "--limit", "100" }
  )
  H.eq(vim.fn.readfile(fake .. "/cwd"), { repo })
end

T["<leader>hP does not block while gh runs"] = function()
  gh_reply({ stdout = vim.json.encode(prs), delay = 1 })
  local start = vim.uv.hrtime()
  press_hP()
  H.eq(child.lua_get("1 + 1"), 2)
  H.eq((vim.uv.hrtime() - start) / 1e6 < 700, true)
  wait_for_list()
end

T["picking a PR opens its diff without checking anything out"] = function()
  press_hP()
  wait_for_list()
  H.fzf_pick(child, "#7", "#7", 1)
  H.wait(child, "vim.fn.tabpagenr('$') == 2", 15000)
  H.wait(
    child,
    [[(function()
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local t = table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, -1, false), "\n")
      if t:find("feature.py", 1, true) then return true end
    end
  end)()]],
    15000
  )
  H.eq(vim.trim(git("branch", "--show-current")), "main")
  H.eq(git("status", "--porcelain"), "")
  H.eq(vim.fn.filereadable(repo .. "/feature.py"), 0)
  H.eq(vim.trim(git("branch", "--list")), "* main")
  H.neq(codediff_refs():find("refs/codediff/pull%-requests/origin/7/head"), nil)
  local base = vim.trim(git("rev-parse", "refs/codediff/pull-requests/origin/7/base"))
  H.eq(base, vim.trim(git("rev-parse", "origin/release")))
  H.eq(H.problems(child), {})
end

T["cancelling the picker opens nothing"] = function()
  press_hP()
  wait_for_list()
  child.type_keys("<Esc>")
  H.wait(child, "vim.bo.filetype ~= 'fzf'", 5000)
  vim.uv.sleep(500)
  H.eq(child.lua_get("vim.fn.tabpagenr('$')"), 1)
  H.eq(codediff_refs(), "")
  H.eq(H.problems(child), {})
end

T["gh failing shows one error with its first stderr line"] = function()
  gh_reply({ code = 1, stderr = "no git remotes found\nsecond line" })
  press_hP()
  H.wait(child, "#_G.__notes > 0", 5000)
  vim.uv.sleep(200)
  local n = notes()
  H.eq(#n, 1)
  H.eq(n[1].level, child.lua_get("vim.log.levels.ERROR"))
  H.neq(n[1].msg:find("no git remotes found", 1, true), nil)
  H.eq(n[1].msg:find("second line", 1, true), nil)
  H.neq(child.lua_get("vim.bo.filetype"), "fzf")
end

T["no open PRs shows one info message"] = function()
  gh_reply({ stdout = "[]" })
  press_hP()
  H.wait(child, "#_G.__notes > 0", 5000)
  vim.uv.sleep(200)
  H.eq(notes(), { { msg = "No open pull requests", level = child.lua_get("vim.log.levels.INFO") } })
  H.neq(child.lua_get("vim.bo.filetype"), "fzf")
end

T["gh missing shows one error"] = function()
  child.lua([[
    local keep = {}
    for dir in vim.env.PATH:gmatch("[^:]+") do
      if vim.fn.executable(dir .. "/gh") ~= 1 then table.insert(keep, dir) end
    end
    vim.env.PATH = table.concat(keep, ":")
  ]])
  H.eq(child.lua_get("vim.fn.executable('gh')"), 0)
  child.lua("_G.__notes = {}")
  H.press(child, " hP") -- the error is shown synchronously, which child.type_keys treats as a failure
  H.wait(child, "#_G.__notes > 0", 5000)
  local n = notes()
  H.eq(#n, 1)
  H.eq(n[1].level, child.lua_get("vim.log.levels.ERROR"))
  H.neq(n[1].msg:find("gh not found", 1, true), nil)
  H.eq(vim.fn.filereadable(fake .. "/args"), 0)
end

return T
