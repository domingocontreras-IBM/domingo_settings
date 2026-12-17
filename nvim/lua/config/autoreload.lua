-- Keep buffers in sync with files changed outside Neovim (Kiro, git, the shell).
--
-- * Checks for changes on focus, buffer switch, cursor idle, and every second
--   (the timer covers the case where Kiro edits files while nvim sits in
--   another tmux pane and never gets focus events).
-- * Reloads silently, never prompts. If the buffer also had unsaved edits
--   (at most ~1s of typing, since autosave runs after 1s), the disk version
--   wins and your edits stay in undo history: press `u` to get them back.
local M = {}

M.interval_ms = 1000

-- Buffers that are never autosaved
local skip_filetypes = { gitcommit = true, gitrebase = true, octo = true, ["neo-tree"] = true, fzf = true }

function M.should_autosave(buf)
  if vim.bo[buf].buftype ~= "" or not vim.bo[buf].modifiable or vim.bo[buf].readonly then return false end
  if skip_filetypes[vim.bo[buf].filetype] then return false end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" or name:match("^%a+://") then return false end
  return true
end

local function checktime()
  local mode = vim.api.nvim_get_mode().mode
  if mode:sub(1, 1) == "c" or vim.fn.getcmdwintype() ~= "" then return end
  pcall(vim.cmd, "silent! checktime")
end

function M.setup()
  local group = vim.api.nvim_create_augroup("v2_autoreload", { clear = true })

  vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold", "CursorHoldI", "TermLeave" }, {
    group = group,
    callback = checktime,
  })

  -- Decide what happens when a file changed on disk (replaces the prompt)
  vim.api.nvim_create_autocmd("FileChangedShell", {
    group = group,
    callback = function(ev)
      local reason = vim.v.fcs_reason
      if reason == "deleted" then
        vim.v.fcs_choice = "" -- keep the buffer; saving recreates the file
        vim.notify(vim.fn.fnamemodify(ev.file, ":~:.") .. " was deleted on disk", vim.log.levels.INFO)
        return
      end
      if reason == "conflict" then
        vim.notify(
          vim.fn.fnamemodify(ev.file, ":~:.")
            .. " changed on disk and was reloaded. Press u to restore your unsaved edits.",
          vim.log.levels.INFO
        )
      end
      vim.v.fcs_choice = "reload"
    end,
  })

  M.timer = vim.uv.new_timer()
  M.timer:start(M.interval_ms, M.interval_ms, vim.schedule_wrap(checktime))
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
      if M.timer then M.timer:stop() end
    end,
  })

  -- Remember which tmux pane this nvim runs in (used by the `nv` shell helper)
  if vim.env.TMUX_PANE then vim.g.nv_tmux_pane = vim.env.TMUX_PANE end
end

return M
