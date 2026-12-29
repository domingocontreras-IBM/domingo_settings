-- tmux/.tmux.conf, loaded into a private tmux server (`tmux -L <name>`) so
-- your real sessions are never touched.
local H = require("helpers")

local server
local conf = H.repo .. "/tmux/.tmux.conf"

local function tmux(...) return H.sh(vim.list_extend({ "tmux", "-L", server }, { ... })) end
local function opt(scope, name) return vim.trim(tmux("show-options", "-" .. scope .. "v", name)) end

local function wait_for(fn, timeout, what)
  local deadline = vim.uv.now() + (timeout or 10000)
  while vim.uv.now() < deadline do
    if fn() then return end
    vim.uv.sleep(100)
    vim.uv.update_time()
  end
  error("timed out waiting for " .. (what or "condition"))
end

local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      server = "v2tmux" .. vim.uv.hrtime()
      -- `zsh -f`: a plain shell that starts instantly (your .zshrc isn't needed here)
      H.sh({ "tmux", "-L", server, "-f", conf, "new-session", "-d", "-s", "t", "-x", "160", "-y", "40", "zsh -f" })
      tmux("set", "-g", "default-command", "zsh -f")
      -- vim-tmux-navigator's script binds Ctrl-h/j/k/l just after startup
      wait_for(
        function() return tmux("list-keys", "-T", "root"):find("select-pane -L", 1, true) ~= nil end,
        10000,
        "vim-tmux-navigator bindings"
      )
    end,
    post_case = function() pcall(tmux, "kill-server") end,
  },
})

T["config loads without errors"] = function()
  -- source it again and capture any error output
  local res = vim.system({ "tmux", "-L", server, "source-file", conf }, { text = true }):wait()
  H.eq({ res.code, res.stderr }, { 0, "" })
end

T["keeps the existing basics: prefix Ctrl-s, mouse, vi keys, no status bar"] = function()
  H.eq(opt("g", "prefix"), "C-s")
  H.eq(opt("g", "mouse"), "on")
  H.eq(opt("gw", "mode-keys"), "vi")
  H.eq(opt("g", "status"), "off")
end

T["terminal settings for nvim and Kiro"] = function()
  H.eq(opt("s", "escape-time"), "10")
  H.eq(opt("g", "focus-events"), "on")
  H.eq(opt("s", "extended-keys"), "on")
  H.eq(opt("s", "extended-keys-format"), "csi-u")
  H.eq(opt("g", "set-clipboard"), "on")
  H.eq(opt("g", "allow-passthrough"), "on")
  H.eq(opt("g", "default-terminal"), "tmux-256color")
  local features = tmux("show-options", "-sv", "terminal-features")
  for _, f in ipairs({ "RGB", "clipboard", "extkeys" }) do
    H.expect.no_equality(features:find("xterm%-256color:" .. f), nil)
  end
end

T["windows and panes are numbered from 1"] = function()
  H.eq(vim.trim(tmux("display-message", "-p", "-t", "t", "#{window_index}")), "1")
  tmux("split-window", "-t", "t")
  local panes = vim.split(vim.trim(tmux("list-panes", "-t", "t", "-F", "#{pane_index}")), "\n")
  H.eq(panes, { "1", "2" })
  tmux("new-window", "-t", "t:")
  tmux("new-window", "-t", "t:")
  tmux("kill-window", "-t", "t:2")
  local windows = vim.split(vim.trim(tmux("list-windows", "-t", "t", "-F", "#{window_index}")), "\n")
  H.eq(windows, { "1", "2" }) -- renumbered after closing one
end

T["splits and new windows open in the current folder"] = function()
  local keys = tmux("list-keys", "-T", "prefix")
  for _, key in ipairs({ "|", "-", '"', "%", "c" }) do
    local line = vim.tbl_filter(
      function(l)
        return l:match("%-T prefix%s+" .. vim.pesc(key) .. "%s") or l:match("%-T prefix%s+\\" .. vim.pesc(key) .. "%s")
      end,
      vim.split(keys, "\n")
    )[1]
    H.expect.no_equality(line, nil)
    H.expect.no_equality(line:find("pane_current_path", 1, true), nil)
  end
end

