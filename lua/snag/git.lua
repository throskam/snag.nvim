local M = {}

local function run(args)
  local cmd = { "git" }
  vim.list_extend(cmd, args)
  local out = vim.fn.systemlist(cmd)
  return out, vim.v.shell_error
end

-- git quote-escapes paths with non-ASCII bytes ("caf\303\251.txt") unless this is
-- off, and the escaped form is not a path any file command can open. Paths that
-- contain a literal newline are still quoted; those stay unsupported.
local function run_paths(args)
  local cmd = { "-c", "core.quotePath=false" }
  vim.list_extend(cmd, args)
  local out, code = run(cmd)
  if code ~= 0 then
    return {}
  end
  local paths = {}
  for _, line in ipairs(out) do
    if line ~= "" then
      paths[#paths + 1] = line
    end
  end
  return paths
end

-- Cached per cwd: nearly every entry point needs it and each miss is a subprocess.
local root_cache = {}

function M.root()
  local cwd = vim.fn.getcwd()
  local hit = root_cache[cwd]
  if hit ~= nil then
    return hit or nil
  end
  local out, code = run({ "rev-parse", "--show-toplevel" })
  local root = (code == 0 and out[1] and out[1] ~= "") and out[1] or false
  root_cache[cwd] = root
  return root or nil
end

function M.root_or_notify()
  local root = M.root()
  if not root then
    vim.notify("snag: not in a git repository", vim.log.levels.ERROR)
  end
  return root
end

function M.current_branch()
  local out, code = run({ "rev-parse", "--abbrev-ref", "HEAD" })
  if code ~= 0 then
    return nil
  end
  return out[1]
end

-- Fallback for repositories with no remote: detect_base_branch only scans remote
-- branches, so a purely local repo has nothing for it to find.
function M.main_branch()
  for _, name in ipairs({ "main", "master" }) do
    local _, code = run({ "rev-parse", "--verify", "--quiet", name })
    if code == 0 then
      return name
    end
  end
  return nil
end

-- Common names for long-lived integration branches. Detection prefers these so
-- it doesn't accidentally pick a coworker's feature branch off the remote.
local INTEGRATION_NAMES = {
  "main",
  "master",
  "develop",
  "development",
  "staging",
  "stage",
  "trunk",
  "production",
  "release",
}

-- Cap on how many non-integration branches auto-detect will probe. Each probe is
-- a synchronous git call, so an uncapped scan of a repo with hundreds of remote
-- branches would stall the editor for seconds.
local MAX_FALLBACK_CANDIDATES = 25

local function short_name(ref)
  return (ref:gsub("^[^/]+/", ""))
end

local function remote_branches()
  -- Match on the full refname so the remote HEAD symref (refs/remotes/origin/HEAD,
  -- whose short form is the bare remote name) is excluded — checking the short
  -- name would miss it.
  local out, code = run({
    "for-each-ref",
    "--sort=-committerdate",
    "--format=%(refname)",
    "refs/remotes",
  })
  if code ~= 0 then
    return {}
  end
  local list = {}
  for _, ref in ipairs(out) do
    if ref ~= "" and not ref:match("/HEAD$") then
      list[#list + 1] = (ref:gsub("^refs/remotes/", ""))
    end
  end
  return list
end

-- Local heads plus remote-tracking branches, deduped by short name so `main` and
-- `origin/main` collapse. Remotes are added first so they win the tie, matching
-- auto-detect. The current branch is excluded; integration branches sort first.
function M.list_branches()
  local current = M.current_branch()
  local items, seen = {}, {}

  local function add(ref, key)
    if key == current or seen[key] then
      return
    end
    seen[key] = true
    items[#items + 1] = { label = ref, ref = ref, key = key }
  end

  for _, name in ipairs(remote_branches()) do
    add(name, short_name(name))
  end
  local heads, code = run({ "for-each-ref", "--format=%(refname:short)", "refs/heads" })
  if code == 0 then
    for _, name in ipairs(heads) do
      if name ~= "" then
        add(name, name)
      end
    end
  end

  local rank = {}
  for i, name in ipairs(INTEGRATION_NAMES) do
    rank[name] = i
  end
  table.sort(items, function(a, b)
    local ra, rb = rank[a.key] or math.huge, rank[b.key] or math.huge
    if ra ~= rb then
      return ra < rb
    end
    return a.label < b.label
  end)
  return items
end

-- The candidate ref HEAD most recently diverged from: fewest commits since the
-- merge-base (and > 0, so there is an actual diff). Counting `ref..HEAD` is
-- identical to counting merge-base(ref, HEAD)..HEAD but takes one git call instead
-- of two; unrelated histories yield HEAD's full length and rank last.
local function nearest_base(cands)
  local best, best_dist
  for _, cand in ipairs(cands) do
    local out, code = run({ "rev-list", "--count", cand .. "..HEAD" })
    local dist = code == 0 and tonumber(out[1] or "") or nil
    if dist and dist > 0 and (not best_dist or dist < best_dist) then
      best, best_dist = cand, dist
    end
  end
  return best
end

-- Best-effort detection of the branch this branch was cut from. git does not
-- record a "target branch" locally, so we approximate: among integration
-- branches on the remote, pick the one HEAD most recently diverged from. Failing
-- that, probe the most recently updated other branches, capped.
function M.detect_base_branch()
  local current = M.current_branch()
  local integration, others = {}, {}
  for _, name in ipairs(remote_branches()) do
    if short_name(name) ~= current then
      local is_integration = vim.tbl_contains(INTEGRATION_NAMES, short_name(name))
      if is_integration then
        integration[#integration + 1] = name
      elseif #others < MAX_FALLBACK_CANDIDATES then
        others[#others + 1] = name
      end
    end
  end

  return nearest_base(integration) or nearest_base(others)
end

-- Every base kind in one place: session.lua's picker renders `desc`, resolve_base
-- dispatches on `kind`. Adding a base means adding one entry here (and a paragraph
-- to |snag-bases| in the help file).
M.BASES = {
  {
    kind = "base_branch",
    desc = "Base branch — auto-detect (merge-base)",
    resolve = function(branch)
      branch = branch or M.detect_base_branch() or M.main_branch()
      if not branch then
        return nil, "no base branch found"
      end
      local out, code = run({ "merge-base", "HEAD", branch })
      if code ~= 0 or not out[1] then
        return nil, "no merge-base with " .. branch
      end
      return { ref = out[1], label = branch }
    end,
  },
  {
    kind = "last_push",
    desc = "Since last push (@{upstream})",
    resolve = function()
      local out, code = run({ "rev-parse", "--abbrev-ref", "@{upstream}" })
      if code ~= 0 or not out[1] or out[1] == "" then
        return nil, "no upstream tracking branch"
      end
      return { ref = out[1], label = out[1] }
    end,
  },
  {
    kind = "last_commit",
    desc = "Last commit (HEAD~1)",
    resolve = function()
      return { ref = "HEAD~1", label = "HEAD~1" }
    end,
  },
  {
    kind = "uncommitted",
    desc = "Uncommitted (working tree)",
    resolve = function()
      return { ref = "HEAD", label = "working tree" }
    end,
  },
}

function M.resolve_base(kind, branch)
  for _, b in ipairs(M.BASES) do
    if b.kind == kind then
      local base, err = b.resolve(branch)
      if not base then
        return nil, err
      end
      base.kind = kind
      return base
    end
  end
  return nil, "unknown base kind: " .. tostring(kind)
end

-- `git diff` only reports tracked files, so untracked-but-not-ignored ones are
-- added separately — otherwise a brand new file is silently missing from the review.
function M.changed_files(ref)
  local seen, files = {}, {}
  local function add(path)
    if not seen[path] then
      seen[path] = true
      files[#files + 1] = path
    end
  end

  for _, path in ipairs(run_paths({ "diff", "--name-only", ref })) do
    add(path)
  end
  for _, path in ipairs(run_paths({ "ls-files", "--others", "--exclude-standard" })) do
    add(path)
  end

  table.sort(files)
  return files
end

return M
