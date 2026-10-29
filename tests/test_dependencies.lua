-- Every Homebrew dependency in DEPENDENCIES.md is installed. A missing tool
-- (e.g. ripgrep) otherwise shows up as subtle behavior changes, like the file
-- picker listing gitignored files.
local H = require("helpers")
local T = MiniTest.new_set()

local function brew_list()
  for _, line in ipairs(vim.fn.readfile(H.repo .. "/DEPENDENCIES.md")) do
    local pkgs = line:match("^brew install (.+)$")
    if pkgs then return vim.split(vim.trim(pkgs), "%s+") end
  end
  error("no `brew install` line in DEPENDENCIES.md")
end

local binaries = { neovim = "nvim", ripgrep = "rg" }

T["every brew dependency is on PATH"] = function()
  local missing = {}
  for _, pkg in ipairs(brew_list()) do
    local bin = binaries[pkg] or pkg
    if vim.fn.executable(bin) == 0 then table.insert(missing, pkg) end
  end
  H.eq(missing, {})
end

T["neovim is 0.12 or newer"] = function()
  H.eq(vim.fn.has("nvim-0.12"), 1)
end

return T
