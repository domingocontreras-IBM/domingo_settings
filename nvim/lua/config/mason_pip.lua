-- Mason installs Python tools (basedpyright) with the pip bundled in a fresh
-- virtualenv. On this machine ~/.pip/pip.conf sets `use-deprecated =
-- legacy-certs`, which pip older than 24.2 rejects, so the install fails.
-- While a Mason install is running, point pip at an empty config instead.
-- Nothing else (your shell, uv, project venvs) is affected.
local M = {}

function M.setup()
  local registry = require("mason-registry")
  local active, saved = 0, nil

  registry:on("package:install:handle", function()
    if active == 0 then
      saved = vim.uv.os_getenv("PIP_CONFIG_FILE")
      vim.uv.os_setenv("PIP_CONFIG_FILE", "/dev/null")
    end
    active = active + 1
  end)

  local function finished()
    active = math.max(0, active - 1)
    if active > 0 then return end
    if saved then
      vim.uv.os_setenv("PIP_CONFIG_FILE", saved)
    else
      vim.uv.os_unsetenv("PIP_CONFIG_FILE")
    end
  end
  registry:on("package:install:success", finished)
  registry:on("package:install:failed", finished)
end

return M