T["split really starts in the pane's folder"] = function()
  local dir = vim.uv.fs_realpath(H.tmp)
  tmux("send-keys", "-t", "t", "cd " .. dir, "Enter")
  wait_for(
    function() return vim.trim(tmux("display-message", "-p", "-t", "t", "#{pane_current_path}")) == dir end,
    5000,
    "cd"
  )
  tmux("split-window", "-h", "-t", "t", "-c", "#{pane_current_path}") -- what `prefix |` runs
  H.eq(vim.trim(tmux("display-message", "-p", "-t", "t", "#{pane_current_path}")), dir)
end

T["copy mode: v selects, y copies to the macOS clipboard"] = function()
  local saved = H.sh({ "pbpaste" })
  MiniTest.finally(function() vim.system({ "pbcopy" }, { stdin = saved }):wait() end)
  tmux("send-keys", "-t", "t", "clear; printf 'copy me from tmux\\n'", "Enter")
  wait_for(
    function() return tmux("capture-pane", "-p", "-t", "t"):find("copy me from tmux\n", 1, true) ~= nil end,
    5000,
    "output"
  )
  tmux("copy-mode", "-t", "t")
  tmux("send-keys", "-t", "t", "-X", "search-backward", "copy me from tmux")
  tmux("send-keys", "-t", "t", "-X", "start-of-line")
  tmux("send-keys", "-t", "t", "v") -- our binding: begin-selection
  tmux("send-keys", "-t", "t", "-X", "end-of-line")
  tmux("send-keys", "-t", "t", "y") -- our binding: copy-pipe-and-cancel pbcopy
  wait_for(function() return H.sh({ "pbpaste" }) == "copy me from tmux" end, 5000, "clipboard")
end

T["copy-mode keys from the cheatsheet are bound"] = function()
  local keys = tmux("list-keys", "-T", "copy-mode-vi")
  local function bound(key, cmd)
    for _, l in ipairs(vim.split(keys, "\n")) do
      if l:match("copy%-mode%-vi%s+" .. vim.pesc(key) .. "%s") and l:find(cmd, 1, true) then return true end
    end
    return false
  end
  H.eq(bound("v", "begin-selection"), true)
  H.eq(bound("C-v", "rectangle-toggle"), true)
  H.eq(bound("y", "pbcopy"), true)
  H.eq(bound("MouseDragEnd1Pane", "pbcopy"), true)
  H.eq(bound("Escape", "cancel"), true)
end

-- A control-mode client lets `send-keys -K` press keys through tmux's key
-- tables (prefix, copy-mode-vi) the way a real terminal does.
local function attach()
  vim.system({ "tmux", "-L", server, "-C", "attach", "-t", "t" }, { stdin = true })
  local name = ""
  wait_for(function()
    name = vim.trim(tmux("list-clients", "-F", "#{client_name}"))
    return name ~= ""
  end, 5000, "control client")
  return function(...)
    for _, key in ipairs({ ... }) do
      tmux("send-keys", "-K", "-c", name, key)
    end
  end
end

local function pane(fmt) return vim.trim(tmux("display-message", "-p", "-t", "t", fmt)) end

local function long_output()
  tmux("send-keys", "-t", "t", "clear; seq 1 500", "Enter")
  wait_for(
    function()
      return pane("#{history_size}") ~= "0" and tmux("capture-pane", "-p", "-t", "t"):find("\n500\n", 1, true) ~= nil
    end,
    5000,
    "seq output"
  )
end

local function scrolled_back(lines)
  wait_for(
    function() return pane("#{pane_in_mode}") == "1" and pane("#{scroll_position}") == tostring(lines) end,
    5000,
    "scroll position " .. lines
  )
end

T["prefix u and C-u enter copy mode half a page up"] = function()
  long_output()
  local press = attach()
  for _, key in ipairs({ "u", "C-u" }) do
    press("C-s", key)
    scrolled_back(20) -- half of the 40-row pane
    H.eq(pane("#{copy_cursor_line}"), "481")
    press("q")
    wait_for(function() return pane("#{pane_in_mode}") == "0" end, 5000, "leave copy mode")
  end
end

