-- deps.lock and what Homebrew has installed. Used by test_dependencies.lua and
-- `make lock` (nvim/tests/update_lock.lua).
local M = {}

M.kinds = { brew = 3, bin = 5 }

--- Entries of deps.lock: { line = n, kind = "brew", name = "tmux", version = "3.7c", fields = {...} }.
--- `bin` entries also have `url` and `sha256`.
function M.read(path)
  local entries = {}
  for n, line in ipairs(vim.fn.readfile(path)) do
    if line:match("%S") and not line:match("^%s*#") then
      local fields = vim.split(vim.trim(line), "%s+")
      local e = { line = n, kind = fields[1], name = fields[2], version = fields[3], fields = fields }
      if e.kind == "bin" then
        e.url, e.sha256 = fields[4], fields[5]
      end
      table.insert(entries, e)
    end
  end
  return entries
end

function M.brews(entries)
  return vim.tbl_filter(function(e) return e.kind == "brew" end, entries)
end

function M.bins(entries)
  return vim.tbl_filter(function(e) return e.kind == "bin" end, entries)
end

--- Where install.sh keeps a release binary's version.
function M.bin_dir(home, e) return home .. "/.local/share/domingo_settings/bin/" .. e.name .. "-" .. e.version end

--- Release binaries that aren't installed, linked, or running at their deps.lock version.
function M.bin_problems(entries, home)
  local out = {}
  for _, e in ipairs(M.bins(entries)) do
    local link = home .. "/.local/bin/" .. e.name
    local want = vim.uv.fs_realpath(M.bin_dir(home, e) .. "/" .. e.name)
    local target = vim.uv.fs_realpath(link)
    if not target then
      table.insert(out, ("%s: not installed. Run ./install.sh."):format(e.name))
    elseif target ~= want then
      table.insert(
        out,
        ("%s: ~/.local/bin/%s points to %s, not %s-%s. Run ./install.sh."):format(
          e.name,
          e.name,
          target,
          e.name,
          e.version
        )
      )
    else
      local res = vim.system({ link, "--version" }, { text = true }):wait(5000)
      local said = vim.trim(res.stdout or "")
      if not said:find(e.version, 1, true) then
        table.insert(
          out,
          ('%s: --version says "%s", deps.lock has %s. Run ./install.sh, and don\'t use %s update.'):format(
            e.name,
            said,
            e.version,
            e.name
          )
        )
      end
    end
  end
  return out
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
