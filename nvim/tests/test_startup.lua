local H = require("helpers")
local child = H.new_child()
local T = H.new_set(child)

T["starts without errors or warnings"] = function()
  -- Visible error messages and WARN/ERROR notifications. (v:errmsg is not
  -- checked: plugins use `silent!` for expected failures, which still sets it.)
  H.eq(H.problems(child), {})
end

T["config root resolves to this repo"] = function()
  H.eq(child.lua_get("vim.g.config_root"), vim.uv.fs_realpath(H.repo .. "/nvim"))
end

-- `nv` and the tmux tests start plain `nvim` (no -u). That must load this
-- checkout's config, not whatever ~/.config/nvim points at.
T["a plain nvim started by a test loads this checkout's config"] = function()
  local root = H.sh({ "nvim", "--headless", "+lua io.stdout:write(vim.g.config_root or 'none')", "+qa!" })
  H.eq(root, vim.uv.fs_realpath(H.repo .. "/nvim"))
end

-- Startup budget: warn (never fail) when a real, interactive-style startup
-- takes longer than 150ms. Uses the median of 5 runs.
T["startup time budget (150ms, warning only)"] = function()
  local budget = 150
  local times = {}
  for i = 1, 5 do
    local log = string.format("%s/startuptime-%d.log", H.tmp, i)
    H.sh({ "nvim", "--headless", "--startuptime", log, "-u", H.init, "+qa!" }, {
      env = { NVIM_V2_TEST = "0" },
    })
    local started
    for _, line in ipairs(vim.fn.readfile(log)) do
      if line:find("NVIM STARTED", 1, true) then started = tonumber(line:match("^(%d+%.%d+)")) end
    end
    assert(started, "no 'NVIM STARTED' line in " .. log)
    table.insert(times, started)
  end
  table.sort(times)
  local median = times[3]
  if median > budget then
    MiniTest.add_note(string.format("Startup median %.1fms is over the %dms budget", median, budget))
  end
  H.expect.no_equality(median, nil)
end

-- Opening a file must stay fast. Python is the main case: the built-in
-- ftplugin probes for a python3 provider unless providers are disabled.
T["opening files is fast (under 300ms each)"] = MiniTest.new_set({
  parametrize = { { "app.py" }, { "README.md" }, { "config.yaml" }, { "main.tf" } },
})
T["opening files is fast (under 300ms each)"]["for"] = function(file)
  local dir = H.tmp .. "/open-" .. vim.uv.hrtime()
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile({ "x = 1" }, dir .. "/" .. file)
  local ms = child.lua(
    string.format(
      "local t = vim.uv.hrtime(); vim.cmd('edit %s'); return (vim.uv.hrtime() - t) / 1e6",
      dir .. "/" .. file
    )
  )
  if ms > 300 then error(string.format("opening %s took %.0fms", file, ms)) end
end

return T
