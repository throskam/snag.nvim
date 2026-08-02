local M = {}

-- Session state. Comments outlive :SnagOpen wiping every buffer, so this table
-- is the only thing that persists across a review.
M.store = {
  base = nil,
  files = {},
  comments = {},
  text_visible = true,
}

local next_id = 1

function M.add_comment(c)
  c.id = next_id
  next_id = next_id + 1
  M.store.comments[#M.store.comments + 1] = c
  return c.id
end

function M.remove_comment(id)
  for i, c in ipairs(M.store.comments) do
    if c.id == id then
      table.remove(M.store.comments, i)
      return true
    end
  end
  return false
end

function M.clear_comments()
  M.store.comments = {}
  next_id = 1
end

return M
