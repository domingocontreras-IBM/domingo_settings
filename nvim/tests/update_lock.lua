-- `make lock`: write the installed Homebrew versions into deps.lock.
package.path = vim.fn.getcwd() .. "/nvim/tests/?.lua;" .. package.path
local L = require("locks")
local path = vim.fn.getcwd() .. "/deps.lock"
local lines = vim.fn.readfile(path)
local brews = L.brews(L.read(path))
local installed = L.brew_state(vim.tbl_map(function(e) return e.name end, brews))
local failed = false
for _, e in ipairs(brews) do
  local have = installed[e.name]
  if not have or #have ~= 1 then
    io.stderr:write(("skip %s: installed %s\n"):format(e.name, have and table.concat(have, " ") or "nothing"))
    failed = true
  elseif have[1] ~= e.version then
    lines[e.line] = ("brew %s %s"):format(e.name, have[1])
    print(("%s %s -> %s"):format(e.name, e.version, have[1]))
  end
end
vim.fn.writefile(lines, path)
if failed then os.exit(1) end
