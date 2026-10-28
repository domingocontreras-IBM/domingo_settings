-- Project virtualenv discovery (uv puts `.venv` in the project root).
-- Both the language servers and the format keymap use these, so the editor
-- runs the same ruff version and Python as `uv run` in that project.
local M = {}

local markers = { "pyproject.toml", "uv.lock", ".venv", "setup.py", "setup.cfg", "requirements.txt", ".git" }

--- Project root for a buffer or a path.
function M.root(source)
  return vim.fs.root(source or 0, markers)
end

--- Path to an executable inside <root>/.venv/bin, or nil.
function M.venv_bin(root, name)
  if not root then return nil end
  local path = root .. "/.venv/bin/" .. name
  if vim.uv.fs_stat(path) then return path end
end

--- The ruff to run for a project: the project's .venv/bin/ruff if present,
--- otherwise Mason's ruff (on PATH).
function M.ruff(root)
  return M.venv_bin(root, "ruff") or "ruff"
end

return M
