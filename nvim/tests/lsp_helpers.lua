-- LSP-specific test helpers.
local H = require("helpers")
local L = {}

L.mason_ruff = vim.fn.stdpath("data") .. "/mason/bin/ruff"

--- Wait until all named clients are attached to the current buffer and initialized.
function L.wait_clients(child, names, timeout)
  H.wait(
    child,
    string.format(
      [[(function()
        for _, n in ipairs(%s) do
          local c = vim.lsp.get_clients({ bufnr = 0, name = n })[1]
          if not c or not c.initialized then return false end
        end
        return true
      end)()]],
      vim.inspect(names)
    ),
    timeout or 30000
  )
end

--- Names of clients attached to the current buffer, sorted.
function L.clients(child)
  return child.lua([[
    local out = {}
    for _, c in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do table.insert(out, c.name) end
    table.sort(out)
    return out
  ]])
end

--- Wait for a diagnostic whose source/message match the given Lua patterns.
function L.wait_diagnostic(child, source, message, timeout)
  H.wait(
    child,
    string.format(
      [[(function()
        for _, d in ipairs(vim.diagnostic.get(0)) do
          if (d.source or ""):lower():find(%q) and d.message:find(%q) then return true end
        end
      end)()]],
      source:lower(),
      message
    ),
    timeout or 30000
  )
end

--- Python project fixture with a real uv venv. With `fake_ruff`, .venv/bin/ruff
--- is a wrapper that logs each call to <root>/ruff-calls.log and runs Mason's ruff.
function L.python_project(opts)
  opts = opts or {}
  local root = H.fixture("pyproject")
  if opts.venv ~= false then
    H.sh({ "uv", "venv", "-q", "--no-config", "--python", vim.fn.exepath("python3"), root .. "/.venv" })
    if opts.fake_ruff then
      local wrapper = root .. "/.venv/bin/ruff"
      vim.fn.writefile({
        "#!/bin/sh",
        string.format('echo "$@" >> %q', root .. "/ruff-calls.log"),
        string.format('exec %q "$@"', L.mason_ruff),
      }, wrapper)
      vim.uv.fs_chmod(wrapper, tonumber("755", 8))
    end
  end
  return root
end

return L
