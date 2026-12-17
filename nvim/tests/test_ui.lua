local H = require("helpers")
local child = H.new_child()

local long_fn = { "class Service:", "    def run(self):" }
for i = 1, 60 do
  table.insert(long_fn, "        x" .. i .. " = " .. i)
end
table.insert(long_fn, "        return x1")

local files = {
  [".gitignore"] = "ignored.txt\n",
  [".env.example"] = "KEY=value\n",
  ["README.md"] = "# Demo\n",
  ["src/app.py"] = table.concat(long_fn, "\n") .. "\n",
  ["src/util.py"] = "def helper():\n    return 1\n",
  ["nested/dir/deep.py"] = "VALUE = 1\n",
  ["data.csv"] = "name,age,city\nann,31,denver\nbob,45,austin\n",
}

local repo
local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      repo = H.git_repo(files)
      vim.fn.writefile({ "local scratch" }, repo .. "/ignored.txt")
      child.setup({ cwd = repo })
    end,
    post_once = child.stop,
  },
})

local function wins_with_ft(ft)
  return child.lua(
    string.format(
      [[return #vim.tbl_filter(function(w) return vim.bo[vim.api.nvim_win_get_buf(w)].filetype == %q end, vim.api.nvim_list_wins())]],
      ft
    )
  )
end

local function buf_lines_of_ft(ft)
  return child.lua(string.format(
    [[for _, w in ipairs(vim.api.nvim_list_wins()) do
        local b = vim.api.nvim_win_get_buf(w)
        if vim.bo[b].filetype == %q then return vim.api.nvim_buf_get_lines(b, 0, -1, false) end
      end
      return {}]],
    ft
  ))
end

local function contains(lines, text)
  for _, l in ipairs(lines) do
    if l:find(text, 1, true) then return true end
  end
  return false
end

local function tree_text() return table.concat(buf_lines_of_ft("neo-tree"), "\n") end

-- Picker ---------------------------------------------------------------------
T["picker"] = MiniTest.new_set()

T["picker"]["<leader>ff lists dotfiles but not gitignored files, and opens the pick"] = function()
  child.type_keys(" ff")
  H.wait(child, "vim.bo.filetype == 'fzf'", 10000)
  H.wait(
    child,
    [[(function()
    local t = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
    return t:find(".env.example", 1, true) and t:find("deep.py", 1, true)
  end)()]],
    10000
  )
  local text = table.concat(child.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
  H.eq(text:find("ignored.txt", 1, true), nil)
  H.eq(text:find(".git/", 1, true), nil)
  H.fzf_pick(child, "deep.py", "deep.py", 1)
  H.wait(child, "vim.fn.expand('%:t') == 'deep.py'", 10000)
end

T["picker"]["<leader>fg searches file contents"] = function()
  child.type_keys(" fg")
  H.wait(child, "vim.bo.filetype == 'fzf'", 10000)
  -- live grep runs rg on each keystroke; wait for the result before picking
  H.wait(child, [[table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n"):find("> ", 1, true) ~= nil]], 10000)
  child.type_keys("def helper")
  H.wait(
    child,
    [[table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n"):find("util.py", 1, true) ~= nil]],
    10000
  )
  child.type_keys("<CR>")
  H.wait(child, "vim.fn.expand('%:t') == 'util.py'", 10000)
end

T["picker"]["uses the telescope layout with a preview"] = function()
  child.type_keys(" ff")
  H.wait(child, "vim.bo.filetype == 'fzf'", 10000)
  -- list window + preview window are both floating
  H.wait(
    child,
    [[#vim.tbl_filter(function(w) return vim.api.nvim_win_get_config(w).relative ~= "" end, vim.api.nvim_list_wins()) >= 2]],
    10000
  )
  child.type_keys("<Esc>")
end

T["picker"]["vim.ui.select (code actions) uses the picker"] = function()
  child.lua([[vim.ui.select({ "first", "second" }, { prompt = "Pick" }, function(choice) _G.__choice = choice end)]])
  H.fzf_pick(child, "2/2", "second", 1)
  H.wait(child, "_G.__choice == 'second'", 10000)
end

-- File explorer ----------------------------------------------------------------
T["explorer"] = MiniTest.new_set()

T["explorer"]["<leader>n toggles a left side panel"] = function()
  child.cmd("edit README.md")
  child.type_keys(" n")
  H.wait(child, "vim.bo[vim.api.nvim_win_get_buf(vim.fn.win_getid(1))].filetype == 'neo-tree'", 10000)
  H.eq(child.lua_get("vim.fn.win_screenpos(vim.fn.win_getid(1))[2]"), 1) -- leftmost column
  child.type_keys(" n")
  H.wait(
    child,
    "#vim.tbl_filter(function(w) return vim.bo[vim.api.nvim_win_get_buf(w)].filetype == 'neo-tree' end, vim.api.nvim_list_wins()) == 0",
    5000
  )
end

T["explorer"]["shows dotfiles, hides .git, dims gitignored files"] = function()
  child.type_keys(" n")
  H.wait(
    child,
    [[(function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local b = vim.api.nvim_win_get_buf(w)
      if vim.bo[b].filetype == "neo-tree" then
        local t = table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), "\n")
        return t:find("ignored.txt", 1, true) ~= nil
      end
    end
  end)()]],
    10000
  )
  local text = tree_text()
  H.expect.no_equality(text:find(".env.example", 1, true), nil)
  H.expect.no_equality(text:find(".gitignore", 1, true), nil)
  H.eq(text:find("%.git\n") or text:find("%.git$"), nil)
  -- the ignored file is drawn with the dimmed git-ignored highlight
  H.wait(
    child,
    [[(function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local b = vim.api.nvim_win_get_buf(w)
      if vim.bo[b].filetype == "neo-tree" then
        for row, line in ipairs(vim.api.nvim_buf_get_lines(b, 0, -1, false)) do
          if line:find("ignored.txt", 1, true) then
            for _, m in ipairs(vim.api.nvim_buf_get_extmarks(b, -1, { row - 1, 0 }, { row - 1, -1 }, { details = true })) do
              if m[4].hl_group == "NeoTreeGitIgnored" then return true end
            end
          end
        end
      end
    end
  end)()]],
    10000
  )
end

T["explorer"]["follows the current file"] = function()
  child.cmd("edit nested/dir/deep.py")
  child.type_keys(" n")
  H.wait(
    child,
    [[(function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local b = vim.api.nvim_win_get_buf(w)
      if vim.bo[b].filetype == "neo-tree" then
        local row = vim.api.nvim_win_get_cursor(w)[1]
        return (vim.api.nvim_buf_get_lines(b, row - 1, row, false)[1] or ""):find("deep.py", 1, true) ~= nil
      end
    end
  end)()]],
    10000
  )
end

T["explorer"]["IDE-style keys inside the tree"] = function()
  local expected = {
    l = "open",
    ["<cr>"] = "open",
    h = "close_node",
    v = "open_vsplit",
    s = "open_vsplit",
    S = "open_split",
    A = "add_directory",
    d = "delete",
    r = "rename",
    y = "copy_to_clipboard",
    x = "cut_to_clipboard",
    p = "paste_from_clipboard",
    H = "toggle_hidden",
    R = "refresh",
    ["?"] = "show_help",
  }
  local mappings = child.lua([[
    local out = {}
    for k, v in pairs(require("neo-tree").ensure_config().window.mappings) do out[k] = type(v) == "table" and v[1] or v end
    return out
  ]])
  for key, command in pairs(expected) do
    H.eq({ key, mappings[key] }, { key, command })
  end
  H.eq(mappings.a, "add")
  H.eq(mappings.P, "toggle_preview")
end

T["explorer"]["every key in the cheatsheet's tree section is mapped"] = function()
  local rows, in_section = {}, false
  for _, line in ipairs(vim.fn.readfile(H.repo .. "/KEYMAPS.md")) do
    if line:match("^## ") then in_section = line:find("inside the tree", 1, true) ~= nil end
    local key = in_section and line:match("^|%s*`(.-)`")
    if key and key ~= "Keys" then table.insert(rows, key) end
  end
  H.expect.no_equality(#rows, 0)
  local mappings = child.lua([[
    local out = {}
    for k, v in pairs(require("neo-tree").ensure_config().window.mappings) do
      if v ~= "none" then out[k] = true end
    end
    return out
  ]])
  for _, key in ipairs(rows) do
    H.eq({ key, mappings[key] }, { key, true })
  end
end

T["explorer"]["v opens the file in a split on the right"] = function()
  child.cmd("edit README.md")
  child.type_keys(" n")
  H.wait(child, "vim.bo.filetype == 'neo-tree'", 10000)
  child.lua([[
    for row, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
      if line:find(".env.example", 1, true) then vim.api.nvim_win_set_cursor(0, { row, 0 }) end
    end
  ]])
  child.type_keys("v")
  H.wait(child, "vim.fn.expand('%:t') == '.env.example'", 10000)
  local editors = child.lua([[
    local out = {}
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      local b = vim.api.nvim_win_get_buf(w)
      if vim.bo[b].filetype ~= "neo-tree" and vim.api.nvim_win_get_config(w).relative == "" then
        table.insert(out, { name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":t"), col = vim.fn.win_screenpos(w)[2] })
      end
    end
    table.sort(out, function(a, b) return a.col < b.col end)
    return vim.tbl_map(function(x) return x.name end, out)
  ]])
  H.eq(editors, { "README.md", ".env.example" })
end

T["explorer"]["a creates a new file"] = function()
  child.type_keys(" n")
  H.wait(child, "vim.bo.filetype == 'neo-tree'", 10000)
  child.lua("vim.api.nvim_win_set_cursor(0, { 1, 0 })")
  child.type_keys("a")
  H.wait(child, "vim.bo.buftype == 'prompt' or vim.fn.mode() == 'i'", 5000)
  child.type_keys("made-in-tree.txt<CR>")
  H.wait(child, string.format("vim.uv.fs_stat(%q) ~= nil", repo .. "/made-in-tree.txt"), 5000)
end

T["explorer"]["files created outside nvim show up without a refresh"] = function()
  child.type_keys(" n")
  H.wait(child, "vim.bo.filetype == 'neo-tree'", 10000)
  vim.fn.writefile({ "x" }, repo .. "/from-kiro.txt")
  H.wait(
    child,
    [[(function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local b = vim.api.nvim_win_get_buf(w)
      if vim.bo[b].filetype == "neo-tree" then
        return table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), "\n"):find("from-kiro.txt", 1, true) ~= nil
      end
    end
  end)()]],
    10000
  )
end

T["explorer"]["`nvim .` opens the tree"] = function()
  child.setup({ cwd = repo, args = { repo } })
  H.wait(
    child,
    [[#vim.tbl_filter(function(w) return vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "neo-tree" end, vim.api.nvim_list_wins()) == 1]],
    10000
  )
  H.eq(H.problems(child), {})
end

-- Tabs -------------------------------------------------------------------------
T["tabs"] = MiniTest.new_set()

local function names()
  return child.lua([[
    local out = {}
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[b].buflisted and vim.api.nvim_buf_get_name(b) ~= "" then
        table.insert(out, vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":t"))
      end
    end
    return out
  ]])
end

local function tabline() return child.lua_get("vim.api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true }).str") end

T["tabs"]["open files appear in the tab bar"] = function()
  child.cmd("edit README.md | edit src/util.py | edit data.csv")
  H.eq(child.lua_get("vim.o.showtabline"), 2)
  local line = tabline()
  for _, name in ipairs({ "README.md", "util.py", "data.csv" }) do
    H.expect.no_equality(line:find(name, 1, true), nil)
  end
end

T["tabs"]["<S-l> and <S-h> switch tabs"] = function()
  child.cmd("edit README.md | edit src/util.py")
  child.type_keys("<S-h>")
  H.eq(child.lua_get("vim.fn.expand('%:t')"), "README.md")
  child.type_keys("<S-l>")
  H.eq(child.lua_get("vim.fn.expand('%:t')"), "util.py")
end

T["tabs"]["<leader>bd closes the tab and keeps the split layout"] = function()
  child.cmd("edit README.md | vsplit | edit src/util.py")
  H.eq(child.lua_get("#vim.api.nvim_tabpage_list_wins(0)"), 2)
  child.type_keys(" bd")
  H.eq(child.lua_get("#vim.api.nvim_tabpage_list_wins(0)"), 2)
  H.eq(vim.tbl_contains(names(), "util.py"), false)
end

T["tabs"]["<leader>bv moves the tab into a split on the right"] = function()
  child.cmd("edit README.md | edit src/util.py")
  child.type_keys(" bv")
  local layout = child.lua([[
    local wins = vim.api.nvim_tabpage_list_wins(0)
    table.sort(wins, function(a, b) return vim.fn.win_screenpos(a)[2] < vim.fn.win_screenpos(b)[2] end)
    return {
      left = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(wins[1])), ":t"),
      right = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(wins[2])), ":t"),
      current = vim.fn.expand("%:t"),
      count = #wins,
    }
  ]])
  H.eq(layout, { left = "README.md", right = "util.py", current = "util.py", count = 2 })
end

T["tabs"]["<leader>bp pins and <leader>bo closes the others"] = function()
  child.cmd("edit README.md")
  child.type_keys(" bp")
  child.cmd("edit src/util.py | edit data.csv")
  child.type_keys(" bo")
  local open = names()
  table.sort(open)
  H.eq(open, { "README.md", "data.csv" })
end

-- Statusline ---------------------------------------------------------------------
T["statusline"] = MiniTest.new_set()

local function statusline() return child.lua_get("vim.api.nvim_eval_statusline(vim.o.statusline, {}).str") end

T["statusline"]["shows mode, repo, file and position"] = function()
  child.cmd("edit src/util.py")
  local line = statusline()
  H.expect.no_equality(line:find("NORMAL", 1, true) or line:find("Normal", 1, true), nil)
  H.expect.no_equality(line:find(vim.fs.basename(repo), 1, true), nil)
  H.expect.no_equality(line:find("util.py", 1, true), nil)
  H.expect.no_equality(line:find("1:1", 1, true), nil)
end

T["statusline"]["shows the modified marker"] = function()
  child.cmd("edit src/util.py")
  child.type_keys("ix<Esc>")
  H.expect.no_equality(statusline():find("[+]", 1, true), nil)
end

T["statusline"]["shows the search match count"] = function()
  child.cmd("edit src/app.py")
  child.type_keys("/self<CR>")
  H.expect.no_equality(statusline():find("[1/1]", 1, true), nil)
end

-- Editing helpers -------------------------------------------------------------------
T["editing"] = MiniTest.new_set()

T["editing"]["which-key popup appears after <leader>"] = function()
  child.cmd("edit README.md")
  H.wait(child, "package.loaded['which-key.config'] and require('which-key.config').loaded", 5000)
  -- open it through the API as a notification: typing a bare <leader> (or a
  -- blocking call) leaves the child waiting for the next key
  child.api_notify.nvim_exec_lua("require('which-key').show({ keys = '<leader>', loop = false })", {})
  H.wait(
    child,
    [[(function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local b = vim.api.nvim_win_get_buf(w)
      if vim.bo[b].filetype == "wk" then
        local text = table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), "\n")
        if text:find("Find", 1, true) and text:find("Toggle file explorer", 1, true) then return true end
      end
    end
  end)()]],
    5000
  )
end

T["editing"]["which-key groups are named"] = function()
  H.wait(child, "package.loaded['which-key.config'] and require('which-key.config').loaded", 5000)
  local groups = child.lua([=[
    local out = {}
    for _, m in ipairs(require("which-key.config").mappings) do
      if m.group then out[m.lhs] = m.desc end
    end
    return out
  ]=])
  local expected = {
    b = "Tabs (buffers)",
    c = "Code",
    f = "Find",
    g = "Go to",
    h = "Git",
    t = "Toggles",
  }
  for key, name in pairs(expected) do
    H.eq({ key, groups["<leader>" .. key] or groups[" " .. key] }, { key, name })
  end
end

T["editing"]["auto-closes brackets and quotes"] = function()
  child.cmd("edit src/util.py")
  child.type_keys("Go", "x = (", "<Esc>")
  H.eq(child.api.nvim_get_current_line(), "x = ()")
  child.type_keys("o", 'y = "', "<Esc>")
  H.eq(child.api.nvim_get_current_line(), 'y = ""')
end

T["editing"]["indent guides are drawn"] = function()
  child.cmd("edit src/app.py")
  H.wait(
    child,
    [[(function()
    local ns = vim.api.nvim_get_namespaces()["indent_blankline"]
    return ns and #vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, {}) > 0
  end)()]],
    5000
  )
end

T["editing"]["sticky scroll keeps the function header visible"] = function()
  child.cmd("edit src/app.py")
  child.type_keys("50G")
  child.cmd("normal! zt")
  H.wait(
    child,
    [[(function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local b = vim.api.nvim_win_get_buf(w)
      if vim.w[w].treesitter_context or vim.bo[b].filetype == "treesitter_context" then return true end
      for _, l in ipairs(vim.api.nvim_buf_get_lines(b, 0, -1, false)) do
        if vim.api.nvim_win_get_config(w).relative ~= "" and l:find("def run", 1, true) then return true end
      end
    end
  end)()]],
    5000
  )
end

T["editing"]["CSV opens as a colored, aligned table and <leader>tc toggles it"] = function()
  child.cmd("edit data.csv")
  H.wait(child, "require('csvview').is_enabled(0)", 5000)
  child.type_keys(" tc")
  H.eq(child.lua_get("require('csvview').is_enabled(0)"), false)
  child.type_keys(" tc")
  H.eq(child.lua_get("require('csvview').is_enabled(0)"), true)
  -- columns are colored with the palette (CsvViewCol0-8 -> csvCol0-8)
  H.wait(
    child,
    [[(function()
    for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true })) do
      if m[4].hl_group == "CsvViewCol1" then return true end
    end
  end)()]],
    5000
  )
  H.eq(child.lua_get("vim.api.nvim_get_hl(0, { name = 'CsvViewCol1', link = false }).fg"), tonumber("007232", 16))
end

T["no errors after using the UI"] = function()
  child.cmd("edit README.md")
  child.type_keys(" n")
  vim.uv.sleep(300)
  child.type_keys(" n")
  child.cmd("edit data.csv")
  H.eq(H.problems(child), {})
end

return T
