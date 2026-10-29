NVIM ?= nvim
MINI_TAG := v0.18.0
DEPS := tests/.deps
# Each run gets its own throwaway state/cache dirs so tests never touch real
# shada, undo history, or logs. Plugins and Mason tools are read from the real
# data dir (~/.local/share/nvim), so run `make bootstrap` first on a new machine.
TMP := $(shell mktemp -d -t nvim-v2-test)
TEST_ENV := NVIM_V2_TEST=1 XDG_STATE_HOME=$(TMP)/state XDG_CACHE_HOME=$(TMP)/cache NVIM_V2_TEST_TMP=$(TMP)
# Hard cap per test file (seconds). Each test case also has a 45s cap (tests/helpers.lua).
FILE_TIMEOUT ?= 180
FILES := $(if $(FILE),$(FILE),$(wildcard tests/test_*.lua))
# macOS has no `timeout`; perl's alarm kills the run after FILE_TIMEOUT seconds
RUN_WITH_TIMEOUT := perl -e 'alarm shift; exec @ARGV or die' $(FILE_TIMEOUT)

.PHONY: test deps bootstrap

## Run the full test suite. Run one file with: make test FILE=tests/test_options.lua
## Each file runs in its own process so one stuck file can't block the rest.
test: deps
	@failed=""; \
	for f in $(FILES); do \
		$(TEST_ENV) $(RUN_WITH_TIMEOUT) $(NVIM) --headless --noplugin -u tests/minimal_init.lua \
			-c "lua local ok, err = pcall(function() require('helpers').run('$$f') end); if not ok then io.stderr:write('Test run error: ' .. tostring(err) .. '\n'); vim.cmd('cquit 1') end"; \
		code=$$?; \
		if [ $$code -eq 142 ]; then echo "\nTIMEOUT: $$f was killed after $(FILE_TIMEOUT)s"; fi; \
		if [ $$code -ne 0 ]; then failed="$$failed $$f"; fi; \
		echo; \
	done; \
	if [ -n "$$failed" ]; then echo "FAILED:$$failed"; exit 1; else echo "ALL TEST FILES PASSED"; fi

deps: $(DEPS)/mini.nvim

$(DEPS)/mini.nvim:
	@mkdir -p $(DEPS)
	git -c advice.detachedHead=false clone -q --depth 1 --branch $(MINI_TAG) https://github.com/nvim-mini/mini.nvim $@

## Install plugins at lockfile commits, Mason tools, treesitter parsers, and
## codediff's diff library.
bootstrap:
	$(NVIM) --headless "+Lazy! restore" +qa
	$(NVIM) --headless "+MasonToolsInstallSync" +qa
	$(NVIM) --headless "+lua require('config.treesitter').install_sync()" +qa
	$(NVIM) --headless "+CodeDiff install" "+sleep 20" +qa
