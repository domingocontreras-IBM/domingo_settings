local H = require("helpers")
local L = require("lsp_helpers")
local child = H.new_child()

local root
local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      -- Spell-check "Add to dictionary" writes go to a throwaway copy
      H.dictionary()
    end,
    post_once = child.stop,
  },
})

local function open(project, file)
  root = project
  child.setup({ cwd = root })
  child.cmd("edit " .. root .. "/" .. (file or "src/app/main.py"))
end

T["attaches basedpyright, ruff and codebook"] = function()
  open(L.python_project())
  L.wait_clients(child, { "basedpyright", "ruff", "codebook" })
  H.eq(L.clients(child), { "basedpyright", "codebook", "ruff" })
end

T["basedpyright uses the project .venv python and standard type checking"] = function()
  open(L.python_project())
  L.wait_clients(child, { "basedpyright" })
  local settings = child.lua_get("vim.lsp.get_clients({ bufnr = 0, name = 'basedpyright' })[1].settings")
  H.eq(settings.python.pythonPath, root .. "/.venv/bin/python")
  H.eq(settings.basedpyright.analysis.typeCheckingMode, "standard")
  H.eq(settings.basedpyright.disableOrganizeImports, true)
end

T["ruff runs from the project .venv when it has one"] = function()
  open(L.python_project({ fake_ruff = true }))
  L.wait_clients(child, { "ruff" })
  local calls = vim.fn.readfile(root .. "/ruff-calls.log")
  H.eq(calls[1], "server")
end

T["ruff falls back to Mason's ruff without a .venv"] = function()
  open(L.python_project({ venv = false }))
  L.wait_clients(child, { "ruff" })
  H.eq(vim.fn.filereadable(root .. "/ruff-calls.log"), 0)
  H.eq(child.lua_get("vim.fn.exepath('ruff')"), L.mason_ruff)
end

T["ruff settings: pyproject.toml wins, no hover"] = function()
  open(L.python_project())
  L.wait_clients(child, { "ruff" })
  local client = "vim.lsp.get_clients({ bufnr = 0, name = 'ruff' })[1]"
  H.eq(child.lua_get(client .. ".config.init_options.settings.configurationPreference"), "filesystemFirst")
  H.eq(child.lua_get(client .. ".server_capabilities.hoverProvider"), false)
end

T["shows ruff, type and spelling diagnostics"] = function()
  open(L.python_project())
  L.wait_clients(child, { "basedpyright", "ruff", "codebook" })
  L.wait_diagnostic(child, "ruff", "sys") -- F401 unused import
  L.wait_diagnostic(child, "basedpyright", "not assignable") -- str assigned to int
  L.wait_diagnostic(child, "codebook", "recieve")
end

T["pyproject.toml rules are respected (line-length 100, no E501 at 90 chars)"] = function()
  local project = L.python_project()
  vim.fn.writefile({ "x = '" .. string.rep("a", 85) .. "'" }, project .. "/src/app/long.py")
  open(project, "src/app/long.py")
  L.wait_clients(child, { "ruff" })
  vim.uv.sleep(1500)
  local ruff = child.lua([[
    return vim.tbl_filter(function(d) return (d.source or ""):lower():find("ruff") end, vim.diagnostic.get(0))
  ]])
  H.eq(ruff, {})
end

T["<leader>cf runs ruff fix, import sort and format"] = function()
  open(L.python_project({ fake_ruff = true }))
  H.format_and_expect(child, H.tests .. "/fixtures/expected/main.py")
  local calls = table.concat(vim.fn.readfile(root .. "/ruff-calls.log"), "\n")
  H.expect.no_equality(calls:find("check %-%-fix"), nil) -- used the project's ruff
end

T["saving never reformats"] = function()
  open(L.python_project())
  local before = vim.fn.readfile(root .. "/src/app/main.py")
  child.type_keys("Go# edit<Esc>")
  child.cmd("write")
  local after = vim.fn.readfile(root .. "/src/app/main.py")
  table.insert(before, "# edit")
  H.eq(after, before)
end

T["<leader>gd jumps to the definition"] = function()
  open(L.python_project())
  L.wait_clients(child, { "basedpyright" })
  local line = child.api.nvim_buf_get_lines(0, 11, 12, false)[1]
  child.api.nvim_win_set_cursor(0, { 12, line:find("greet") - 1 })
  child.type_keys(" gd")
  H.wait(child, "vim.api.nvim_win_get_cursor(0)[1] == 6", 10000)
end

T["spelling: Add to dictionary writes to the global dictionary only"] = function()
  open(L.python_project())
  L.wait_diagnostic(child, "codebook", "recieve")
  child.lua([[
    local d = vim.tbl_filter(function(x) return x.message:find("recieve") end, vim.diagnostic.get(0))[1]
    vim.api.nvim_win_set_cursor(0, { d.lnum + 1, d.col })
    vim.lsp.buf.code_action({
      apply = true,
      filter = function(a) return a.title:find("to dictionary", 1, true) ~= nil end,
    })
  ]])
  H.wait(
    child,
    string.format("table.concat(vim.fn.readfile(%q), '\\n'):find('recieve') ~= nil", vim.env.V2_CODEBOOK_CONFIG),
    10000
  )
  H.eq(vim.fn.filereadable(root .. "/codebook.toml"), 0)
end

T["spelling: a missing dictionary is created from the example"] = function()
  vim.env.V2_CODEBOOK_CONFIG = string.format("%s/fresh-%d/codebook.toml", H.tmp, vim.uv.hrtime())
  child.setup()
  H.eq(vim.fn.readfile(vim.env.V2_CODEBOOK_CONFIG), vim.fn.readfile(H.repo .. "/codebook/codebook.example.toml"))
end

T["diagnostics: signs and virtual lines on the cursor line only"] = function()
  child.setup()
  local cfg = child.lua_get("vim.diagnostic.config()")
  H.eq(cfg.virtual_text, false)
  H.eq(cfg.virtual_lines, { current_line = true })
  H.eq(cfg.underline, true)
  H.eq(cfg.update_in_insert, false)
end

T["completion popup opens automatically and offers no snippets"] = function()
  open(L.python_project())
  L.wait_clients(child, { "basedpyright" })
  child.type_keys("Go", "os.ge")
  H.wait(child, "require('blink.cmp').is_menu_visible()", 10000)
  local has_snippet = child.lua([[
    local snippet = require("blink.cmp.types").CompletionItemKind.Snippet
    for _, item in ipairs(require("blink.cmp.completion.list").items) do
      if item.kind == snippet then return true end
    end
    return false
  ]])
  H.eq(has_snippet, false)
  H.eq(child.lua_get("vim.tbl_contains(require('blink.cmp.config').sources.default, 'snippets')"), false)
  child.type_keys("<Esc>")
end

return T
