local M = {}

local comments = require("snag.comments")

local export_buf

-- A fence longer than the longest backtick run in the snippet, so code that itself
-- contains ``` (markdown, docs, this plugin's own README) cannot break out of the
-- block it is quoted in.
local function fence_for(lines)
  local longest = 2
  for _, line in ipairs(lines) do
    for run in line:gmatch("`+") do
      if #run > longest then
        longest = #run
      end
    end
  end
  return ("`"):rep(longest + 1)
end

function M.build_markdown(branch, base_label, comment_list, code_lookup)
  local out = {
    ("# Review comments — %s vs %s"):format(branch or "?", base_label or "?"),
    "",
  }
  for _, c in ipairs(comment_list) do
    out[#out + 1] = ("### %s:%s"):format(c.file, comments.range_label(c.lnum_start, c.lnum_end))
    local snip = code_lookup(c) or { code = {}, ft = "" }
    local fence = fence_for(snip.code)
    out[#out + 1] = fence .. (snip.ft or "")
    for _, l in ipairs(snip.code) do
      out[#out + 1] = l
    end
    out[#out + 1] = fence
    for _, tl in ipairs(vim.split(c.text or "", "\n", { plain = true })) do
      out[#out + 1] = "> " .. tl
    end
    out[#out + 1] = ""
  end
  return out
end

-- A loaded buffer wins over disk: comment lines track the buffer as it is edited.
local function file_lines(file, path)
  local bufnr = require("snag.buffer").find(file)
  if bufnr then
    return vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  end
  local ok, all = pcall(vim.fn.readfile, path)
  if not ok then
    return nil
  end
  return all
end

function M.code_lookup(c)
  local empty = { code = {}, ft = "" }
  local root = require("snag.git").root()
  if not root then
    return empty
  end
  local path = root .. "/" .. c.file
  local all = file_lines(c.file, path)
  if not all then
    return empty
  end
  local code = {}
  for i = math.max(c.lnum_start, 1), math.min(c.lnum_end, #all) do
    code[#code + 1] = all[i]
  end
  local ft = vim.filetype.match({ filename = path }) or ""
  return { code = code, ft = ft }
end

function M.open_scratch(lines)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = "markdown"
  vim.bo[buf].modifiable = true
  local width = math.floor(vim.o.columns * 0.8)
  local height = math.floor(vim.o.lines * 0.8)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    border = "rounded",
    title = " Snag export ",
  })
  vim.keymap.set("n", "q", function()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end, { buffer = buf, silent = true })
  export_buf = buf
  return buf
end

-- So repeated exports don't orphan a float.
function M.close()
  if export_buf and vim.api.nvim_buf_is_valid(export_buf) then
    vim.api.nvim_buf_delete(export_buf, { force = true })
  end
  export_buf = nil
end

function M.run()
  local state = require("snag.state")
  local git = require("snag.git")
  M.close()
  -- Sync before quoting code, so line numbers and snippets agree.
  comments.sync_all()
  local base = state.store.base
  local lines = M.build_markdown(
    git.current_branch(),
    base and base.label or "?",
    state.store.comments,
    M.code_lookup
  )
  M.open_scratch(lines)
end

return M
