NVIM ?= nvim
MINI_TAG := v0.18.0
TESTS := nvim/tests
DEPS := $(TESTS)/.deps
# Each run gets its own throwaway state/cache dirs so tests never touch real
# shada, undo history, or logs. XDG_CONFIG_HOME points at a temp dir whose
# nvim/ links to this checkout, so a plain `nvim` started by a test (nv, tmux)
# loads the config under test instead of ~/.config/nvim. Plugins and Mason
# tools are read from the real data dir (~/.local/share/nvim), so run
# `make bootstrap` first on a new machine.
TMP := $(shell mktemp -d "$${TMPDIR:-/tmp}/nvim-v2-test.XXXXXX")
TEST_ENV := env -u TMUX -u TMUX_PANE NVIM_V2_TEST=1 XDG_STATE_HOME=$(TMP)/state XDG_CACHE_HOME=$(TMP)/cache XDG_CONFIG_HOME=$(TMP)/config NVIM_V2_TEST_TMP=$(TMP)
# Hard cap per test file (seconds). Each test case also has a 45s cap (nvim/tests/helpers.lua).
FILE_TIMEOUT ?= 180
FILES := $(if $(FILE),$(FILE),$(wildcard $(TESTS)/test_*.lua))
# macOS has no `timeout`; perl's alarm kills the run after FILE_TIMEOUT seconds
RUN_WITH_TIMEOUT := perl -e 'alarm shift; exec @ARGV or die' $(FILE_TIMEOUT)

.PHONY: test deps bootstrap lint check lock

## Everything a PR must pass before merging: lint, then the full suite.
check: lint test

## Fast checks, also run by CI: Lua formatting (stylua), Lua syntax, shell syntax.
STYLUA ?= $(or $(shell command -v stylua),$(HOME)/.local/share/nvim/mason/bin/stylua)
lint:
	$(STYLUA) --check --config-path nvim/.stylua.toml nvim
	$(NVIM) --headless --noplugin -u NONE -l $(TESTS)/syntax_check.lua
	bash -n install.sh
	zsh -n bin/nv.zsh
	zsh -n bin/dev-tmux

## Run the full test suite. Run one file with: make test FILE=nvim/tests/test_options.lua
## Each file runs in its own process so one stuck file can't block the rest.
test: deps
	@mkdir -p $(TMP)/config && ln -sfn $(CURDIR)/nvim $(TMP)/config/nvim
	@failed=""; \
	for f in $(FILES); do \
		$(TEST_ENV) $(RUN_WITH_TIMEOUT) $(NVIM) --headless --noplugin -u $(TESTS)/minimal_init.lua \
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

## Install plugins, Mason tools, treesitter parsers, and codediff's diff library at their locked versions.
bootstrap:
	$(NVIM) --headless "+Lazy! restore" +qa
	$(NVIM) --headless "+MasonToolsInstallSync" +qa
	$(NVIM) --headless "+lua require('config.treesitter').install_sync()" +qa
	$(NVIM) --headless "+CodeDiff install" "+sleep 20" +qa

## Record the installed Homebrew versions in deps.lock, after upgrading one on purpose.
lock:
	$(NVIM) --headless --noplugin -u NONE -l $(TESTS)/update_lock.lua
