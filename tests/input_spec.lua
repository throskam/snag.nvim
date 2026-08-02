describe("input.open", function()
  local input

  before_each(function()
    package.loaded["snag.input"] = nil
    input = require("snag.input")
  end)

  after_each(function()
    vim.cmd("silent! noautocmd %bwipeout!")
  end)

  it("opens a floating scratch buffer", function()
    local buf, win = input.open({ title = "a.txt:3" }, function() end)
    assert.is_true(vim.api.nvim_buf_is_valid(buf))
    assert.not_equals("", vim.api.nvim_win_get_config(win).relative)
    -- acwrite, not nofile: a nofile buffer is never written, so BufWriteCmd
    -- would never fire and `:w` could not save. See Step 3.
    assert.equals("acwrite", vim.bo[buf].buftype)
  end)

  it("shows a footer documenting the save and cancel keys", function()
    local _, win = input.open({ title = "a.txt:3" }, function() end)
    local footer = vim.api.nvim_win_get_config(win).footer
    assert.is_true(#footer > 0)
    local text = footer[1][1]
    assert.is_truthy(text:find("save", 1, true))
    assert.is_truthy(text:find("cancel", 1, true))
  end)

  it("prefills with the existing text, one buffer line per text line", function()
    local buf = input.open({ title = "a.txt:3", text = "first\nsecond" }, function() end)
    assert.same({ "first", "second" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
  end)

  it("submits the buffer contents on :write", function()
    local got
    local buf = input.open({ title = "a.txt:3" }, function(text)
      got = text
    end)
    vim.cmd("stopinsert")
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "one", "two" })
    vim.cmd("silent write")
    assert.equals("one\ntwo", got)
  end)

  it("strips trailing blank lines from the submission", function()
    local got
    local buf = input.open({ title = "a.txt:3" }, function(text)
      got = text
    end)
    vim.cmd("stopinsert")
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "one", "", "  " })
    vim.cmd("silent write")
    assert.equals("one", got)
  end)

  it("closes the window after submitting", function()
    local _, win = input.open({ title = "a.txt:3" }, function() end)
    vim.cmd("stopinsert")
    vim.cmd("silent write")
    assert.is_false(vim.api.nvim_win_is_valid(win))
  end)

  it("passes nil to on_submit when cancelled with q", function()
    local called, got = false, "unset"
    input.open({ title = "a.txt:3", text = "keep me" }, function(text)
      called, got = true, text
    end)
    vim.cmd("stopinsert")
    -- "m", not "n": the "n" flag means "do not remap", which bypasses the
    -- buffer-local `q` mapping entirely and the test would never fire it.
    vim.api.nvim_feedkeys("q", "mx", false)
    assert.is_true(called)
    assert.is_nil(got)
  end)

  it("calls on_submit at most once", function()
    local count = 0
    input.open({ title = "a.txt:3" }, function()
      count = count + 1
    end)
    vim.cmd("stopinsert")
    vim.cmd("silent write")
    assert.equals(1, count)
  end)
end)
