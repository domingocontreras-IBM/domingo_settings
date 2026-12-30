# Testing

The config is covered by a [mini.test](https://github.com/nvim-mini/mini.nvim/blob/main/readmes/mini-test.md) suite in `nvim/tests/`. Each test case starts a fresh headless child Neovim with the real config (`nvim/init.lua`), drives it with real keystrokes, and checks the result.

```sh
make lint                                   # stylua, Lua syntax, shell syntax (seconds; CI runs this)
make test                                   # full suite (about two minutes)
make test FILE=nvim/tests/test_options.lua  # one file
make check                                  # lint, then the full suite: run before opening and before merging a PR
make lock                                   # record installed Homebrew versions in deps.lock after a deliberate upgrade
```

- The test runner clones mini.nvim (pinned tag) into `nvim/tests/.deps/` on first run.
- Each run uses throwaway state and cache dirs under `$TMPDIR`, so tests never touch your shada, undo history or logs.
- Each run also points `XDG_CONFIG_HOME` at a temp dir whose `nvim/` links to the checkout being tested. A plain `nvim` started by a test (`nv`, tmux panes) loads that checkout, not `~/.config/nvim`, so tests in a worktree test the worktree.
- Spelling tests use a throwaway copy of `codebook/codebook.example.toml` (`H.dictionary()`), never your personal `codebook/codebook.toml`.
- Plugins and Mason tools are read from the real data dir (`~/.local/share/nvim`). On a new machine run `make bootstrap` first.
- Tests set `NVIM_V2_TEST=1`, which only turns off network actions (plugin and tool auto-installs).
- Tests run with `TMUX` and `TMUX_PANE` unset, so no child nvim can reach your real tmux or the Kiro running in it. Tmux tests set them for their private server.
- Startup time has a 150 ms budget. Going over adds a note to the output but does not fail the run.

## CI and merging

GitHub Actions runs `make lint` on every PR, and `main` requires it to pass. The full suite needs the local plugins, Mason tools, tmux and Homebrew packages, so it runs locally: `make check` on the PR's final commit is the gate before merging.

## Time limits

A stuck test fails instead of hanging the run:

- Each test file runs in its own nvim process and is killed after 180 s (`make test FILE_TIMEOUT=60` to change it).
- Each test case's child nvim kills itself after 45 s (`H.case_timeout` in `nvim/tests/helpers.lua`).
- A syntax error in a test file fails immediately.
- Waits (`H.wait`) poll from the runner side with explicit timeouts, never with a blocking call inside the child.

## Writing tests that don't hang

- Don't `type_keys` a key that leaves nvim waiting for more input (a bare `<leader>` or `g`). The child then refuses further calls. Open popups through their API with `child.api_notify` instead (see the which-key test).
- In pickers, wait for fzf to show its results before typing, then wait for the filtered count before `<CR>` (`H.fzf_pick`).
- tmux runs prefix bindings only for a client. To press `Ctrl-s` and then a key, attach a control-mode client and send keys with `send-keys -K` (`attach()` in `test_tmux.lua`).

## Layout

- `nvim/tests/helpers.lua`: child setup, waiting, fixtures, temp git repos, throwaway dictionaries, picker driving
- `nvim/tests/lsp_helpers.lua`: waiting for language servers and diagnostics, Python project fixtures
- `nvim/tests/syntax_check.lua`: the Lua syntax check behind `make lint`
- `nvim/tests/locks.lua`: reads `deps.lock` and Homebrew's state; used by `test_dependencies.lua` and `make lock`
- `nvim/tests/workmux_helpers.lua`: the throwaway world for `test_dev_tmux.lua` and `test_workmux.lua` (private tmux server, temp HOME and XDG dirs, a PATH built from scratch, fake `kiro-cli` and `uv`, the pinned workmux)
- `nvim/tests/update_lock.lua`: `make lock`
- `nvim/tests/test_*.lua`: one file per area
- `nvim/tests/fixtures/`: sample projects; `nvim/tests/fixtures/expected/` holds the exact output `<leader>cf` must produce

## What's covered

| File | Checks |
|---|---|
| `test_startup.lua` | No errors or warnings at startup, 150 ms startup budget (warning only), opening files under 300 ms, a plain `nvim` started by a test loads the checkout under test |
| `test_options.lua` | IDE-style settings, ui2, line-number toggle, `<Esc>` clears search, 4 vs 2 spaces per file type, `.editorconfig` override |
| `test_theme.lua` | Palette matches `iterm/Breadog.itermcolors`, contrast ratios for text and signs, no broken highlight links, `:terminal` colors |
| `test_keymaps.lua` | `KEYMAPS.md` and the real keymaps match in both directions; every leader key has a description |
| `test_python.lua` | basedpyright/ruff/codebook attach; `.venv` python and ruff are used (Mason ruff otherwise); diagnostics; `pyproject.toml` rules; `<leader>cf` output; saving never formats; `<leader>gd`; add-to-dictionary; a missing dictionary is created from the example; completion popup without snippets |
| `test_completion.lua` | Completion menu with real keys: opens with nothing selected, `<CR>` makes a new line unless an item was picked with `<C-n>`, `<Tab>` accepts the first item, `<C-e>` closes and `<C-Space>` opens the menu; code files offer buffer words; markdown, text, commit messages, and Octo buffers offer none |
| `test_languages.lua` | Servers attach and treesitter highlights for YAML, JSON, TOML, Markdown, Terraform, Dockerfile, compose, bash, Lua; formatter output per file type; hadolint; dictionary words; all Mason tools and parsers installed |
| `test_ui.lua` | Picker (files without gitignored, grep, preview layout, code-action menu), file tree (toggle, dotfiles, dimmed gitignored, follow file, tree keys, `v` split, new file, outside changes, `nvim .`), tabs, statusline, which-key, autopairs, indent guides, sticky scroll, CSV |
| `test_git.lua` | Gutter signs and colors, untracked files, blame text including "Not Committed Yet", blame toggle, `]h`/`[h`, preview and reset, `<leader>hg` gutter against the branch's merge base (new files, toggling back, origin/main, no base), changed-files list, diff view and colors, `<leader>hD` (merge-base default, fetches origin first, warns and still opens when the fetch fails, typed refs, cancel), statusline git info, default branch detection (origin's HEAD, then origin/main, origin/master, main, master), octo setup (offline, with a stub `gh`), octo reviews use local files, octo's `BufEnter` hook is quiet with no review open |
| `test_github.lua` | `<leader>hP` with a fake `gh`: lists open PRs with drafts marked, no preview, the `gh pr list` arguments, doesn't block while gh runs, picking a PR opens its diff from a local `origin` with the PR's base and without checking anything out, cancel, gh failing, no open PRs, gh missing |
| `test_autosave.lua` | Autosave timing (normal and insert mode, debounce, buffer switch), never formats, skipped buffers, silent reload (focused, unfocused, splits), conflict keeps edits in undo, deleted files |
| `test_nv.lua` | `bin/nv` in a private tmux server: one nvim per git checkout (subfolders share it, worktrees get their own), switches the client to another session's nvim, never moves the client from a pane you aren't looking at (another pane, a background window, a session no client shows), hashed socket names (long similar names don't collide, under 104 characters), per-session outside git, stale sockets, runs without `~/.zshrc`, plain nvim outside tmux |
| `test_kiro.lua` | `<leader>ks`/`<leader>kp` with a fake `kiro-cli` in a private tmux server: the runner has no `TMUX`, the buffer or selection (line, character, block, block to line ends with `$`) arrives as one bracketed paste with no Enter, control characters can't end the paste, focus moves to Kiro, Kiro in nvim's window wins, other windows, picker and cancel, copy mode, bracketed paste off, no Kiro pane, never nvim's own pane, outside tmux, empty buffer, the scratch prompt (not autosaved, emptied after sending, `u` restores, reused, kept when nothing was sent or only a selection) |
| `test_dev_tmux.lua` | `dev-tmux` in a private tmux setup with a fake `kiro-cli`: Kiro left half, nv top right, shell bottom right, focus on Kiro, sized for the terminal when run from a small pane, panes start in the repo root, a `#` in the path, switches the client inside tmux and attaches outside, the question when the session exists (attach, new worktree), `dev-tmux new <task>` inside and outside tmux, creating the main session first, worktrees work on the main checkout, task-name checks, no workmux falls back to attaching, the layout's nv leaves you in the new session when the repo's nvim is in another one, exact session names, folder names outside git (a second run attaches without asking, `new` opens nothing), a folder argument, quitting Kiro or nvim leaves a shell, `nv` from the bottom pane, bad arguments |
| `test_workmux.lua` | The shipped workmux config with the pinned workmux in a private tmux server and a throwaway HOME (layout and folders, `.env*` copies, `uv sync` only with `pyproject.toml` and never fatal, no update check or first-run prompt, `remove` keeps uncommitted work), and the Kiro agent (hooks report working and done through workmux, a format Kiro doesn't rewrite) |
| `test_tmux.lua` | tmux config in a private server: options, numbering from 1, splits in the current folder, copy to clipboard with `v`/`y`, `Ctrl-s u` and copy-mode scrolling and `?` search (pressed through a control-mode client), mouse bindings unchanged, colors, Ctrl-h/j/k/l both directions, vim-tmux-navigator's tmux half loads from nvim's copy, no TPM, `Ctrl-s a` opens the workmux dashboard, every tmux key in `KEYMAPS.md` |
| `test_install.lua` | `install.sh` against a throwaway `$HOME`: config links (nvim, tmux, workmux, the Kiro agent), the `dev-tmux` and `nv` links and PATH line, `.zshrc` lines added once (none again for an older install, no nv.zsh source line), fonts, re-running changes nothing, backups and `restore.sh`, `brew pin` for each deps.lock package, once, a warning when a version differs, and no pins when brew isn't on PATH (fake `brew`), the `bin` install from a `file://` fixture (versioned folder, link, second run offline, checksum mismatch installs nothing) |
| `test_plugins.lua` | Installed commits match `lazy-lock.json`, tagged plugins sit on a release tag, removed old plugins stay gone, Mason tools and the Mason registry match `nvim/mason-lock.json`, treesitter parsers sit at the revisions nvim-treesitter pins, codediff's library matches its version, `make bootstrap` updates parsers at an old revision |
| `test_dependencies.lua` | Every Homebrew package is at its `deps.lock` version and pinned; release binaries (workmux) are at their deps.lock versions; deps.lock, DEPENDENCIES.md and README list the same packages; drift messages for both; git on PATH; CI actions pinned to commits, no `-latest` runner, CI nvim and stylua match the locks |

Tests that touch the outside world clean up after themselves: tmux tests use private servers (`tmux -L`, and `TMUX_TMPDIR` for `dev-tmux`), workmux tests also point HOME and the XDG dirs at a temp folder, and the clipboard test restores your clipboard.

## Updating dependencies

Every version is pinned (see "Pinned versions" in [DEPENDENCIES.md](DEPENDENCIES.md#pinned-versions)), so nothing changes until you do this:

1. Change only what you mean to:
   - Plugins: `:Lazy update` inside nvim (moves tagged plugins to the newest release within their major version) rewrites `nvim/lazy-lock.json`. Treesitter parsers and codediff's library follow the plugin versions.
   - Mason tools: in `nvim/mason-lock.json`, set the versions you want. For versions newer than the pinned registry, first set `registry` to the output of `gh release view -R mason-org/mason-registry --json tagName -q .tagName` and run `make bootstrap`; then `:Mason` shows the newer versions. Don't update in `:Mason`: nvim puts the locked version back at its next start.
   - Homebrew: `brew unpin tmux && brew upgrade tmux && brew pin tmux`, then `make lock`. There's no going back afterwards.
   - Release binaries (workmux): in deps.lock set the version, the release asset URL, and `curl -fsSL <url> | shasum -a 256`, then `./install.sh`. Don't use `workmux update`.
   - CI: if neovim or stylua changed, set `NVIM_VERSION` or `STYLUA_VERSION` in `.github/workflows/lint.yml` to match. For a new actions/checkout, `git ls-remote https://github.com/actions/checkout refs/tags/<tag>`, and keep the tag in the comment after the SHA.
2. `make bootstrap`, then `make check`.
3. If a formatter's output changed on purpose (e.g. a new ruff version), regenerate the files in `nvim/tests/fixtures/expected/` and review the diff before committing.
4. Commit the lock files.

## Manual checks

These need a real terminal, your accounts, or your eyes. Run through them once after setup and after big changes.

- [ ] iTerm shows the theme as expected: nvim, tmux borders and the shell all use the same Breadog colors; icons render (JetBrainsMono Nerd Font Mono).
- [ ] Mouse: scrolling in nvim and in the Kiro pane; clicking a tab in the tab bar; clicking a file in the tree.
- [ ] In nvim inside tmux, `Ctrl-Space` in insert mode opens the completion menu, and in a markdown file Enter after a word makes a new line.
- [ ] Ctrl+click on a symbol in nvim jumps to its definition (iTerm may treat Ctrl+click as right-click; `<leader>gd` always works).
- [ ] Copy from Kiro CLI's chat with a mouse drag, then paste into nvim. If Kiro captures the mouse, use `Ctrl-s [`, `v`, `y`.
- [ ] In the Kiro pane (`kiro-cli chat`, and `kiro-cli --v2`), `Ctrl-s u` scrolls back through the chat, `C-u`/`C-d`/`C-b`/`C-f`/`k`/`j`/`g`/`G` and `/` move as in nvim, and `q` returns to Kiro's prompt with the draft intact.
- [ ] After `Ctrl-s u`, the mouse wheel still scrolls and a mouse drag still copies to the clipboard.
- [ ] Shift+Enter in Kiro CLI inside tmux inserts a newline instead of sending.
- [ ] Paste a multi-line block into Kiro CLI inside tmux: it arrives as one paste, not line by line.
- [ ] With Kiro CLI and nv in one tmux window, `<leader>ks` on a multi-line buffer puts the whole text in Kiro's input as one paste, focuses Kiro, and sends nothing until you press Enter. Kiro's chat stays visible the whole time.
- [ ] `<leader>ho` lists PRs for a github.com repo (needs `gh auth login`).
- [ ] On a checked-out PR branch, `<leader>hO` shows the real file on the right, and LSP works there (hover, `<leader>gd`).
- [ ] `<leader>hP` in a real GitHub repo lists its open PRs and opens one in the diff view without changing the branch.
- [ ] Kiro edits a file that's open in nvim: the change shows up within about a second, and `<leader>hd` shows it in the diff view.
- [ ] `dev-tmux` in a real repo from an iTerm tab outside tmux: Kiro CLI starts on the left (answer its "Trust this workspace?" prompt if it asks), nv top right, a shell bottom right, and the splits fit the window. `Ctrl-s d`, then `dev-tmux` again and `a`, returns to the same session.
- [ ] From inside another tmux session, `dev-tmux ~/Github/<repo>` switches to that repo's session, and `tmux ls` shows no duplicate.
- [ ] `dev-tmux` twice in a real repo: the second time, Enter and a task name open `wm-<task>` with Kiro, nv, and a shell. Kiro asks "Trust this workspace?" once. The first session is untouched.
- [ ] In that worktree's Kiro, send a prompt. `Ctrl-s a` shows it working, then done. No hook lines appear in Kiro's chat. `kiro-cli --v2 --agent workmux` also reports.
- [ ] In the `Ctrl-s a` popup, Enter on a worktree's row jumps to that session.
- [ ] The `workmux` agent offers the same tools and MCP servers as the default agent (`/tools`), and asks no more permission questions for reads.
- [ ] After Kiro starts with the `workmux` agent, `git -C ~/Github/domingo_settings status` is clean. Kiro didn't rewrite the linked agent file.
- [ ] `workmux remove` in the worktree's shell pane: it refuses while there are uncommitted changes, and after cleanup it returns to the main session.
- [ ] `nv file` from the main session's shell, after `cd`-ing into a worktree, jumps to the worktree session's nvim.
- [ ] `brew outdated` shows the deps.lock packages as `[pinned at …]`, and `brew upgrade` skips them.
