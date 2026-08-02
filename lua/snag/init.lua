-- Public Lua API: bind these directly instead of the <Plug> mappings.
local M = {}

function M.base()
  require("snag.session").base()
end

function M.open()
  require("snag.session").open()
end

function M.comment()
  require("snag.comments").add()
end

function M.toggle_text()
  require("snag.comments").toggle_text()
end

function M.list()
  require("snag.comments").browse()
end

function M.reset()
  require("snag.session").reset()
end

function M.export()
  require("snag.export").run()
end

-- Accepted and ignored, so `config = true` keeps working. Nothing to configure.
function M.setup() end

return M
