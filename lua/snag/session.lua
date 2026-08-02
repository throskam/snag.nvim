local M = {}

-- Not resolvable bases: pick_branch opens a second-stage branch picker, reset
-- clears the base entirely. Everything else comes from git.BASES.
local PICK_BRANCH = { kind = "pick_branch", desc = "Base branch — choose from list…" }
local RESET = { kind = "reset", desc = "Reset — normal gitsigns (diff against index)" }

local function choices()
  local bases = require("snag.git").BASES
  local list = { bases[1], PICK_BRANCH }
  for i = 2, #bases do
    list[#list + 1] = bases[i]
  end
  list[#list + 1] = RESET
  return list
end

-- Sets the gitsigns base and refreshes the file list. Never touches buffers or
-- comments — that is :SnagOpen and :SnagReset respectively.
function M.apply(kind, branch)
  local git = require("snag.git")
  local base, err = git.resolve_base(kind, branch)
  if not base then
    vim.notify("snag: " .. (err or "cannot resolve base"), vim.log.levels.ERROR)
    return false
  end
  local state = require("snag.state")
  state.store.base = base
  state.store.files = git.changed_files(base.ref)
  require("snag.buffer").apply_base()
  return true
end

-- Comments are untouched.
local function reset_base()
  local state = require("snag.state")
  state.store.base = nil
  state.store.files = {}
  local ok, gs = pcall(require, "gitsigns")
  if ok then
    pcall(function()
      gs.change_base(nil, true)
    end)
  end
  vim.notify("snag: base reset to normal gitsigns", vim.log.levels.INFO)
end

local function pick_branch()
  local branches = require("snag.git").list_branches()
  if #branches == 0 then
    vim.notify("snag: no other branches found", vim.log.levels.ERROR)
    return
  end
  vim.ui.select(branches, {
    prompt = "Base branch:",
    format_item = function(item)
      return item.label
    end,
  }, function(choice)
    if choice then
      M.apply("base_branch", choice.ref)
    end
  end)
end

function M.base()
  if not require("snag.git").root_or_notify() then
    return
  end
  vim.ui.select(choices(), {
    prompt = "Review base:",
    format_item = function(item)
      return item.desc
    end,
  }, function(choice)
    if not choice then
      return
    end
    if choice.kind == "reset" then
      reset_base()
    elseif choice.kind == "pick_branch" then
      pick_branch()
    else
      M.apply(choice.kind)
    end
  end)
end

-- If no base is set yet, auto-detect one first so this works standalone.
function M.open()
  local git = require("snag.git")
  if not git.root_or_notify() then
    return
  end
  local state = require("snag.state")
  local base = state.store.base
  if not base then
    if not M.apply("base_branch") then
      return
    end
  else
    -- Re-scan: files may have changed since the base was picked, and the list
    -- captured back then would miss them.
    state.store.files = git.changed_files(base.ref)
  end
  require("snag.buffer").open_all(state.store.files)
end

function M.reset()
  if vim.fn.confirm("Reset all review comments?", "&Yes\n&No", 2) ~= 1 then
    return
  end
  require("snag.comments").reset()
  vim.notify("snag: comments reset", vim.log.levels.INFO)
end

return M
