local export = require("snag.export")

-- build_markdown takes code_lookup as a parameter precisely so it can be driven
-- without a repo on disk.
local function lookup(code, ft)
  return function()
    return { code = code, ft = ft or "lua" }
  end
end

local function comment(overrides)
  return vim.tbl_extend("force", {
    file = "lua/thing.lua",
    lnum_start = 3,
    lnum_end = 3,
    text = "needs a guard",
  }, overrides or {})
end

describe("export.build_markdown", function()
  it("titles the document with the branch and base", function()
    local out = export.build_markdown("feat/x", "origin/main", {}, lookup({}))
    assert.equals("# Review comments — feat/x vs origin/main", out[1])
  end)

  it("falls back to ? for an unknown branch or base", function()
    local out = export.build_markdown(nil, nil, {}, lookup({}))
    assert.equals("# Review comments — ? vs ?", out[1])
  end)

  it("writes a single line number for a one-line comment", function()
    local out = export.build_markdown("b", "m", { comment() }, lookup({ "local x = 1" }))
    assert.is_truthy(vim.tbl_contains(out, "### lua/thing.lua:3"))
  end)

  it("writes a range for a multi-line comment", function()
    local c = comment({ lnum_start = 3, lnum_end = 7 })
    local out = export.build_markdown("b", "m", { c }, lookup({ "a", "b" }))
    assert.is_truthy(vim.tbl_contains(out, "### lua/thing.lua:3-7"))
  end)

  it("quotes the comment text, one > per line", function()
    local c = comment({ text = "first\nsecond" })
    local out = export.build_markdown("b", "m", { c }, lookup({ "code" }))
    assert.is_truthy(vim.tbl_contains(out, "> first"))
    assert.is_truthy(vim.tbl_contains(out, "> second"))
  end)

  it("fences code with three backticks and the filetype", function()
    local out = export.build_markdown("b", "m", { comment() }, lookup({ "local x = 1" }, "lua"))
    local body = table.concat(out, "\n")
    assert.is_truthy(body:find("```lua\nlocal x = 1\n```", 1, true))
  end)

  it("grows the fence past any backtick run in the snippet", function()
    local code = { "Example:", "```lua", "local x = 1", "```" }
    local out = export.build_markdown("b", "m", { comment() }, lookup(code, "markdown"))
    assert.is_truthy(vim.tbl_contains(out, "````markdown"))
    -- The inner fence survives verbatim rather than terminating the block early.
    assert.is_truthy(vim.tbl_contains(out, "```lua"))
    local closing = 0
    for _, line in ipairs(out) do
      if line == "````" then
        closing = closing + 1
      end
    end
    assert.equals(1, closing)
  end)

  it("handles a snippet with a longer fence than the code it quotes", function()
    local out = export.build_markdown("b", "m", { comment() }, lookup({ "`````" }, ""))
    assert.is_truthy(vim.tbl_contains(out, "``````"))
  end)

  it("still emits an empty block when the code cannot be read", function()
    local out = export.build_markdown("b", "m", { comment() }, function()
      return nil
    end)
    assert.is_truthy(vim.tbl_contains(out, "### lua/thing.lua:3"))
    assert.is_truthy(vim.tbl_contains(out, "```"))
  end)

  it("emits one section per comment", function()
    local comments = { comment(), comment({ file = "other.lua", lnum_start = 9, lnum_end = 9 }) }
    local out = export.build_markdown("b", "m", comments, lookup({ "x" }))
    assert.is_truthy(vim.tbl_contains(out, "### lua/thing.lua:3"))
    assert.is_truthy(vim.tbl_contains(out, "### other.lua:9"))
  end)
end)
