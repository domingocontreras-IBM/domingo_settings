-- The completion menu (blink.cmp) driven with real keystrokes. The Lua cases
-- complete a name that only exists in the file, so the result is the same
-- whether lua_ls or the buffer source answers first.
local H = require("helpers")
local child = H.new_child()
local T = H.new_set(child)

local menu_open = "require('blink.cmp').is_menu_visible()"
local providers = "require('blink.cmp.sources.lib').get_enabled_provider_ids('default')"

local function edit(name, lines)
  local dir = string.format("%s/completion-%d", H.tmp, vim.uv.hrtime())
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile(lines, dir .. "/" .. name)
  child.cmd("edit " .. vim.fn.fnameescape(dir .. "/" .. name))
end

local function nothing_selected()
  return child.lua("return require('blink.cmp.completion.list').selected_item_idx == nil")
end

local function wait_lines(expected)
  local ok = pcall(
    H.wait,
    child,
    "vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), " .. vim.inspect(expected) .. ")",
    3000
  )
  if not ok then H.eq(child.api.nvim_buf_get_lines(0, 0, -1, false), expected) end
end

local function type_in_lua(word)
  edit("main.lua", { "local zebrafish_counter = 1" })
  child.type_keys("Go", word)
  H.wait(child, menu_open, 10000)
end

T["code: the menu opens with nothing selected and Enter makes a newline"] = function()
  type_in_lua("zebraf")
  H.eq(nothing_selected(), true)
  child.type_keys("<CR>")
  wait_lines({ "local zebrafish_counter = 1", "zebraf", "" })
  H.eq(child.lua_get(providers), { "lsp", "path", "buffer" })
end

T["code: Enter accepts an item picked with C-n"] = function()
  type_in_lua("zebraf")
  H.eq(nothing_selected(), true)
  child.type_keys("<C-n>")
  H.wait(child, "require('blink.cmp.completion.list').selected_item_idx == 1")
  child.type_keys("<CR>")
  wait_lines({ "local zebrafish_counter = 1", "zebrafish_counter" })
end

T["code: Tab accepts the first item when nothing is selected"] = function()
  type_in_lua("zebraf")
  H.eq(nothing_selected(), true)
  child.type_keys("<Tab>")
  wait_lines({ "local zebrafish_counter = 1", "zebrafish_counter" })
end

T["code: C-e closes the menu and C-Space opens it again"] = function()
  type_in_lua("zebraf")
  child.type_keys("<C-e>")
  H.wait(child, "not " .. menu_open)
  H.eq(child.api.nvim_get_current_line(), "zebraf")
  child.type_keys("<C-Space>")
  H.wait(child, menu_open)
end

T["prose"] = MiniTest.new_set({
  parametrize = { { "notes.md", "markdown" }, { "notes.txt", "text" }, { "COMMIT_EDITMSG", "gitcommit" } },
})

T["prose"]["offers no buffer words and Enter makes a newline"] = function(name, filetype)
  edit(name, { "Elephants remember everything elephants see." })
  H.eq(child.bo.filetype, filetype)
  child.lua([[
    _G.__offered, _G.__answered = {}, false
    require("blink.cmp.sources.lib").completions_emitter:on(function(e)
      for source, items in pairs(e.items) do
        for _, item in ipairs(items) do table.insert(_G.__offered, source .. ":" .. item.label) end
      end
      if e.context.get_line() == "eleph" then _G.__answered = true end
    end)
  ]])
  child.type_keys("Go", "eleph")
  H.wait(child, "_G.__answered")
  H.eq(child.lua_get("_G.__offered"), {})
  H.eq(child.lua_get(menu_open), false)
  child.type_keys("<CR>")
  wait_lines({ "Elephants remember everything elephants see.", "eleph", "" })
  H.eq(child.lua_get(providers), { "lsp", "path" })
end

return T
