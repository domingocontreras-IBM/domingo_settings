# Testing

The config is covered by a [mini.test](https://github.com/nvim-mini/mini.nvim/blob/main/readmes/mini-test.md) suite. Each test case starts a fresh headless child Neovim with the real config (`nvim/init.lua`), drives it with real keystrokes, and checks the result.

```sh
make test                              # full suite
make test FILE=tests/test_options.lua  # one file
```

- The test runner clones mini.nvim (pinned tag) into `tests/.deps/` on first run.
- Each run uses throwaway state and cache dirs under `$TMPDIR`, so tests never touch your shada, undo history or logs.
- Plugins and Mason tools are read from the real data dir (`~/.local/share/nvim`). On a new machine run `make bootstrap` first.
- Tests set `NVIM_V2_TEST=1`, which only turns off network actions (plugin and tool auto-installs).
- Startup time has a 150 ms budget. Going over adds a note to the output but does not fail the run.

## Layout

- `tests/helpers.lua`: child setup, waiting, fixtures, temp git repos
- `tests/test_*.lua`: one file per area
- `tests/fixtures/`: sample projects and expected formatter output
