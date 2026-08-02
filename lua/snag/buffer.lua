local M = {}

-- Repo-relative path, or nil when the buffer is not a file inside the repository.
-- Comments key off this, so a path outside the repo would neither re-anchor nor
-- export sensibly.
function M.rel_path(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" then
    return nil
  end
  local root = require("snag.git").root()
  if not root then
    return nil
  end
  local prefix = vim.fn.resolve(root) .. "/"
  local full = vim.fn.resolve(name)
  if full:sub(1, #prefix) == prefix then
    return full:sub(#prefix + 1)
  end
  return nil
end

function M.find(file)
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) and M.rel_path(bufnr) == file then
      return bufnr
    end
  end
  return nil
end

-- Must run before the files open: gitsigns binds its base when it attaches, and
-- attach is async, so a base set later misses an in-flight one. The global form
-- also re-diffs buffers that already attached; the require is what makes a lazy
-- plugin manager load gitsigns, so it doubles as the wait.
function M.apply_base()
  local base = require("snag.state").store.base
  if not (base and base.ref) then
    return
  end
  local ok, gs = pcall(require, "gitsigns")
  if not ok then
    vim.notify("snag: gitsigns.nvim is required for diff signs", vim.log.levels.WARN)
    return
  end
  local applied, err = pcall(gs.change_base, base.ref, true)
  if not applied then
    vim.notify("snag: could not set gitsigns base: " .. tostring(err), vim.log.levels.WARN)
  end
end

function M.open_all(files)
  local root = require("snag.git").root_or_notify()
  if not root then
    return
  end
  if #files == 0 then
    vim.notify("snag: no changed files for this base", vim.log.levels.INFO)
    return
  end

  local comments = require("snag.comments")
  -- Wiping the buffers destroys their extmarks, so save the live comment positions
  -- first. BufUnload does this too; this covers a config that ignores the event.
  comments.sync_all()
  vim.cmd("silent! %bwipeout")

  M.apply_base()

  for _, f in ipairs(files) do
    vim.cmd.edit(vim.fn.fnameescape(root .. "/" .. f))
  end
  vim.cmd("silent! bfirst")

  comments.show(vim.api.nvim_get_current_buf())
end

return M
