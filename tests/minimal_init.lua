local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")

vim.opt.runtimepath:prepend(root)
vim.opt.runtimepath:prepend(root .. "/.tests/plenary.nvim")

-- Absolute, so `require("tests.helpers")` keeps resolving after a test chdirs into
-- a temporary repository.
package.path = root .. "/?.lua;" .. root .. "/?/init.lua;" .. package.path
vim.opt.swapfile = false
vim.opt.shadafile = "NONE"

vim.cmd("runtime plugin/plenary.vim")
-- Tests run with --noplugin, so the plugin's commands and autocommands have to be
-- sourced by hand; several tests exercise them directly.
vim.cmd("runtime plugin/snag.lua")
