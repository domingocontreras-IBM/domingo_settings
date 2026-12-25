-- Sending prompts to Kiro (config/kiro.lua). A private tmux server
-- (`tmux -L <name>`) holds nvim's pane and fake Kiro panes; the child nvim gets
-- that server's TMUX/TMUX_PANE, so it never sees your real tmux sessions.
-- The fake (fixtures/kiro-cli.c) is compiled as "kiro-cli" so tmux reports that
-- name, turns on bracketed paste like Kiro, and records every byte it receives.
local H = require("helpers")
local child = H.new_child()

local fake = H.tmp .. "/kiro-bin/kiro-cli"
local server, nvim_pane

local function tmux(...) return H.sh(vim.list_extend({ "tmux", "-L", server, "-f", "/dev/null" }, { ... })) end
local function show(target, format) return vim.trim(tmux("display-message", "-p", "-t", target, format)) end
local function focused() return show("t", "#{pane_id}") end

local function wait_for(fn, timeout, what)
  local deadline = vim.uv.now() + (timeout or 5000)
  while vim.uv.now() < deadline do
    if fn() then return end
    vim.uv.sleep(50)
    vim.uv.update_time()
  end
  error("timed out waiting for " .. (what or "condition"), 2)
end

local function received(log)
  local f = io.open(log, "rb")
  if not f then return nil end
  local bytes = f:read("*a")
  f:close()
  return bytes
end

local function wait_received(log, expected)
  pcall(wait_for, function() return received(log) == expected end, 5000)
  H.eq(received(log), expected)
end

--- Start a fake Kiro in a new pane (split of `target`, or a new window when
--- `opts.window`), wait until tmux sees it, return its pane id and log path.
local function kiro(target, opts)
  opts = opts or {}
  local log = string.format("%s/kiro-%d.log", H.tmp, vim.uv.hrtime())
  local args = opts.window and { "new-window", "-d", "-t", "t:" } or { "split-window", "-d", "-t", target }
  vim.list_extend(args, { "-P", "-F", "#{pane_id}", "-e", "KIRO_FAKE_LOG=" .. log })
  if opts.no_bracket then vim.list_extend(args, { "-e", "KIRO_FAKE_NO_BRACKET=1" }) end
  table.insert(args, fake)
  local id = vim.trim(tmux(unpack(args)))
  local ready = "kiro-cli " .. (opts.no_bracket and "0" or "1")
  wait_for(
    function() return received(log) and show(id, "#{pane_current_command} #{bracket_paste_flag}") == ready end,
    5000,
    "fake kiro in " .. id
  )
  return id, log
end

--- Start the child nvim as if it ran in nvim_pane of the private server
--- (or outside tmux). The runner's own TMUX is restored right away.
local function start(opts)
  opts = opts or {}
  local saved = { vim.env.TMUX, vim.env.TMUX_PANE }
  if opts.outside_tmux then
    vim.env.TMUX, vim.env.TMUX_PANE = nil, nil
  else
    vim.env.TMUX = show(nvim_pane, "#{socket_path},#{pid},0")
    vim.env.TMUX_PANE = nvim_pane
  end
  local ok, err = pcall(child.setup, { cwd = H.tmp })
  vim.env.TMUX, vim.env.TMUX_PANE = saved[1], saved[2]
  if not ok then error(err, 2) end
  if not opts.outside_tmux then H.neq(child.lua_get("vim.env.TMUX"):find("/" .. server .. ",", 1, true), nil) end
end

local function set_lines(lines) child.api.nvim_buf_set_lines(0, 0, -1, false, lines) end

local function warnings_after(keys, n)
  child.type_keys(keys)
  H.wait(child, "#_G.__notes >= " .. (n or 1), 5000)
  vim.uv.sleep(100)
  return H.problems(child)
end

local T = MiniTest.new_set({
  hooks = {
    pre_once = function()
      vim.fn.mkdir(vim.fs.dirname(fake), "p")
      H.sh({ "cc", "-o", fake, H.tests .. "/fixtures/kiro-cli.c" })
    end,
    pre_case = function()
      server = "v2kiro" .. vim.uv.hrtime()
      H.sh({ "tmux", "-L", server, "-f", "/dev/null", "new-session", "-d", "-s", "t", "-x", "200", "-y", "50" })
      nvim_pane = show("t", "#{pane_id}")
    end,
    post_case = function() pcall(tmux, "kill-server") end,
    post_once = child.stop,
  },
})

