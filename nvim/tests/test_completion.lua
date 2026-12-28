-- The completion menu (blink.cmp) driven with real keystrokes. The Lua cases
-- complete a name that only exists in the file, so the result is the same
-- whether lua_ls or the buffer source answers first.
local H = require("helpers")
local child = H.new_child()
local T = H.new_set(child)

local menu_open = "require('blink.cmp').is_menu_visible()"
local providers = "require('blink.cmp.sources.lib').get_enabled_provider_ids('default')"
-- blink.cmp only starts listening for typed keys once its async fuzzy matcher
-- check (a git subprocess) returns, so keys typed before that are never seen.
local blink_listening = "require('blink.cmp.completion.trigger').buffer_events ~= nil"

local function edit(name, lines)
  local dir = string.format("%s/completion-%d", H.tmp, vim.uv.hrtime())
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile(lines, dir .. "/" .. name)
  child.cmd("edit " .. vim.fn.fnameescape(dir .. "/" .. name))
  H.wait(child, blink_listening, 10000)
end

-- True once blink has finished every request for the context typed at `line`,
-- including the case where cached results answer it without a new event.
local function settled_on(line)
  return string.format(
    [[(function()
      local context = require('blink.cmp.completion.trigger').context
      local queue = require('blink.cmp.sources.lib').completions_queue
      return context ~= nil and context.line == %q and queue ~= nil and queue.id == context.id
        and queue.cached_items_by_provider ~= nil and queue.queued_request_context == nil
        and queue.request.status ~= require('blink.cmp.lib.async').STATUS.RUNNING
    end)()]],
    line
  )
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
  parametrize = {
    { "notes.md", "markdown" },
    { "notes.txt", "text" },
    { "COMMIT_EDITMSG", "gitcommit" },
    { "pr-comment", "octo" },
  },
})

T["prose"]["offers no buffer words and Enter makes a newline"] = function(name, filetype)
  edit(name, { "Elephants remember everything elephants see." })
  if child.bo.filetype == "" then child.bo.filetype = filetype end
  H.eq(child.bo.filetype, filetype)
  child.lua([[
    _G.__offered = {}
    require("blink.cmp.sources.lib").completions_emitter:on(function(e)
      for source, items in pairs(e.items) do
        for _, item in ipairs(items) do table.insert(_G.__offered, source .. ":" .. item.label) end
      end
    end)
  ]])
  child.type_keys("Go", "eleph")
  H.wait(child, settled_on("eleph"))
  H.eq(child.lua_get("require('blink.cmp.completion.trigger').context.providers"), { "lsp", "path" })
  H.eq(child.lua_get("_G.__offered"), {})
  H.eq(child.lua_get(menu_open), false)
  child.type_keys("<CR>")
  wait_lines({ "Elephants remember everything elephants see.", "eleph", "" })
  H.eq(child.lua_get(providers), { "lsp", "path" })
end

return T
