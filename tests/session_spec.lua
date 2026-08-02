local H = require("tests.helpers")

describe("session.base picker", function()
  local dir, select_stub

  before_each(function()
    dir = H.repo({ ["a.txt"] = { "one" } })
    select_stub = vim.ui.select
  end)

  after_each(function()
    vim.ui.select = select_stub
    H.clean(dir)
  end)

  it("offers the base kinds in a stable order", function()
    local captured
    vim.ui.select = function(items)
      captured = items
    end
    require("snag.session").base()

    local kinds = vim.tbl_map(function(item)
      return item.kind
    end, captured)
    assert.same({
      "base_branch",
      "pick_branch",
      "last_push",
      "last_commit",
      "uncommitted",
      "reset",
    }, kinds)
  end)

  it("gives every entry the exact, documented description", function()
    local captured
    vim.ui.select = function(items)
      captured = items
    end
    require("snag.session").base()

    local descs = vim.tbl_map(function(item)
      return item.desc
    end, captured)
    assert.same({
      "Base branch — auto-detect (merge-base)",
      "Base branch — choose from list…",
      "Since last push (@{upstream})",
      "Last commit (HEAD~1)",
      "Uncommitted (working tree)",
      "Reset — normal gitsigns (diff against index)",
    }, descs)
  end)
end)

describe("git.BASES", function()
  local dir

  before_each(function()
    dir = H.repo({ ["a.txt"] = { "one" } })
  end)

  after_each(function()
    H.clean(dir)
  end)

  it("lists the resolvable kinds in picker order", function()
    local kinds = vim.tbl_map(function(b)
      return b.kind
    end, require("snag.git").BASES)
    assert.same({ "base_branch", "last_push", "last_commit", "uncommitted" }, kinds)
  end)

  it("gives every entry a resolver", function()
    for _, b in ipairs(require("snag.git").BASES) do
      assert.equals("function", type(b.resolve))
    end
  end)
end)