T["copy mode scrolls with nvim keys"] = function()
  long_output()
  local press = attach()
  press("C-s", "C-u")
  scrolled_back(20)
  press("C-u")
  scrolled_back(40)
  press("C-d")
  scrolled_back(20)
  press("C-b")
  scrolled_back(58) -- a page is the pane height minus two lines
  press("C-f")
  scrolled_back(20)
  local y = tonumber(pane("#{copy_cursor_y}"))
  press("k")
  wait_for(function() return tonumber(pane("#{copy_cursor_y}")) == y - 1 end, 5000, "k")
  press("j")
  wait_for(function() return tonumber(pane("#{copy_cursor_y}")) == y end, 5000, "j")
  press("g")
  scrolled_back(pane("#{history_size}"))
  press("G")
  scrolled_back(0)
  press("C-d")
  scrolled_back(0)
  press("Escape")
  wait_for(function() return pane("#{pane_in_mode}") == "0" end, 5000, "leave copy mode")
end

T["copy mode searches back with ?"] = function()
  -- a fake pbcopy keeps a stray Enter (outside the search prompt) off the real clipboard
  local bin = H.tmp .. "/pbcopy-" .. vim.uv.hrtime()
  vim.fn.mkdir(bin, "p")
  vim.fn.writefile({ "#!/bin/sh", "cat > " .. vim.fn.shellescape(bin .. "/copied") }, bin .. "/pbcopy")
  vim.uv.fs_chmod(bin .. "/pbcopy", tonumber("755", 8))
  tmux("set-environment", "-g", "PATH", bin .. ":" .. vim.env.PATH)
  long_output()
  local press = attach()
  press("C-s", "C-u", "?", "2", "5", "0", "Enter")
  wait_for(function() return pane("#{copy_cursor_line}") == "250" end, 5000, "search result")
  H.eq(pane("#{pane_in_mode}"), "1")
  H.eq(vim.uv.fs_stat(bin .. "/copied"), nil)
end

T["mouse scrolling and drag-to-copy are unchanged"] = function()
  H.eq(opt("g", "mouse"), "on")
  local function binding(tbl, key)
    for _, l in ipairs(vim.split(tmux("list-keys", "-T", tbl), "\n")) do
      local cmd = l:match("^bind%-key%s+%-T " .. vim.pesc(tbl) .. "%s+" .. vim.pesc(key) .. "%s+(.*)$")
      if cmd then return cmd end
    end
  end
  H.expect.no_equality(binding("root", "WheelUpPane"):find("copy-mode -e", 1, true), nil)
  H.expect.no_equality(binding("root", "MouseDrag1Pane"):find("copy-mode -M", 1, true), nil)
  H.expect.no_equality(binding("copy-mode-vi", "WheelUpPane"):find("scroll-up", 1, true), nil)
  H.expect.no_equality(binding("copy-mode-vi", "WheelDownPane"):find("scroll-down", 1, true), nil)
  H.expect.no_equality(binding("copy-mode-vi", "MouseDrag1Pane"):find("begin-selection", 1, true), nil)
  H.eq(binding("copy-mode-vi", "MouseDragEnd1Pane"), "send-keys -X copy-pipe-and-cancel pbcopy")
end

T["pane borders use the Breadog palette"] = function()
  local p = dofile(H.repo .. "/nvim/lua/theme/palette.lua")
  H.eq(opt("g", "pane-border-style"), "fg=" .. p.border)
  H.eq(opt("g", "pane-active-border-style"), "fg=" .. p.blue)
  H.eq(opt("g", "mode-style"), "fg=" .. p.fg .. ",bg=" .. p.sel)
  H.eq(opt("g", "copy-mode-match-style"), "fg=" .. p.fg .. ",bg=" .. p.search)
end

T["Ctrl-h/j/k/l are bound by vim-tmux-navigator"] = function()
  local root = tmux("list-keys", "-T", "root")
  for _, key in ipairs({ "C-h", "C-j", "C-k", "C-l" }) do
    local line =
      vim.tbl_filter(function(l) return l:match("%-T root%s+" .. vim.pesc(key) .. "%s") end, vim.split(root, "\n"))[1]
    H.expect.no_equality(line, nil)
    H.expect.no_equality(line:find("select-pane", 1, true), nil)
  end
end

