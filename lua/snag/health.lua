local M = {}

local h = vim.health

-- The checks as data, so they can be asserted directly: vim.health writes into a
-- buffer nothing can read back, so rendering and deciding have to be separable.
function M.report()
  local out = {}
  local function add(level, message)
    out[#out + 1] = { level = level, message = message }
  end

  local v = vim.version()
  local version = ("Neovim %d.%d.%d"):format(v.major, v.minor, v.patch)
  if vim.fn.has("nvim-0.12") == 1 then
    add("ok", version)
  else
    add("error", version .. " — 0.12 or newer is required")
  end

  if vim.fn.executable("git") == 1 then
    add("ok", vim.trim(vim.fn.system({ "git", "--version" })))
  else
    add("error", "git not found in $PATH")
  end

  if pcall(require, "gitsigns") then
    add("ok", "gitsigns.nvim found")
  else
    add("error", "gitsigns.nvim not found — the diff itself will not render")
  end

  local root = require("snag.git").root()
  if root then
    add("ok", "git repository: " .. root)
  else
    add("warn", "the current directory is not inside a git repository")
  end

  local store = require("snag.state").store
  if store.base then
    add(
      "info",
      ("base: %s (%s), %d changed file(s)"):format(store.base.label, store.base.ref, #store.files)
    )
  else
    add("info", "no review base set")
  end

  return out
end

function M.check()
  h.start("snag.nvim")
  for _, e in ipairs(M.report()) do
    h[e.level](e.message)
  end
end

return M
