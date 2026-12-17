-- `make lint` runs this with `nvim -l`: every tracked Lua file must compile.
local files = vim.fn.systemlist({ "git", "ls-files", "--", "*.lua" })
assert(vim.v.shell_error == 0, "git ls-files failed")

local failed = 0
for _, file in ipairs(files) do
  local chunk, err = loadfile(file)
  if not chunk then
    failed = failed + 1
    io.stderr:write(err .. "\n")
  end
end

io.stdout:write(string.format("%d Lua files checked, %d with syntax errors\n", #files, failed))
os.exit(failed == 0 and 0 or 1)
