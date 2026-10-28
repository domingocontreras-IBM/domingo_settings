NVIM ?= nvim
MINI_TAG := v0.18.0
DEPS := tests/.deps
# Each run gets its own throwaway state/cache dirs so tests never touch real
# shada, undo history, or logs. Plugins and Mason tools are read from the real
# data dir (~/.local/share/nvim), so run `make bootstrap` first on a new machine.
TMP := $(shell mktemp -d -t nvim-v2-test)
TEST_ENV := NVIM_V2_TEST=1 XDG_STATE_HOME=$(TMP)/state XDG_CACHE_HOME=$(TMP)/cache NVIM_V2_TEST_TMP=$(TMP)

.PHONY: test deps bootstrap

## Run the full test suite. Run one file with: make test FILE=tests/test_options.lua
test: deps
	@$(TEST_ENV) $(NVIM) --headless --noplugin -u tests/minimal_init.lua \
		-c "lua require('helpers').run('$(FILE)')"

deps: $(DEPS)/mini.nvim

$(DEPS)/mini.nvim:
	@mkdir -p $(DEPS)
	git -c advice.detachedHead=false clone -q --depth 1 --branch $(MINI_TAG) https://github.com/nvim-mini/mini.nvim $@

## Install plugins at lockfile commits, Mason tools, and treesitter parsers.
bootstrap:
	$(NVIM) --headless "+Lazy! restore" +qa
	$(NVIM) --headless "+MasonToolsInstallSync" +qa
	$(NVIM) --headless "+lua require('config.treesitter').install_sync()" +qa
