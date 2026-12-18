local M = {}

local gh_list_args = { "pr", "list", "--json", "number,title,author,headRefName,baseRefName,isDraft", "--limit", "100" }

--- "#123  Fix the parser  (jane, fix-parser)", with "[draft] " before the title of drafts.
local function format_pr(pr)
  local author = type(pr.author) == "table" and pr.author.login or "?"
  local draft = pr.isDraft and "[draft] " or ""
  return string.format("#%d  %s%s  (%s, %s)", pr.number, draft, pr.title, author, pr.headRefName)
end

local function open_pr(pr, cwd)
  vim.cmd({
    cmd = "CodeDiff",
    args = { "--repo", cwd, "pr", tostring(pr.number), "--base", pr.baseRefName },
  })
end

local function pick(prs, cwd)
  local by_line, lines = {}, {}
  for _, pr in ipairs(prs) do
    local line = format_pr(pr)
    by_line[line] = pr
    table.insert(lines, line)
  end
  require("fzf-lua").fzf_exec(lines, {
    prompt = "Pull requests> ",
    previewer = false,
    winopts = { height = 0.5, width = 0.6 },
    actions = {
      enter = function(selected)
        local pr = selected and by_line[selected[1]]
        if pr then open_pr(pr, cwd) end
      end,
    },
  })
end

local function on_list(res, cwd)
  if res.code ~= 0 then
    local first = vim.split(vim.trim(res.stderr or ""), "\n")[1]
    vim.notify("gh pr list failed: " .. (first ~= "" and first or ("exit code " .. res.code)), vim.log.levels.ERROR)
    return
  end
  local ok, prs = pcall(vim.json.decode, res.stdout or "")
  if not ok or type(prs) ~= "table" then
    vim.notify("gh pr list returned output that isn't JSON", vim.log.levels.ERROR)
    return
  end
  if #prs == 0 then
    vim.notify("No open pull requests", vim.log.levels.INFO)
    return
  end
  pick(prs, cwd)
end

--- List the open PRs of the repo in the current directory (via gh, without
--- blocking) and open the chosen one with `:CodeDiff pr`, which fetches it into
--- hidden refs without checking anything out.
function M.pick_pr()
  if vim.fn.executable("gh") ~= 1 then
    vim.notify("gh not found (brew install gh, then gh auth login)", vim.log.levels.ERROR)
    return
  end
  local cwd = vim.fn.getcwd()
  local cmd = vim.list_extend({ "gh" }, gh_list_args)
  vim.system(cmd, { cwd = cwd, text = true }, function(res)
    vim.schedule(function() on_list(res, cwd) end)
  end)
end

return M
