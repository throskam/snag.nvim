if vim.g.loaded_snag then
  return
end
vim.g.loaded_snag = true

-- Every entry point is a lazy require, so nothing in lua/snag is loaded until
-- the user actually starts a review.
local ACTIONS = {
  { name = "base", cmd = "SnagBase", mode = "n", desc = "Set the review comparison base" },
  { name = "open", cmd = "SnagOpen", mode = "n", desc = "Open all changed files for review" },
  {
    name = "comment",
    cmd = "SnagComment",
    mode = { "n", "x" },
    desc = "Add or edit a review comment",
  },
  {
    name = "toggle-text",
    fn = "toggle_text",
    cmd = "SnagToggleText",
    mode = "n",
    desc = "Toggle review comment text",
  },
  { name = "list", cmd = "SnagList", mode = "n", desc = "Browse review comments" },
  { name = "reset", cmd = "SnagReset", mode = "n", desc = "Reset all review comments" },
  {
    name = "export",
    cmd = "SnagExport",
    mode = "n",
    desc = "Export review comments as Markdown",
  },
}

for _, action in ipairs(ACTIONS) do
  local fn = function()
    require("snag")[action.fn or action.name]()
  end
  vim.keymap.set(action.mode, "<Plug>(snag-" .. action.name .. ")", fn, { silent = true })
  vim.api.nvim_create_user_command(action.cmd, fn, { desc = action.desc })
end

-- Keep comment virtual text in sync as buffers come and go. The guard matters:
-- these fire on every buffer, and until a review command has loaded snag.state
-- there cannot be a comment to draw, so the plugin stays unloaded at startup.
local function with_comments(fn)
  return function(args)
    if not package.loaded["snag.state"] then
      return
    end
    if vim.bo[args.buf].buftype ~= "" then
      return
    end
    fn(require("snag.comments"), args.buf)
  end
end

local aug = vim.api.nvim_create_augroup("Snag", { clear = true })

vim.api.nvim_create_autocmd({ "BufEnter", "BufWinEnter" }, {
  group = aug,
  desc = "Anchor and draw review comments for the entered buffer",
  callback = with_comments(function(comments, buf)
    comments.show(buf)
  end),
})

-- BufUnload fires while the buffer text (and so its extmarks) still exists, unlike
-- BufDelete/BufWipeout. It is the last chance to record where comments ended up.
vim.api.nvim_create_autocmd("BufUnload", {
  group = aug,
  desc = "Save review comment positions before the buffer's extmarks are freed",
  callback = with_comments(function(comments, buf)
    comments.detach(buf)
  end),
})
