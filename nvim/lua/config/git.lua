local M = {}

function M.gitsigns_opts()
  -- Solid bar for added lines, dashed bar for changed lines (like VS Code)
  local signs = {
    add = { text = "▎" },
    change = { text = "┆" },
    delete = { text = "▁" },
    topdelete = { text = "▔" },
    changedelete = { text = "┆" },
    untracked = { text = "▎" },
  }
  return {
    signs = signs,
    signs_staged = signs,
    signs_staged_enable = true,
    attach_to_untracked = true,
    current_line_blame = true,
    current_line_blame_opts = { virt_text_pos = "eol", delay = 300, ignore_whitespace = false },
    -- "Jane Doe, 3 days ago • Fix the parser" (uncommitted: "Not Committed Yet")
    current_line_blame_formatter = "<author>, <author_time:%R> • <summary>",
    preview_config = { border = "rounded" },
  }
end

local review_base

--- Toggle the gutter of every buffer between uncommitted changes (gitsigns'
--- default) and everything the checked-out branch changed since its merge base
--- with the default branch. Never fetches, so it uses the refs as they are.
function M.toggle_branch_gutter()
  if review_base then
    review_base = nil
    require("gitsigns").reset_base(true)
    vim.notify("Gutter: your uncommitted changes", vim.log.levels.INFO)
    return
  end
  local status = vim.b.gitsigns_status_dict
  local cwd = status and status.root or vim.fn.getcwd()
  local branch = M.default_branch(cwd)
  if not branch then
    vim.notify("No base branch found", vim.log.levels.WARN)
    return
  end
  local res = vim.system({ "git", "merge-base", branch, "HEAD" }, { cwd = cwd, text = true }):wait()
  if res.code ~= 0 then
    vim.notify("No common history with " .. branch, vim.log.levels.WARN)
    return
  end
  review_base = vim.trim(res.stdout)
  require("gitsigns").change_base(review_base, true)
  vim.notify(string.format("Gutter: changes since %s (%s)", branch, review_base:sub(1, 7)), vim.log.levels.INFO)
end

--- The branch PRs usually merge into, as a ref name: origin's default branch
--- (`origin/HEAD`) when git knows it, otherwise the first of origin/main,
--- origin/master, main, master that exists. nil outside a repo or if none exist.
function M.default_branch(cwd)
  local function git(...)
    local res = vim.system({ "git", ... }, { cwd = cwd, text = true }):wait()
    return res.code == 0 and vim.trim(res.stdout) or nil
  end
  local origin_head = git("symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD")
  if origin_head and origin_head ~= "" then return origin_head end
  for _, ref in ipairs({ "origin/main", "origin/master", "main", "master" }) do
    if git("rev-parse", "--verify", "--quiet", ref .. "^{commit}") then return ref end
  end
end

--- Fetch origin in the background, then call done(ok). ok is false when the
--- fetch failed or timed out; a repo without an origin remote skips the fetch.
function M.fetch_origin(cwd, done)
  local has_origin = vim.system({ "git", "remote", "get-url", "origin" }, { cwd = cwd }):wait().code == 0
  if not has_origin then return done(true) end
  vim.system(
    { "git", "fetch", "--quiet", "origin" },
    { cwd = cwd, timeout = 15000, env = { GIT_TERMINAL_PROMPT = "0" } },
    vim.schedule_wrap(function(res) done(res.code == 0) end)
  )
end

--- Prompt for a ref (default: the merge base with the default branch, like a
--- GitHub PR) while origin is fetched, then open the diff view against it.
function M.diff_against_branch()
  local cwd = vim.fn.getcwd()
  local fetch_ok, ref
  local function open()
    if fetch_ok == nil or not ref then return end
    if not fetch_ok then
      vim.notify("Couldn't fetch origin, so the diff uses the last fetched state", vim.log.levels.WARN)
    end
    vim.cmd("CodeDiff " .. ref)
  end
  M.fetch_origin(cwd, function(ok)
    fetch_ok = ok
    open()
  end)
  local default = (M.default_branch(cwd) or "main") .. "..."
  vim.ui.input({ prompt = "Diff against (branch, tag, commit): ", default = default }, function(input)
    if input and input ~= "" then
      ref = input
      open()
    end
  end)
end

--- Git keymaps. Global so which-key lists them everywhere; outside a git repo
--- the gitsigns ones do nothing.
function M.keymaps()
  local map = vim.keymap.set
  local gs = function(fn, ...)
    local args = { ... }
    return function() require("gitsigns")[fn](unpack(args)) end
  end
  map("n", "]h", gs("nav_hunk", "next"), { desc = "Next change" })
  map("n", "[h", gs("nav_hunk", "prev"), { desc = "Previous change" })
  map("n", "<leader>hp", gs("preview_hunk"), { desc = "Preview change" })
  map("n", "<leader>hr", gs("reset_hunk"), { desc = "Undo change (reset hunk)" })
  map("n", "<leader>hb", gs("toggle_current_line_blame"), { desc = "Toggle inline blame" })
  map("n", "<leader>hB", gs("blame_line", { full = true }), { desc = "Blame popup (full commit)" })
  map("n", "<leader>hg", M.toggle_branch_gutter, { desc = "Gutter: toggle PR changes" })
  map(
    "n",
    "<leader>hc",
    function() require("fzf-lua").git_status({ previewer = false, winopts = { height = 0.5, width = 0.6 } }) end,
    { desc = "Changed files" }
  )
  map("n", "<leader>hd", "<cmd>CodeDiff<cr>", { desc = "Review changes (diff view)" })
  map("n", "<leader>hD", M.diff_against_branch, { desc = "Diff against a branch (like a GitHub PR)" })
  map("n", "<leader>hf", "<cmd>CodeDiff history %<cr>", { desc = "File history" })
  map("n", "<leader>ho", "<cmd>Octo pr list<cr>", { desc = "GitHub PRs" })
  map("n", "<leader>hO", "<cmd>Octo review<cr>", { desc = "Review the checked-out PR" })
  map("n", "<leader>hP", function() require("config.github").pick_pr() end, { desc = "Open a PR's diff (no checkout)" })
end

return M
