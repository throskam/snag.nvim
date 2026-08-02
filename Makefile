.PHONY: test lint format luacheck

PLENARY := .tests/plenary.nvim

test: $(PLENARY)
	nvim --headless --noplugin -u tests/minimal_init.lua \
		-c "PlenaryBustedDirectory tests/ { minimal_init = 'tests/minimal_init.lua' }"

$(PLENARY):
	git clone --depth 1 https://github.com/nvim-lua/plenary.nvim $@

lint:
	stylua --check lua plugin tests
	luacheck lua plugin tests

luacheck:
	luacheck lua plugin tests

format:
	stylua lua plugin tests
