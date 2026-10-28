local H = require("helpers")
local child = H.new_child()
local T = H.new_set(child)

T["starts without errors or warnings"] = function()
  H.eq(H.problems(child), {})
  H.eq(child.lua_get("vim.v.errmsg"), "")
end

T["config root resolves to this repo"] = function()
  H.eq(child.lua_get("vim.g.config_root"), vim.uv.fs_realpath(H.repo .. "/nvim"))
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

return T
