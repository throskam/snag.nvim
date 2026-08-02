local H = require("tests.helpers")

describe("git.changed_files", function()
  local dir, git

  before_each(function()
    dir = H.repo({ ["a.txt"] = { "one" } })
    git = require("snag.git")
  end)

  after_each(function()
    H.clean(dir)
  end)

  it("lists tracked files that differ from the ref", function()
    vim.fn.writefile({ "changed" }, dir .. "/a.txt")
    assert.same({ "a.txt" }, git.changed_files("HEAD"))
  end)

  it("includes untracked files, which git diff never reports", function()
    H.write(dir, "brand-new.txt", { "hi" })
    assert.same({ "brand-new.txt" }, git.changed_files("HEAD"))
  end)

  it("excludes ignored files", function()
    H.write(dir, ".gitignore", { "ignored.txt" })
    H.write(dir, "ignored.txt", { "hi" })
    assert.same({ ".gitignore" }, git.changed_files("HEAD"))
  end)

  it("returns non-ASCII paths unquoted, so they can be opened", function()
    vim.fn.writefile({ "hi" }, dir .. "/café.txt")
    H.git(dir, { "add", "café.txt" })
    assert.same({ "café.txt" }, git.changed_files("HEAD"))
  end)

  it("sorts and does not repeat a file that is both modified and listed twice", function()
    vim.fn.writefile({ "changed" }, dir .. "/a.txt")
    H.write(dir, "z.txt", { "hi" })
    H.write(dir, "b.txt", { "hi" })
    assert.same({ "a.txt", "b.txt", "z.txt" }, git.changed_files("HEAD"))
  end)

  it("returns an empty list for a bad ref rather than erroring", function()
    assert.same({}, git.changed_files("no-such-ref"))
  end)
end)

describe("git.list_branches", function()
  local dir, git

  before_each(function()
    dir = H.repo({ ["a.txt"] = { "one" } })
    git = require("snag.git")
    H.git(dir, { "branch", "develop" })
    H.git(dir, { "branch", "feature/thing" })
    H.git(dir, { "checkout", "-q", "-b", "feat/current" })
  end)

  after_each(function()
    H.clean(dir)
  end)

  local function keys(items)
    return vim.tbl_map(function(item)
      return item.key
    end, items)
  end

  it("excludes the current branch", function()
    assert.is_false(vim.tbl_contains(keys(git.list_branches()), "feat/current"))
  end)

  it("sorts integration branches to the top", function()
    local k = keys(git.list_branches())
    assert.equals("main", k[1])
    assert.equals("develop", k[2])
  end)

  it("lists non-integration branches after, alphabetically", function()
    local k = keys(git.list_branches())
    assert.equals("feature/thing", k[#k])
  end)

  it("dedupes a local branch against its remote counterpart", function()
    -- A bare "remote" with main pushed to it: origin/main and main must collapse.
    local remote = vim.fn.resolve(vim.fn.tempname())
    vim.fn.mkdir(remote, "p")
    H.git(remote, { "init", "-q", "--bare", "." })
    H.git(dir, { "remote", "add", "origin", remote })
    H.git(dir, { "push", "-q", "origin", "main" })

    local found = {}
    for _, item in ipairs(git.list_branches()) do
      found[item.key] = (found[item.key] or 0) + 1
    end
    assert.equals(1, found["main"])
    -- Remotes are added first, so the remote ref wins the tie.
    local labels = vim.tbl_map(function(i)
      return i.label
    end, git.list_branches())
    assert.is_truthy(vim.tbl_contains(labels, "origin/main"))
    vim.fn.delete(remote, "rf")
  end)
end)

describe("git.resolve_base", function()
  local dir, git

  before_each(function()
    dir = H.repo({ ["a.txt"] = { "one" } })
    git = require("snag.git")
  end)

  after_each(function()
    H.clean(dir)
  end)

  it("resolves uncommitted to the working tree", function()
    local base = git.resolve_base("uncommitted")
    assert.equals("HEAD", base.ref)
    assert.equals("working tree", base.label)
  end)

  it("resolves last_commit to HEAD~1", function()
    assert.equals("HEAD~1", git.resolve_base("last_commit").ref)
  end)

  it("errors without an upstream", function()
    local base, err = git.resolve_base("last_push")
    assert.is_nil(base)
    assert.equals("no upstream tracking branch", err)
  end)

  it("rejects an unknown kind", function()
    local base, err = git.resolve_base("nonsense")
    assert.is_nil(base)
    assert.is_truthy(err:find("unknown base kind", 1, true))
  end)

  it("resolves a named base branch to its merge-base", function()
    H.git(dir, { "checkout", "-q", "-b", "feat/x" })
    vim.fn.writefile({ "two" }, dir .. "/a.txt")
    H.git(dir, { "commit", "-qam", "work" })

    local base = git.resolve_base("base_branch", "main")
    assert.equals("main", base.label)
    assert.equals(vim.trim(H.git(dir, { "rev-parse", "main" })), base.ref)
  end)

  it("falls back to the local main branch when there is no remote", function()
    H.git(dir, { "checkout", "-q", "-b", "feat/x" })
    vim.fn.writefile({ "two" }, dir .. "/a.txt")
    H.git(dir, { "commit", "-qam", "work" })

    -- No remotes exist, so detect_base_branch finds nothing and main_branch runs.
    assert.equals("main", require("snag.git").main_branch())
    assert.equals("main", git.resolve_base("base_branch").label)
  end)
end)

describe("git.root", function()
  local dir

  before_each(function()
    dir = H.repo({ ["a.txt"] = { "one" } })
  end)

  after_each(function()
    H.clean(dir)
  end)

  it("finds the repo root", function()
    assert.equals(dir, require("snag.git").root())
  end)

  it("returns nil outside a repository", function()
    local outside = vim.fn.resolve(vim.fn.tempname())
    vim.fn.mkdir(outside, "p")
    vim.fn.chdir(outside)
    H.reload()
    -- Skip when the temp dir itself happens to sit inside a repo.
    if vim.fn.system({ "git", "rev-parse", "--show-toplevel" }) and vim.v.shell_error ~= 0 then
      assert.is_nil(require("snag.git").root())
    end
    vim.fn.delete(outside, "rf")
  end)
end)
