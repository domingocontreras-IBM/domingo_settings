-- deps.lock and what Homebrew has installed. Used by test_dependencies.lua and
-- `make lock` (nvim/tests/update_lock.lua).
local M = {}

M.kinds = { brew = 3 }

--- Entries of deps.lock: { line = n, kind = "brew", name = "tmux", version = "3.7c", fields = {...} }
function M.read(path)
  local entries = {}
  for n, line in ipairs(vim.fn.readfile(path)) do
    if line:match("%S") and not line:match("^%s*#") then
      local fields = vim.split(vim.trim(line), "%s+")
      table.insert(entries, { line = n, kind = fields[1], name = fields[2], version = fields[3], fields = fields })
    end
  end
  return entries
end

function M.brews(entries)
  return vim.tbl_filter(function(e) return e.kind == "brew" end, entries)
end

--- name -> list of installed versions, and the set of pinned names. Local reads only.
function M.brew_state(names)
  local installed, pinned = {}, {}
  local list = vim.system(vim.list_extend({ "brew", "list", "--versions" }, names), { text = true }):wait()
  for _, line in ipairs(vim.split(list.stdout or "", "\n", { trimempty = true })) do
    local fields = vim.split(line, " ")
    installed[table.remove(fields, 1)] = fields
  end
  local pins = vim.system({ "brew", "list", "--pinned" }, { text = true }):wait()
  for _, name in ipairs(vim.split(pins.stdout or "", "\n", { trimempty = true })) do
    pinned[name] = true
  end
  return installed, pinned
end

function M.brew_problems(entries, installed, pinned)
  local out = {}
  for _, e in ipairs(M.brews(entries)) do
    local have = installed[e.name]
    if not have then
      table.insert(
        out,
        ("%s: not installed. Run brew install %s, then make lock if it isn't %s."):format(e.name, e.name, e.version)
      )
    elseif #have > 1 then
      table.insert(
        out,
        ("%s: several versions installed (%s). Run brew cleanup %s."):format(e.name, table.concat(have, " "), e.name)
      )
    elseif have[1] ~= e.version then
      table.insert(
        out,
        ("%s: deps.lock has %s, Homebrew has %s. If you upgraded on purpose, run make lock; Homebrew can't go back to %s."):format(
          e.name,
          e.version,
          have[1],
          e.version
        )
      )
    end
    if have and not pinned[e.name] then
      table.insert(out, ("%s: not pinned, so brew upgrade would move it. Run brew pin %s."):format(e.name, e.name))
    end
  end
  return out
end

return M
