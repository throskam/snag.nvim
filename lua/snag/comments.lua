local M = {}

local state = require("snag.state")
local git = require("snag.git")
-- buffer requires this module from open_all; keeping this one deferred keeps
-- the two independent of load order.

local ns_anchor = vim.api.nvim_create_namespace("snag_anchor")
local ns_render = vim.api.nvim_create_namespace("snag_render")

-- Identity is `file` plus line range. `bufnr`/`extmark_id` only cache where it is
-- anchored right now — :SnagOpen wipes every buffer, so neither survives a session.
-- attach() rebuilds the cache; sync() writes live positions back first.
local function is_anchored(c, bufnr)
  return c.bufnr == bufnr and c.extmark_id ~= nil and vim.api.nvim_buf_is_valid(bufnr)
end

local function for_each_loaded_buf(fn)
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) then
      fn(bufnr)
    end
  end
end

local function anchored_in(bufnr)
  local result = {}
  for _, c in ipairs(state.store.comments) do
    if is_anchored(c, bufnr) then
      result[#result + 1] = c
    end
  end
  return result
end

function M.current_range(c)
  if not (c.bufnr and c.extmark_id and vim.api.nvim_buf_is_loaded(c.bufnr)) then
    return c.lnum_start, c.lnum_end
  end
  local m = vim.api.nvim_buf_get_extmark_by_id(c.bufnr, ns_anchor, c.extmark_id, { details = true })
  if not m or not m[1] then
    return c.lnum_start, c.lnum_end
  end
  local s = m[1] + 1
  local e = ((m[3] and m[3].end_row) or m[1]) + 1
  return s, e
end

-- "3" for one line, "3-5" for a span. Takes line numbers rather than a comment so
-- both add() (raw numbers) and the export (stored lnum_start/lnum_end) can use it.
function M.range_label(s, e)
  return s == e and tostring(s) or ("%d-%d"):format(s, e)
end

-- Anchor this buffer's comments to extmarks so edits above them shift the range.
-- Idempotent; a file with no comments does nothing.
function M.attach(bufnr)
  if not vim.api.nvim_buf_is_loaded(bufnr) then
    return
  end
  local comments = state.store.comments
  if #comments == 0 then
    return
  end
  local file = require("snag.buffer").rel_path(bufnr)
  local last = vim.api.nvim_buf_line_count(bufnr)
  for _, c in ipairs(comments) do
    if c.file == file and not is_anchored(c, bufnr) then
      -- The file may have shrunk since the comment was made (or since it was last
      -- synced), so clamp: set_extmark throws on an out-of-range row.
      local s = math.max(math.min(c.lnum_start, last), 1)
      local e = math.max(math.min(c.lnum_end, last), s)
      local ok, id =
        pcall(vim.api.nvim_buf_set_extmark, bufnr, ns_anchor, s - 1, 0, { end_row = e - 1 })
      if ok then
        c.bufnr, c.extmark_id = bufnr, id
        c.lnum_start, c.lnum_end = s, e
      end
    end
  end
end

-- Must run before a buffer unloads: its extmarks die with it, and these line
-- numbers are then all that is left to re-anchor from.
function M.sync(bufnr)
  for _, c in ipairs(anchored_in(bufnr)) do
    c.lnum_start, c.lnum_end = M.current_range(c)
  end
end

function M.sync_all()
  for_each_loaded_buf(M.sync)
end

-- Forget the anchors so the next attach() recreates them.
function M.detach(bufnr)
  M.sync(bufnr)
  for _, c in ipairs(state.store.comments) do
    if c.bufnr == bufnr then
      c.bufnr, c.extmark_id = nil, nil
    end
  end
end

function M.render(bufnr)
  if not vim.api.nvim_buf_is_loaded(bufnr) then
    return
  end
  vim.api.nvim_buf_clear_namespace(bufnr, ns_render, 0, -1)
  if not state.store.text_visible then
    return
  end
  local last = vim.api.nvim_buf_line_count(bufnr)
  for _, c in ipairs(anchored_in(bufnr)) do
    local _, e = M.current_range(c)
    local vlines = {}
    for _, tl in ipairs(vim.split(c.text or "", "\n", { plain = true })) do
      vlines[#vlines + 1] = { { "▏ " .. tl, "Comment" } }
    end
    local row = math.max(math.min(e, last), 1) - 1
    pcall(vim.api.nvim_buf_set_extmark, bufnr, ns_render, row, 0, { virt_lines = vlines })
  end
end

function M.show(bufnr)
  M.attach(bufnr)
  M.render(bufnr)
end

-- The input float is asynchronous, so the buffer can be edited between M.add
-- capturing the range and this running. Clamp and pcall like attach(), for the
-- same reason: set_extmark throws on an out-of-range row.
function M.create(bufnr, file, s, e, text)
  if not vim.api.nvim_buf_is_loaded(bufnr) then
    return nil
  end
  local last = vim.api.nvim_buf_line_count(bufnr)
  s = math.max(math.min(s, last), 1)
  e = math.max(math.min(e, last), s)
  local ok, id =
    pcall(vim.api.nvim_buf_set_extmark, bufnr, ns_anchor, s - 1, 0, { end_row = e - 1 })
  if not ok then
    return nil
  end
  local cid = state.add_comment({
    file = file,
    lnum_start = s,
    lnum_end = e,
    text = text,
    extmark_id = id,
    bufnr = bufnr,
  })
  M.render(bufnr)
  return cid
end

local function comment_in_range(bufnr, s, e)
  for _, c in ipairs(anchored_in(bufnr)) do
    local cs, ce = M.current_range(c)
    if cs <= e and ce >= s then
      return c
    end
  end
  return nil
end

function M.toggle_text()
  state.store.text_visible = not state.store.text_visible
  -- Every loaded buffer, not just the current one: virtual text in other windows
  -- would otherwise stay stale until they were entered.
  for_each_loaded_buf(M.render)
end

-- Edit an existing comment. Submitting an empty buffer deletes it; cancelling
-- leaves it unchanged.
function M.prompt_edit(c)
  require("snag.input").open({
    title = ("%s:%s"):format(c.file, M.range_label(M.current_range(c))),
    text = c.text,
  }, function(text)
    if text == nil then
      return
    end
    -- Read c.bufnr here, not before open(): the float is asynchronous, and a
    -- BufUnload while it is open runs comments.detach, which nils c.bufnr. A
    -- value captured earlier could be stale or invalid by the time this runs.
    local bufnr = c.bufnr
    if text == "" then
      if c.bufnr and is_anchored(c, c.bufnr) then
        pcall(vim.api.nvim_buf_del_extmark, c.bufnr, ns_anchor, c.extmark_id)
      end
      state.remove_comment(c.id)
    else
      c.text = text
    end
    if bufnr then
      M.render(bufnr)
    end
  end)
end

function M.add()
  local bufnr = vim.api.nvim_get_current_buf()
  local buffer = require("snag.buffer")
  local file = buffer.rel_path(bufnr)
  if not file then
    vim.notify("snag: buffer is not a file inside the repository", vim.log.levels.ERROR)
    return
  end
  local a = vim.fn.getpos("v")[2]
  local b = vim.fn.getpos(".")[2]
  local s, e = math.min(a, b), math.max(a, b)
  M.attach(bufnr)
  local existing = comment_in_range(bufnr, s, e)
  -- Leave visual mode synchronously: the input float will not open cleanly
  -- while a visual selection is active.
  vim.cmd([[execute "normal! \<Esc>"]])
  -- Defer the prompt one tick so it opens in normal mode.
  vim.schedule(function()
    if existing then
      M.prompt_edit(existing)
      return
    end
    require("snag.input").open({
      title = ("%s:%s"):format(file, M.range_label(s, e)),
    }, function(text)
      if text and text ~= "" then
        if not M.create(bufnr, file, s, e, text) then
          vim.notify(
            "snag: buffer went away while writing the comment; it was not saved",
            vim.log.levels.ERROR
          )
        end
      end
    end)
  end)
end

-- Confirmation is the caller's responsibility.
function M.reset()
  local seen = {}
  for _, c in ipairs(state.store.comments) do
    if c.bufnr and not seen[c.bufnr] and vim.api.nvim_buf_is_loaded(c.bufnr) then
      vim.api.nvim_buf_clear_namespace(c.bufnr, ns_render, 0, -1)
      vim.api.nvim_buf_clear_namespace(c.bufnr, ns_anchor, 0, -1)
      seen[c.bufnr] = true
    end
  end
  state.clear_comments()
end

-- Opening fires BufEnter, which anchors the comment, so current_range then reports
-- the live position rather than the stored one.
function M.jump(c)
  local root = git.root()
  if not root then
    return
  end
  vim.cmd.edit(vim.fn.fnameescape(root .. "/" .. c.file))
  local s = M.current_range(c)
  pcall(vim.api.nvim_win_set_cursor, 0, { s, 0 })
end

function M.browse()
  local list = state.store.comments
  if #list == 0 then
    vim.notify("snag: no comments", vim.log.levels.INFO)
    return
  end
  vim.ui.select(list, {
    prompt = "Comments:",
    format_item = function(c)
      local first = vim.split(c.text or "", "\n", { plain = true })[1] or ""
      return ("%s:%s — %s"):format(c.file, M.range_label(M.current_range(c)), first)
    end,
  }, function(choice)
    if choice then
      M.jump(choice)
    end
  end)
end

return M
