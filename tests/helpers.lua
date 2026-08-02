local H = {}

local MODULES = {
  "snag",
  "snag.buffer",
  "snag.comments",
  "snag.export",
  "snag.git",
  "snag.health",
  "snag.input",
  "snag.session",
  "snag.state",
}

function H.git(dir, args)
  local cmd = { "git", "-C", dir }
  vim.list_extend(cmd, args)
  local out = vim.fn.system(cmd)
  assert(vim.v.shell_error == 0, table.concat(cmd, " ") .. " failed: " .. out)
  return out
end

function H.write(dir, name, lines)
  local path = dir .. "/" .. name
  vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")
  vim.fn.writefile(lines, path)
  return path
end

-- Drop the plugin's modules so each test starts from empty state (comments, base
-- and the cached repo root all live in module locals).
function H.reload()
  for _, name in ipairs(MODULES) do
    package.loaded[name] = nil
  end
end

-- A throwaway git repo with one commit, made the working directory. `files` is a
-- name -> lines table committed as the initial state.
function H.repo(files)
  -- tempname() on macOS lives under /var, a symlink to /private/var; resolve it so
  -- paths compare equal to the root git reports.
  local dir = vim.fn.resolve(vim.fn.tempname())
  vim.fn.mkdir(dir, "p")
  H.git(dir, { "init", "-q", "-b", "main", "." })
  H.git(dir, { "config", "user.email", "test@example.com" })
  H.git(dir, { "config", "user.name", "Test" })
  H.git(dir, { "config", "commit.gpgsign", "false" })
  for name, lines in pairs(files or {}) do
    H.write(dir, name, lines)
  end
  H.git(dir, { "add", "-A" })
  H.git(dir, { "commit", "-qm", "init" })
  vim.fn.chdir(dir)
  H.reload()
  return dir
end

function H.clean(dir)
  vim.cmd("silent! noautocmd %bwipeout!")
  H.reload()
  if dir then
    vim.fn.delete(dir, "rf")
  end
end

-- Lines 1..n as "line 1", "line 2", ...
function H.lines(n, prefix)
  local out = {}
  for i = 1, n do
    out[i] = (prefix or "line ") .. i
  end
  return out
end

return H
