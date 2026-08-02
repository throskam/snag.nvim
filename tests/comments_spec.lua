local H = require("tests.helpers")

local ns_render = vim.api.nvim_create_namespace("snag_render")

local function open(dir, name)
  vim.cmd.edit(vim.fn.fnameescape(dir .. "/" .. name))
  return vim.api.nvim_get_current_buf()
end

local function rendered(bufnr)
  return vim.api.nvim_buf_get_extmarks(bufnr, ns_render, 0, -1, {})
end

-- Drive the comment input float: wait for it, fill it, and save. :w routes through
-- the input's BufWriteCmd, which is the same path <CR> takes.
local function fill_input(lines)
  vim.wait(500, function()
    return vim.api.nvim_win_get_config(0).relative ~= ""
  end)
  vim.cmd("stopinsert")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.cmd("silent write")
end

describe("comments", function()
  local dir, comments, state

  before_each(function()
    dir = H.repo({ ["a.txt"] = H.lines(10), ["b.txt"] = H.lines(5) })
    comments = require("snag.comments")
    state = require("snag.state")
  end)

  after_each(function()
    H.clean(dir)
  end)

  it("stores a comment against a repo-relative path", function()
    local buf = open(dir, "a.txt")
    comments.create(buf, require("snag.buffer").rel_path(buf), 3, 3, "hmm")

    local list = state.store.comments
    assert.equals(1, #list)
    assert.equals("a.txt", list[1].file)
  end)

  it("renders virtual text below the commented range", function()
    local buf = open(dir, "a.txt")
    comments.create(buf, "a.txt", 3, 5, "hmm")
    assert.equals(1, #rendered(buf))
  end)

  -- The regression that motivated keying comments by file: :SnagOpen wipes every
  -- buffer and reopens it, which invalidates both the buffer number and the
  -- extmark the comment was anchored to.
  it("survives the buffer being wiped and reopened", function()
    local buf = open(dir, "a.txt")
    comments.create(buf, "a.txt", 4, 6, "hmm")

    vim.cmd("silent! %bwipeout")
    local reopened = open(dir, "a.txt")
    assert.not_equals(buf, reopened)

    local c = state.store.comments[1]
    local s, e = comments.current_range(c)
    assert.equals(4, s)
    assert.equals(6, e)
    -- Re-anchored to the new buffer, and drawn there.
    assert.equals(reopened, c.bufnr)
    assert.equals(1, #rendered(reopened))
  end)

  it("keeps the position an edit moved it to across a wipe", function()
    local buf = open(dir, "a.txt")
    comments.create(buf, "a.txt", 4, 4, "hmm")
    -- Two new lines above the comment push it from line 4 to line 6.
    vim.api.nvim_buf_set_lines(buf, 0, 0, false, { "new", "new" })
    assert.equals(6, comments.current_range(state.store.comments[1]))

    vim.cmd("silent! %bwipeout!")
    open(dir, "a.txt")
    -- The file on disk never changed, so line 6 is what re-anchoring should use.
    assert.equals(6, comments.current_range(state.store.comments[1]))
  end)

  it("tracks lines inserted above it", function()
    local buf = open(dir, "a.txt")
    comments.create(buf, "a.txt", 5, 5, "hmm")
    vim.api.nvim_buf_set_lines(buf, 1, 1, false, { "inserted" })

    local s, e = comments.current_range(state.store.comments[1])
    assert.equals(6, s)
    assert.equals(6, e)
  end)

  it("clamps to the last line when the file has shrunk", function()
    local buf = open(dir, "a.txt")
    comments.create(buf, "a.txt", 9, 10, "hmm")
    vim.cmd("silent! %bwipeout!")

    -- Rewrite the file with only three lines, then reopen: attaching must clamp
    -- rather than throw on an out-of-range row.
    vim.fn.writefile(H.lines(3), dir .. "/a.txt")
    local reopened = open(dir, "a.txt")

    local s, e = comments.current_range(state.store.comments[1])
    assert.equals(3, s)
    assert.equals(3, e)
    assert.equals(1, #rendered(reopened))
  end)

  -- Regression for the async race between M.add capturing bufnr/s/e and the input
  -- float's on_submit calling M.store: the buffer can shrink underneath the float
  -- (e.g. the user switches windows, edits, or gitsigns resets a hunk) while it is
  -- still open and still loaded, so store() must clamp rather than throw.
  it("clamps rather than throws when store's range is past the buffer's shrunk end", function()
    local buf = open(dir, "a.txt")
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "only one line now" })

    assert.has_no.errors(function()
      comments.create(buf, "a.txt", 9, 10, "hmm")
    end)

    assert.equals(1, #state.store.comments)
    local c = state.store.comments[1]
    assert.equals(1, c.lnum_start)
    assert.equals(1, c.lnum_end)
    assert.equals(1, #rendered(buf))
  end)

  it("returns nil and adds nothing when store is called against an unloaded buffer", function()
    local buf = open(dir, "a.txt")
    vim.cmd("silent! bwipeout!")

    local cid
    assert.has_no.errors(function()
      cid = comments.create(buf, "a.txt", 3, 3, "hmm")
    end)

    assert.is_nil(cid)
    assert.equals(0, #state.store.comments)
  end)

  -- Regression: M.add's on_submit used to discard M.store's return value, so the
  -- same race that clamp/pcall guard against in store() closed the float
  -- normally while silently losing the comment. A crash was at least visible;
  -- silence is not, so the failure must now surface to the user.
  it("notifies rather than silently losing the comment when the buffer disappears", function()
    local file_win = vim.api.nvim_get_current_win()
    open(dir, "a.txt")
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    comments.add()

    vim.wait(500, function()
      return vim.api.nvim_win_get_config(0).relative ~= ""
    end)
    local float_win = vim.api.nvim_get_current_win()
    vim.cmd("stopinsert")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "hmm" })

    -- The file buffer disappears while the float is still open — e.g. the user
    -- switched windows and closed it, or gitsigns reset a hunk underneath —
    -- so M.store will return nil when the float finally saves.
    vim.api.nvim_set_current_win(file_win)
    vim.cmd("silent! bwipeout!")
    vim.api.nvim_set_current_win(float_win)

    local orig_notify = vim.notify
    local captured
    vim.notify = function(msg, level)
      captured = { msg = msg, level = level }
    end

    vim.cmd("silent write")

    vim.notify = orig_notify

    assert.equals(0, #state.store.comments)
    assert.is_not_nil(captured)
    assert.equals(vim.log.levels.ERROR, captured.level)
    assert.is_truthy(captured.msg:find("snag:", 1, true))
  end)

  it("only draws comments belonging to the buffer's file", function()
    local a = open(dir, "a.txt")
    comments.create(a, "a.txt", 2, 2, "on a")
    local b = open(dir, "b.txt")
    comments.show(b)

    assert.equals(1, #rendered(a))
    assert.equals(0, #rendered(b))
  end)

  it("edits an existing comment instead of stacking a second one", function()
    local buf = open(dir, "a.txt")
    comments.create(buf, "a.txt", 3, 4, "first")

    vim.api.nvim_win_set_cursor(0, { 4, 0 })
    comments.add()
    fill_input({ "second" })

    assert.equals(1, #state.store.comments)
    assert.equals("second", state.store.comments[1].text)
  end)

  it("deletes a comment on an empty edit, and its anchor with it", function()
    local buf = open(dir, "a.txt")
    comments.create(buf, "a.txt", 3, 3, "doomed")

    comments.prompt_edit(state.store.comments[1])
    fill_input({ "" })

    assert.equals(0, #state.store.comments)
    assert.equals(0, #rendered(buf))
    local anchors =
      vim.api.nvim_buf_get_extmarks(buf, vim.api.nvim_create_namespace("snag_anchor"), 0, -1, {})
    assert.equals(0, #anchors)
  end)

  it("hides and shows text in every loaded buffer", function()
    local a = open(dir, "a.txt")
    comments.create(a, "a.txt", 2, 2, "on a")
    local b = open(dir, "b.txt")
    comments.create(b, "b.txt", 2, 2, "on b")

    comments.toggle_text()
    assert.equals(0, #rendered(a))
    assert.equals(0, #rendered(b))

    comments.toggle_text()
    assert.equals(1, #rendered(a))
    assert.equals(1, #rendered(b))
  end)

  it("reset clears comments and every extmark", function()
    local buf = open(dir, "a.txt")
    comments.create(buf, "a.txt", 3, 3, "hmm")
    comments.reset()

    assert.equals(0, #state.store.comments)
    assert.equals(0, #rendered(buf))
  end)

  it("round-trips a multi-line comment through render, browse and export", function()
    local buf = open(dir, "a.txt")
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    comments.add()
    fill_input({ "first line", "", "third line" })

    local c = state.store.comments[1]
    assert.equals("first line\n\nthird line", c.text)

    -- One extmark holding three virtual lines, not three extmarks.
    vim.api.nvim_set_current_buf(buf)
    comments.show(buf)
    local marks = vim.api.nvim_buf_get_extmarks(
      buf,
      vim.api.nvim_create_namespace("snag_render"),
      0,
      -1,
      { details = true }
    )
    assert.equals(1, #marks)
    assert.equals(3, #marks[1][4].virt_lines)

    -- The export quotes every line.
    local out = require("snag.export").build_markdown("b", "m", { c }, function()
      return { code = { "line 3" }, ft = "text" }
    end)
    assert.is_truthy(vim.tbl_contains(out, "> first line"))
    assert.is_truthy(vim.tbl_contains(out, "> third line"))
  end)

  it("adds nothing when add is cancelled", function()
    local buf = open(dir, "a.txt")
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    comments.add()

    vim.wait(500, function()
      return vim.api.nvim_win_get_config(0).relative ~= ""
    end)
    vim.cmd("stopinsert")
    vim.api.nvim_feedkeys("q", "mx", false)

    assert.equals(0, #state.store.comments)
    assert.equals(0, #rendered(buf))
  end)
end)

describe("buffer.rel_path", function()
  local dir

  before_each(function()
    dir = H.repo({ ["a.txt"] = H.lines(3) })
  end)

  after_each(function()
    H.clean(dir)
  end)

  it("is relative to the repo root", function()
    local buf = open(dir, "a.txt")
    assert.equals("a.txt", require("snag.buffer").rel_path(buf))
  end)

  it("is nil for an unnamed buffer", function()
    local buf = vim.api.nvim_create_buf(true, false)
    assert.is_nil(require("snag.buffer").rel_path(buf))
  end)

  it("is nil for a file outside the repository", function()
    local outside = vim.fn.resolve(vim.fn.tempname())
    vim.fn.mkdir(outside, "p")
    vim.fn.writefile({ "x" }, outside .. "/elsewhere.txt")
    local buf = open(outside, "elsewhere.txt")
    assert.is_nil(require("snag.buffer").rel_path(buf))
    vim.fn.delete(outside, "rf")
  end)

  it("finds the buffer holding a path", function()
    local buf = open(dir, "a.txt")
    assert.equals(buf, require("snag.buffer").find("a.txt"))
    assert.is_nil(require("snag.buffer").find("nope.txt"))
  end)
end)

describe("comments.range_label", function()
  it("writes a single line number when the range is one line", function()
    assert.equals("3", require("snag.comments").range_label(3, 3))
  end)

  it("writes start-end for a span", function()
    assert.equals("3-7", require("snag.comments").range_label(3, 7))
  end)
end)