T["the test runner can't reach your real tmux"] = function() H.eq({ vim.env.TMUX, vim.env.TMUX_PANE }, {}) end

T["<leader>ks pastes the buffer into Kiro as one bracketed paste, without Enter"] = function()
  local _, log = kiro(nvim_pane)
  start()
  set_lines({ "Fix the parser:", "", "  keep comments", "", "" })
  child.type_keys(" ks")
  wait_received(log, "\27[200~Fix the parser:\r\r  keep comments\27[201~")
  H.eq(H.problems(child), {})
end

T["<leader>ks moves focus to the Kiro pane"] = function()
  local id = kiro(nvim_pane)
  H.eq(focused(), nvim_pane)
  start()
  set_lines({ "hello" })
  child.type_keys(" ks")
  wait_for(function() return focused() == id end, 5000, "focus on kiro")
end

T["<leader>ks in visual mode sends only the selection"] = function()
  local _, log = kiro(nvim_pane)
  start()
  set_lines({ "one", "two", "three", "four" })
  child.type_keys("j", "V", "j", " ks")
  wait_received(log, "\27[200~two\rthree\27[201~")
  H.eq(child.fn.mode(), "n")
  H.eq(H.problems(child), {})
end

T["<leader>ks in charwise visual mode sends only the selected characters"] = function()
  local _, log = kiro(nvim_pane)
  start()
  set_lines({ "one two", "three four" })
  child.type_keys("w", "v", "j", " ks")
  wait_received(log, "\27[200~two\rthree\27[201~")
end

T["<leader>ks in blockwise visual mode sends only the block"] = function()
  local _, log = kiro(nvim_pane)
  start()
  set_lines({ "abcd", "efgh", "ijkl" })
  child.type_keys("l", "<C-v>", "j", "l", " ks")
  wait_received(log, "\27[200~bc\rfg\27[201~")
end

T["<leader>ks on a block selected to line ends with $ sends each whole line"] = function()
  local _, log = kiro(nvim_pane)
  start()
  set_lines({ "xab", "xabcdef", "xa", "x" })
  child.type_keys("l", "<C-v>", "3j", "$", " ks")
  wait_received(log, "\27[200~ab\rabcdef\ra\27[201~")
end

T["control characters arrive as visible text, so the paste can't end early"] = function()
  local _, log = kiro(nvim_pane)
  start()
  set_lines({ "before \27[201~", "\27[200~after", "\ttab \3 é — ✓ \\x" })
  child.type_keys(" ks")
  wait_received(log, "\27[200~before ^[[201~\r^[[200~after\r\ttab ^C é — ✓ \\x\27[201~")
end

T["a Kiro pane in nvim's window wins over one in another window"] = function()
  local _, here = kiro(nvim_pane)
  local _, there = kiro(nil, { window = true })
  start()
  set_lines({ "nearby" })
  child.type_keys(" ks")
  wait_received(here, "\27[200~nearby\27[201~")
  H.eq(received(there), "")
end

T["a Kiro pane in another window is used, and its window gets focus"] = function()
  local id, log = kiro(nil, { window = true })
  start()
  set_lines({ "far away" })
  child.type_keys(" ks")
  wait_received(log, "\27[200~far away\27[201~")
  wait_for(function() return focused() == id end, 5000, "focus on kiro's window")
end

