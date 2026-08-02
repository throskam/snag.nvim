local M = {}

-- A scratch buffer rather than vim.ui.input, which cannot do multi-line.
-- opts = { title = string, text = string|nil }. Calls on_submit(text) on save
-- (<CR> or :w) or on_submit(nil) on cancel (q), never both. Any other way of
-- losing the buffer (:q, %bwipeout) wipes it via bufhidden=wipe without calling
-- on_submit; callers treat that as cancelled.
function M.open(opts, on_submit)
  local buf = vim.api.nvim_create_buf(false, true)
  local text = opts.text or ""
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(text, "\n", { plain = true }))
  vim.bo[buf].filetype = "markdown"
  -- `:w` is muscle memory when writing prose, and routing it through
  -- BufWriteCmd needs buftype=acwrite AND a buffer name — a nofile buffer is
  -- never written at all, so the autocmd would never fire. The name is scoped
  -- per buffer so repeated prompts cannot collide.
  vim.bo[buf].buftype = "acwrite"
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_buf_set_name(buf, "snag://comment/" .. buf)

  local width = math.min(80, math.floor(vim.o.columns * 0.8))
  local height = math.max(3, math.min(10, math.floor(vim.o.lines * 0.3)))
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    border = "rounded",
    title = (" %s "):format(opts.title),
    footer = " <CR>/:w save  q cancel ",
    footer_pos = "center",
  })

  -- :w and <CR> both route here, and closing the window can fire again, so the
  -- caller must still see exactly one call.
  local done = false
  local function finish(result)
    if done then
      return
    end
    done = true
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
    on_submit(result)
  end

  local function submit()
    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    -- Trailing blank lines are an artifact of editing, not content.
    while #lines > 0 and lines[#lines]:match("^%s*$") do
      table.remove(lines)
    end
    finish(table.concat(lines, "\n"))
  end

  local function cancel()
    finish(nil)
  end

  vim.keymap.set("n", "<CR>", submit, { buffer = buf, silent = true })
  vim.keymap.set("n", "q", cancel, { buffer = buf, silent = true })
  vim.api.nvim_create_autocmd("BufWriteCmd", { buffer = buf, callback = submit })

  if text == "" then
    vim.cmd("startinsert")
  else
    vim.api.nvim_win_set_cursor(win, { vim.api.nvim_buf_line_count(buf), 0 })
    vim.cmd("startinsert!")
  end

  return buf, win
end

return M
