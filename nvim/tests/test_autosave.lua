local H = require("helpers")
local child = H.new_child()

local dir
local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      dir = H.tmp .. "/autosave-" .. vim.uv.hrtime()
      vim.fn.mkdir(dir, "p")
      vim.fn.writefile({ "line one", "line two" }, dir .. "/notes.txt")
      vim.fn.writefile({ "x = 1" }, dir .. "/app.py")
      child.setup({ cwd = dir })
    end,
    post_once = child.stop,
  },
})

local function disk(file) return vim.fn.readfile(dir .. "/" .. file) end

-- Write a file as an outside program would, with a newer mtime so Neovim
-- notices the change even within the same second.
local function external_write(file, lines)
  local path = dir .. "/" .. file
  vim.fn.writefile(lines, path)
  local t = os.time() + 5
  vim.uv.fs_utime(path, t, t)
end

-- Autosave -------------------------------------------------------------------
T["autosave is on and <leader>ta toggles it"] = function()
  H.wait(child, "package.loaded['auto-save'] ~= nil and require('auto-save').enabled()", 5000)
  child.type_keys(" ta")
  H.eq(child.lua_get("require('auto-save').enabled()"), false)
  child.type_keys(" ta")
  H.eq(child.lua_get("require('auto-save').enabled()"), true)
end

T["saves about 1s after a change in normal mode"] = function()
  child.cmd("edit notes.txt")
  child.type_keys("ddu", "A!<Esc>") -- leaves "line one!"
  H.eq(disk("notes.txt"), { "line one", "line two" }) -- not yet
  H.wait(child, "not vim.bo.modified", 3000)
  H.eq(disk("notes.txt"), { "line one!", "line two" })
end

T["saves while still typing in insert mode (like VS Code)"] = function()
  child.cmd("edit notes.txt")
  child.type_keys("Go", "typed in insert")
  H.eq(child.lua_get("vim.fn.mode()"), "i")
  H.wait(child, "not vim.bo.modified", 3000)
  H.eq(disk("notes.txt"), { "line one", "line two", "typed in insert" })
  H.eq(child.lua_get("vim.fn.mode()"), "i") -- still typing
  child.type_keys("<Esc>")
end

T["waits for a pause: no save while changes keep coming"] = function()
  child.cmd("edit notes.txt")
  child.type_keys("Go")
  for i = 1, 4 do
    child.type_keys("x")
    vim.uv.sleep(400)
  end
  -- 1.6s of typing with 400ms gaps: nothing written yet
  H.eq(disk("notes.txt"), { "line one", "line two" })
  H.wait(child, "not vim.bo.modified", 3000)
  child.type_keys("<Esc>")
end

T["saves immediately when switching buffers"] = function()
  child.cmd("edit notes.txt")
  child.type_keys("A?<Esc>")
  child.cmd("edit app.py")
  H.eq(disk("notes.txt"), { "line one?", "line two" })
end

T["autosave never formats"] = function()
  vim.fn.writefile({ "import os,sys", "x=1" }, dir .. "/messy.py")
  child.cmd("edit messy.py")
  child.type_keys("Gox=2<Esc>")
  H.wait(child, "not vim.bo.modified", 3000)
  H.eq(disk("messy.py"), { "import os,sys", "x=1", "x=2" })
end

T["special buffers are skipped"] = function()
  local skip = function(setup)
    return child.lua(
      "local b = vim.api.nvim_create_buf(true, false); "
        .. setup
        .. "; return require('config.autoreload').should_autosave(b)"
    )
  end
  H.eq(skip("vim.bo[b].buftype = 'nofile'"), false)
  H.eq(skip("vim.api.nvim_buf_set_name(b, '/tmp/x/COMMIT_EDITMSG'); vim.bo[b].filetype = 'gitcommit'"), false)
  H.eq(skip("local _ = 0"), false) -- no file name
  H.eq(skip("vim.api.nvim_buf_set_name(b, 'octo://owner/repo/pull/1')"), false)
  H.eq(skip("vim.api.nvim_buf_set_name(b, " .. vim.inspect(dir .. "/real.txt") .. ")"), true)
end

-- Reload -----------------------------------------------------------------------
T["reloads a file changed outside nvim without a prompt"] = function()
  child.cmd("edit notes.txt")
  external_write("notes.txt", { "changed by kiro" })
  H.wait(child, "vim.api.nvim_buf_get_lines(0, 0, -1, false)[1] == 'changed by kiro'", 4000)
  H.eq(child.lua_get("vim.fn.mode()"), "n") -- no prompt waiting
  H.eq(H.problems(child), {})
end

T["reloads even without focus or cursor movement (timer)"] = function()
  child.cmd("edit notes.txt")
  child.lua(
    "vim.api.nvim_clear_autocmds({ event = { 'FocusGained', 'BufEnter', 'CursorHold' }, group = 'v2_autoreload' })"
  )
  external_write("notes.txt", { "edited while unfocused" })
  H.wait(child, "vim.api.nvim_buf_get_lines(0, 0, -1, false)[1] == 'edited while unfocused'", 4000)
end

T["reloads files open in other splits too"] = function()
  child.cmd("edit notes.txt | vsplit app.py")
  external_write("notes.txt", { "left pane updated" })
  external_write("app.py", { "x = 2" })
  H.wait(child, [[vim.api.nvim_buf_get_lines(vim.fn.bufnr("notes.txt"), 0, -1, false)[1] == "left pane updated"]], 4000)
  H.wait(child, [[vim.api.nvim_buf_get_lines(vim.fn.bufnr("app.py"), 0, -1, false)[1] == "x = 2"]], 4000)
end

T["conflict: disk wins, unsaved edits are one undo away"] = function()
  child.cmd("edit notes.txt")
  child.type_keys(" ta") -- autosave off so the edit stays unsaved
  child.type_keys("A unsaved<Esc>")
  H.eq(child.lua_get("vim.bo.modified"), true)
  external_write("notes.txt", { "from disk" })
  H.wait(child, "vim.api.nvim_buf_get_lines(0, 0, -1, false)[1] == 'from disk'", 4000)
  H.eq(child.lua_get("vim.fn.mode()"), "n")
  child.type_keys("u")
  H.eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "line one unsaved", "line two" })
end

T["deleted file: buffer is kept, no prompt"] = function()
  child.cmd("edit notes.txt")
  vim.fn.delete(dir .. "/notes.txt")
  child.cmd("checktime")
  H.eq(child.lua_get("vim.fn.mode()"), "n")
  H.eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "line one", "line two" })
end

return T