T["vim-tmux-navigator's tmux half runs from nvim's pinned copy, without TPM"] = function()
  local home = vim.uv.fs_realpath(H.tmp) .. "/nav-home-" .. vim.uv.hrtime()
  local script = home .. "/.local/share/nvim/lazy/vim-tmux-navigator/vim-tmux-navigator.tmux"
  vim.fn.mkdir(vim.fs.dirname(script), "p")
  vim.fn.writefile({ "#!/bin/sh", "tmux bind-key -n C-h display-message from-nvim-copy" }, script)
  vim.uv.fs_chmod(script, tonumber("755", 8))
  local other = "v2tmuxnav" .. vim.uv.hrtime()
  H.sh({ "tmux", "-L", other, "-f", conf, "new-session", "-d", "-s", "t", "zsh -f" }, { env = { HOME = home } })
  local ok, err = pcall(function()
    wait_for(
      function() return H.sh({ "tmux", "-L", other, "list-keys", "-T", "root" }):find("from-nvim-copy", 1, true) ~= nil end,
      5000,
      "C-h bound by the script in nvim's lazy dir"
    )
  end)
  pcall(H.sh, { "tmux", "-L", other, "kill-server" })
  if not ok then error(err) end
  for _, line in ipairs(vim.fn.readfile(conf)) do
    H.eq({ line, line:find("tpm", 1, true) or line:find("@plugin", 1, true) }, { line, nil })
  end
end

T["Ctrl-l / Ctrl-h move between nvim and a tmux pane"] = function()
  local dir = vim.uv.fs_realpath(H.tmp)
  vim.fn.writefile({ "hello" }, dir .. "/nav.txt")
  -- left pane: nvim with this config; right pane: a shell
  tmux(
    "respawn-pane",
    "-k",
    "-t",
    "t",
    "-e",
    "NVIM_V2_TEST=1",
    "-e",
    "XDG_STATE_HOME=" .. dir .. "/state",
    "-c",
    dir,
    "nvim -u " .. vim.fn.shellescape(H.init) .. " nav.txt"
  )
  tmux("split-window", "-h", "-t", "t", "-c", dir)
  local function active() return vim.trim(tmux("display-message", "-p", "-t", "t", "#{pane_index}")) end
  tmux("select-pane", "-t", "t.1")
  wait_for(
    function() return tmux("capture-pane", "-p", "-t", "t.1"):find("hello", 1, true) ~= nil end,
    15000,
    "nvim to start"
  )
  vim.uv.sleep(500)
  tmux("send-keys", "-t", "t.1", "C-l") -- nvim: TmuxNavigateRight
  wait_for(function() return active() == "2" end, 5000, "move to the right pane")
  -- From the shell, Ctrl-h is handled by the tmux binding. Key bindings need
  -- an attached terminal, so run the bound command with the shell as target.
  local line = vim.tbl_filter(
    function(l) return l:match("%-T root%s+C%-h%s") end,
    vim.split(tmux("list-keys", "-T", "root"), "\n")
  )[1]
  local cmd = line:gsub("^bind%-key%s+%-T root%s+C%-h%s+if%-shell ", "if-shell -t t.2 ")
  local file = dir .. "/ctrl-h.conf"
  vim.fn.writefile({ cmd }, file)
  tmux("source-file", file)
  wait_for(function() return active() == "1" end, 5000, "move back to nvim")
end

T["Ctrl-s a opens the workmux dashboard in a popup"] = function()
  local line = vim.tbl_filter(
    function(l) return l:match("^bind%-key%s+%-T prefix%s+a%s") end,
    vim.split(tmux("list-keys", "-T", "prefix"), "\n")
  )[1]
  H.neq(line, nil)
  H.neq(line:find("display-popup", 1, true), nil)
  H.neq(line:find("workmux dashboard", 1, true), nil)
end

T["every tmux key in KEYMAPS.md is bound"] = function()
  local tables = { prefix = tmux("list-keys", "-T", "prefix"), copy = tmux("list-keys", "-T", "copy-mode-vi") }
  local checked = 0
  for _, line in ipairs(vim.fn.readfile(H.repo .. "/KEYMAPS.md")) do
    local keys, mode = line:match("^|(.-)|%s*(%a+)%s*|")
    if keys and tables[mode] then
      for key in keys:gmatch("`(.-)`") do
        key = key:gsub("\\|", "|")
        local found = false
        for _, l in ipairs(vim.split(tables[mode], "\n")) do
          local bound = l:match("^bind%-key%s+%-T %S+%s+(%S+)")
          if bound and (bound == key or bound == "\\" .. key) then found = true end
        end
        H.eq({ mode, key, found }, { mode, key, true })
        checked = checked + 1
      end
    end
  end
  H.eq(checked > 10, true)
end

return T
