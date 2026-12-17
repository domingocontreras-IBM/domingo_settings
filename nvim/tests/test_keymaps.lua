-- Keeps KEYMAPS.md and the real keymaps in sync, in both directions:
--   1. every row in KEYMAPS.md exists as a mapping with the documented description
--   2. every <leader> mapping in the config is documented in KEYMAPS.md
-- Sections whose heading contains "inside" (keys that only exist in a plugin
-- window, e.g. the file tree) or starts with "Built-in" are checked elsewhere
-- or not at all.
local H = require("helpers")
local child = H.new_child()
local T = H.new_set(child)

local function parse_doc()
  local rows, section = {}, ""
  for _, line in ipairs(vim.fn.readfile(H.repo .. "/KEYMAPS.md")) do
    local heading = line:match("^##+%s+(.+)")
    if heading then section = heading end
    local keys, modes, action = line:match("^|%s*`(.-)`%s*|%s*([%a%s]-)%s*|%s*(.-)%s*|$")
    local global = not section:find("inside") and not section:find("^Built%-in") and not section:find("^tmux")
    -- rows whose mode isn't an nvim mode (tmux "prefix"/"copy") are checked in test_tmux.lua
    if keys and global and not modes:find("prefix") and not modes:find("copy") then
      for mode in modes:gmatch("%a") do
        table.insert(rows, { keys = keys, mode = mode, action = action, section = section })
      end
    end
  end
  return rows
end

T["KEYMAPS.md has entries"] = function() H.expect.no_equality(#parse_doc(), 0) end

T["every documented keymap exists with the documented description"] = function()
  local problems = {}
  for _, row in ipairs(parse_doc()) do
    local m = child.lua(
      "local m = vim.fn.maparg(...); if vim.tbl_isempty(m) then return nil end; return { desc = m.desc }",
      { row.keys, row.mode, false, true }
    )
    if m == nil or m == vim.NIL then
      table.insert(problems, string.format("missing: %s (%s) [%s]", row.keys, row.mode, row.section))
    elseif m.desc ~= row.action then
      table.insert(
        problems,
        string.format("%s (%s): doc says %q, mapping says %q", row.keys, row.mode, row.action, tostring(m.desc))
      )
    end
  end
  H.eq(problems, {})
end

T["every <leader> mapping is documented"] = function()
  local documented = {}
  for _, row in ipairs(parse_doc()) do
    local lhs = child.lua("return vim.api.nvim_replace_termcodes(...)", { row.keys, true, true, true })
    documented[row.mode .. lhs] = true
  end
  local missing = child.lua(
    [[
    local documented = ...
    local out = {}
    for _, mode in ipairs({ "n", "x", "i" }) do
      for _, m in ipairs(vim.api.nvim_get_keymap(mode)) do
        local doc_mode = mode == "x" and "v" or mode
        local lhs = vim.api.nvim_replace_termcodes(m.lhs, true, true, true)
        if lhs:sub(1, 1) == " " and not documented[doc_mode .. lhs] and not m.lhs:find("<Plug>") then
          table.insert(out, string.format("%s (%s) %s", m.lhs, doc_mode, m.desc or ""))
        end
      end
    end
    table.sort(out)
    return out
  ]],
    { documented }
  )
  H.eq(missing, {})
end

T["leader mappings all have descriptions (shown by which-key)"] = function()
  local undescribed = child.lua([[
    local out = {}
    for _, mode in ipairs({ "n", "x" }) do
      for _, m in ipairs(vim.api.nvim_get_keymap(mode)) do
        if m.lhs:sub(1, 1) == " " and (m.desc == nil or m.desc == "") then table.insert(out, m.lhs) end
      end
    end
    return out
  ]])
  H.eq(undescribed, {})
end

return T
