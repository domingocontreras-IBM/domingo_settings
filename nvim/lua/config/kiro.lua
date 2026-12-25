local M = {}

local paste_buffer = "nv-kiro"
local pane_format = "#{pane_id}\t#{window_id}\t#{window_index}\t#{pane_index}\t#{pane_current_command}\t#{window_name}"

local prompt_buf

local function warn(msg) vim.notify(msg, vim.log.levels.WARN) end

local function failed(what, res)
  local first = vim.split(vim.trim(res.stderr or ""), "\n")[1]
  vim.notify(what .. ": " .. (first ~= "" and first or ("exit code " .. res.code)), vim.log.levels.ERROR)
end

local function tmux(commands, opts, on_exit)
  local cmd = { "tmux" }
  for i, command in ipairs(commands) do
    if i > 1 then table.insert(cmd, ";") end
    vim.list_extend(cmd, command)
  end
  vim.system(cmd, vim.tbl_extend("force", { text = true }, opts or {}), vim.schedule_wrap(on_exit))
end

--- Panes in this tmux session running kiro-cli, never nvim's own pane. When
--- nvim's window has one, panes in other windows are left out.
local function kiro_panes(list_panes_output, own_pane)
  local own_window
  local panes = {}
  for _, line in ipairs(vim.split(vim.trim(list_panes_output), "\n")) do
    local id, window, window_index, pane_index, command, window_name = unpack(vim.split(line, "\t", { plain = true }))
    if id == own_pane then own_window = window end
    if id ~= own_pane and command and command:match("^kiro%-cli") then
      table.insert(panes, {
        id = id,
        window = window,
        label = string.format("Window %s, pane %s (%s)", window_index, pane_index, window_name or ""),
      })
    end
  end
  local same_window = vim.tbl_filter(function(p) return p.window == own_window end, panes)
  return #same_window > 0 and same_window or panes
end

--- A pane scrolled back in copy mode reports bracketed paste as off and
--- would get the text as typed lines, so leave copy mode before checking.
local function paste(pane, text, on_sent)
  local check = {
    { "copy-mode", "-q", "-t", pane.id },
    { "display-message", "-p", "-t", pane.id, "#{bracket_paste_flag}" },
  }
  tmux(check, nil, function(res)
    if res.code ~= 0 then return failed("Couldn't reach the Kiro pane", res) end
    if vim.trim(res.stdout or "") ~= "1" then
      return warn("Kiro isn't accepting a paste right now (bracketed paste is off), so nothing was sent")
    end
    local send = {
      { "load-buffer", "-b", paste_buffer, "-" },
      { "paste-buffer", "-p", "-d", "-b", paste_buffer, "-t", pane.id },
      { "select-window", "-t", pane.id },
      { "select-pane", "-t", pane.id },
    }
    tmux(send, { stdin = text }, function(sent)
      if sent.code ~= 0 then return failed("Couldn't send to Kiro", sent) end
      if on_sent then on_sent() end
    end)
  end)
end

--- Paste text into this tmux session's Kiro pane as one bracketed paste,
--- without pressing Enter, and move focus there.
function M.send(text, on_sent)
  text = (text or ""):gsub("%s+$", "")
  if text == "" then return warn("Nothing to send to Kiro") end
  local own_pane = vim.env.TMUX_PANE
  if (vim.env.TMUX or "") == "" or (own_pane or "") == "" then
    return warn("Not running inside tmux, so there's no Kiro pane to send to")
  end
  tmux({ { "list-panes", "-s", "-t", own_pane, "-F", pane_format } }, nil, function(res)
    if res.code ~= 0 then return failed("tmux list-panes failed", res) end
    local panes = kiro_panes(res.stdout or "", own_pane)
    if #panes == 0 then return warn("No Kiro pane in this tmux session (looking for kiro-cli)") end
    if #panes == 1 then return paste(panes[1], text, on_sent) end
    local opts = { prompt = "Send to which Kiro? ", format_item = function(p) return p.label end }
    vim.ui.select(panes, opts, function(choice)
      if choice then paste(choice, text, on_sent) end
    end)
  end)
end

function M.send_buffer()
  local buf = vim.api.nvim_get_current_buf()
  local on_sent
  if buf == prompt_buf then
    on_sent = function()
      if vim.api.nvim_buf_is_valid(buf) then vim.api.nvim_buf_set_lines(buf, 0, -1, false, {}) end
    end
  end
  M.send(table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"), on_sent)
end

--- getregion() ignores `$` in a block selection and cuts every line to the
--- cursor's column, so take each line from the block's left edge to its end.
local function selected_lines()
  local mode = vim.fn.mode()
  local from, to = vim.fn.getpos("v"), vim.fn.getpos(".")
  if mode ~= "\22" or vim.fn.getcurpos()[5] ~= vim.v.maxcol then return vim.fn.getregion(from, to, { type = mode }) end
  local left = math.min(vim.fn.virtcol("v", 1)[1], vim.fn.virtcol(".", 1)[1])
  local lines = {}
  for lnum = math.min(from[2], to[2]), math.max(from[2], to[2]) do
    local line = vim.fn.getline(lnum)
    local start = vim.fn.strdisplaywidth(line) < left and #line + 1 or vim.fn.virtcol2col(0, lnum, left)
    table.insert(lines, line:sub(start))
  end
  return lines
end

function M.send_selection()
  local lines = selected_lines()
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
  M.send(table.concat(lines, "\n"))
end

--- A markdown scratch buffer for writing prompts, in a split below. It isn't
--- a file, so autosave never writes it. The same buffer is reused.
function M.open_prompt()
  if not (prompt_buf and vim.api.nvim_buf_is_valid(prompt_buf)) then
    prompt_buf = vim.api.nvim_create_buf(true, true)
    vim.api.nvim_buf_set_name(prompt_buf, "kiro://prompt")
    vim.bo[prompt_buf].filetype = "markdown"
  end
  local win = vim.fn.bufwinid(prompt_buf)
  if win ~= -1 then return vim.api.nvim_set_current_win(win) end
  vim.cmd("belowright 12split")
  vim.api.nvim_win_set_buf(0, prompt_buf)
end

function M.keymaps()
  local map = vim.keymap.set
  map("n", "<leader>ks", M.send_buffer, { desc = "Send buffer to Kiro" })
  map("x", "<leader>ks", M.send_selection, { desc = "Send selection to Kiro" })
  map("n", "<leader>kp", M.open_prompt, { desc = "Open Kiro prompt" })
end

return M