T["several Kiro panes: a picker chooses one"] = function()
  local _, first = kiro(nvim_pane)
  local second_id, second = kiro(nvim_pane)
  start()
  child.lua(
    [[_G.__want = ...
    vim.ui.select = function(items, opts, on_choice)
      _G.__offered = vim.tbl_map(opts.format_item, items)
      for _, item in ipairs(items) do
        if opts.format_item(item) == _G.__want then return on_choice(item) end
      end
    end]],
    { show(second_id, "Window #{window_index}, pane #{pane_index} (#{window_name})") }
  )
  set_lines({ "pick me" })
  child.type_keys(" ks")
  wait_received(second, "\27[200~pick me\27[201~")
  H.eq(received(first), "")
  H.eq(#child.lua_get("_G.__offered"), 2)
  H.eq(H.problems(child), {})
end

T["several Kiro panes: cancelling the picker sends nothing"] = function()
  local _, first = kiro(nvim_pane)
  local _, second = kiro(nvim_pane)
  start()
  child.lua("vim.ui.select = function(_, _, on_choice) _G.__asked = true; on_choice(nil) end")
  set_lines({ "never mind" })
  child.type_keys(" ks")
  H.wait(child, "_G.__asked", 5000)
  vim.uv.sleep(300)
  H.eq({ received(first), received(second) }, { "", "" })
  H.eq(H.problems(child), {})
end

T["Kiro scrolled back in copy mode still gets a bracketed paste"] = function()
  local id, log = kiro(nvim_pane)
  tmux("copy-mode", "-t", id)
  H.eq(show(id, "#{pane_in_mode}"), "1")
  start()
  set_lines({ "line one", "line two" })
  child.type_keys(" ks")
  wait_received(log, "\27[200~line one\rline two\27[201~")
  H.eq(show(id, "#{pane_in_mode}"), "0")
end

T["Kiro with bracketed paste off: warns and sends nothing"] = function()
  local _, log = kiro(nvim_pane, { no_bracket = true })
  start()
  set_lines({ "line one", "line two" })
  H.eq(
    warnings_after(" ks"),
    { "Kiro isn't accepting a paste right now (bracketed paste is off), so nothing was sent" }
  )
  H.eq(received(log), "")
end

T["no Kiro pane: one warning"] = function()
  start()
  set_lines({ "hello" })
  H.eq(warnings_after(" ks"), { "No Kiro pane in this tmux session (looking for kiro-cli)" })
end

T["nvim's own pane is never a target"] = function()
  local id, log = kiro(nvim_pane)
  tmux("kill-pane", "-t", nvim_pane)
  nvim_pane = id
  start()
  set_lines({ "hello" })
  H.eq(warnings_after(" ks"), { "No Kiro pane in this tmux session (looking for kiro-cli)" })
  H.eq(received(log), "")
end

T["outside tmux: one warning"] = function()
  start({ outside_tmux = true })
  set_lines({ "hello" })
  H.eq(warnings_after(" ks"), { "Not running inside tmux, so there's no Kiro pane to send to" })
end

T["empty buffer: one warning, nothing sent"] = function()
  local _, log = kiro(nvim_pane)
  start()
  set_lines({ "", "  " })
  H.eq(warnings_after(" ks"), { "Nothing to send to Kiro" })
  H.eq(received(log), "")
end

T["<leader>kp opens a scratch prompt; sending empties it and u brings it back"] = function()
  local _, log = kiro(nvim_pane)
  start()
  local before = child.lua_get("#vim.api.nvim_list_wins()")
  child.type_keys(" kp")
  H.eq(child.lua_get("#vim.api.nvim_list_wins()"), before + 1)
  H.eq(child.lua_get("{ vim.bo.buftype, vim.bo.filetype }"), { "nofile", "markdown" })
  H.eq(child.lua_get("require('config.autoreload').should_autosave(0)"), false)
  local prompt = child.lua_get("vim.api.nvim_get_current_buf()")
  set_lines({ "# Task", "", "Explain the parser." })
  child.type_keys(" ks")
  wait_received(log, "\27[200~# Task\r\rExplain the parser.\27[201~")
  H.wait(child, "vim.api.nvim_buf_get_lines(0, 0, -1, false)[1] == ''", 5000)
  child.type_keys("u")
  H.eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "# Task", "", "Explain the parser." })
  child.cmd("wincmd p")
  child.type_keys(" kp")
  H.eq(child.lua_get("vim.api.nvim_get_current_buf()"), prompt)
  H.eq(child.lua_get("#vim.api.nvim_list_wins()"), before + 1)
  H.eq(vim.fn.glob(H.tmp .. "/kiro*prompt*"), "")
  H.eq(H.problems(child), {})
end

T["the prompt keeps its text when nothing was sent"] = function()
  local _, log = kiro(nvim_pane, { no_bracket = true })
  start()
  child.type_keys(" kp")
  set_lines({ "keep me" })
  warnings_after(" ks")
  H.eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "keep me" })
  H.eq(received(log), "")
end

T["sending a selection from the prompt keeps the prompt's text"] = function()
  local _, log = kiro(nvim_pane)
  start()
  child.type_keys(" kp")
  set_lines({ "one", "two" })
  child.type_keys("V", " ks")
  wait_received(log, "\27[200~one\27[201~")
  vim.uv.sleep(200)
  H.eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "one", "two" })
end

return T
