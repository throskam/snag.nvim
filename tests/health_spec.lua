local H = require("tests.helpers")

-- The first entry whose message contains `needle`.
local function entry(report, needle)
  for _, e in ipairs(report) do
    if e.message:find(needle, 1, true) then
      return e
    end
  end
  return nil
end

describe("health.report", function()
  local dir

  before_each(function()
    dir = H.repo({ ["a.txt"] = { "one" } })
  end)

  after_each(function()
    H.clean(dir)
  end)

  it("reports the checks in a fixed order", function()
    local report = require("snag.health").report()
    assert.equals(5, #report)
    assert.is_truthy(report[1].message:find("Neovim", 1, true))
    assert.is_truthy(report[2].message:find("git", 1, true))
    assert.is_truthy(report[3].message:find("gitsigns", 1, true))
    assert.is_truthy(report[4].message:find("git repository", 1, true))
    assert.is_truthy(report[5].message:find("no review base set", 1, true))
  end)

  it("passes the Neovim version check on a supported version", function()
    assert.equals("ok", require("snag.health").report()[1].level)
  end)

  it("finds git", function()
    assert.equals("ok", entry(require("snag.health").report(), "git version").level)
  end)

  it("errors when gitsigns is missing", function()
    -- gitsigns is not installed in the test runtimepath.
    local e = entry(require("snag.health").report(), "gitsigns.nvim")
    assert.equals("error", e.level)
    assert.is_truthy(e.message:find("not found", 1, true))
  end)

  it("reports the repository root when inside one", function()
    local e = entry(require("snag.health").report(), "git repository")
    assert.equals("ok", e.level)
    assert.is_truthy(e.message:find(dir, 1, true))
  end)

  it("warns when outside a repository", function()
    local outside = vim.fn.resolve(vim.fn.tempname())
    vim.fn.mkdir(outside, "p")
    vim.fn.chdir(outside)
    H.reload()

    local e = entry(require("snag.health").report(), "not inside a git repository")
    assert.equals("warn", e.level)
    vim.fn.delete(outside, "rf")
  end)

  it("says so when no base is set", function()
    local e = entry(require("snag.health").report(), "no review base set")
    assert.equals("info", e.level)
  end)

  it("describes the base and file count when one is set", function()
    local store = require("snag.state").store
    store.base = { ref = "HEAD", label = "working tree" }
    store.files = { "a.txt", "b.txt" }

    local e = entry(require("snag.health").report(), "working tree")
    assert.equals("info", e.level)
    assert.is_truthy(e.message:find("2 changed file(s)", 1, true))
  end)

  it("describes zero changed files when a base is set but nothing has changed", function()
    local store = require("snag.state").store
    store.base = { ref = "HEAD", label = "working tree" }
    store.files = {}

    local e = entry(require("snag.health").report(), "working tree")
    assert.equals("info", e.level)
    assert.is_truthy(e.message:find("0 changed file(s)", 1, true))
  end)
end)

describe("health.check", function()
  local dir

  before_each(function()
    dir = H.repo({ ["a.txt"] = { "one" } })
  end)

  after_each(function()
    H.clean(dir)
  end)

  it("renders a report through vim.health without erroring", function()
    -- Going through the command exercises both health-check discovery
    -- (that Neovim finds lua/snag/health.lua) and rendering.
    assert.has_no.errors(function()
      vim.cmd("checkhealth snag")
    end)
  end)

  it("renders the warn level through vim.health without erroring", function()
    local outside = vim.fn.resolve(vim.fn.tempname())
    vim.fn.mkdir(outside, "p")
    vim.fn.chdir(outside)
    H.reload()

    assert.has_no.errors(function()
      vim.cmd("checkhealth snag")
    end)
    vim.fn.delete(outside, "rf")
  end)
end)
