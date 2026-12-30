# AGENTS.md

Guidance for anyone (person or agent) changing this repo. These are recommendations, but following them keeps the docs, tests, and config from drifting apart.

## What this repo is

A macOS terminal setup: Neovim, tmux, iTerm colors and fonts, and the `nv` shell helper. `install.sh` links it into `$HOME`. The main checkout lives at `~/Github/domingo_settings`, and `~/.config/nvim` points at its `nvim/` folder, so edits there change the editor the owner is using right now.

## Layout

```
AGENTS.md            this file
WORKFLOW.md          how agent-run changes go from plan to merged PR
README.md            short intro and setup steps
KEYMAPS.md           every key; nvim/tests/test_keymaps.lua checks it against the real mappings
DEPENDENCIES.md      Homebrew packages and how every version is pinned; nvim/tests/test_dependencies.lua checks them
deps.lock            exact Homebrew and release-binary versions; install.sh brew-pins the first and installs the second
TESTING.md           how the suite works, what each test file covers, the manual checklist
IDEAS.md             possible future work, with a short pitch for each
Makefile             make lint / make test / make check / make bootstrap / make lock
install.sh           links configs into $HOME, idempotent, backs up what it replaces
bin/nv               nv: one nvim per git checkout (linked into ~/.local/bin)
bin/dev-tmux         dev-tmux: Kiro / nv / shell layout for a repo, and new worktree sessions (linked into ~/.local/bin)
workmux/config.yaml  workmux settings (linked to ~/.config/workmux/config.yaml)
kiro/agents/workmux.json  Kiro agent whose hooks report status to workmux (linked into ~/.kiro/agents)
codebook/            codebook.example.toml is committed; codebook.toml is the personal, gitignored word list
fonts/               JetBrainsMono Nerd Font Mono and its license (OFL.txt)
iterm/               Breadog color preset, the source of the palette
tmux/.tmux.conf      tmux config (~/.tmux.conf links here)
.github/workflows/   CI: runs make lint on every PR
.work/               agent handoff files per branch (gitignored, see WORKFLOW.md)
nvim/
  init.lua           entry point
  lua/config/        options, keymaps, autocmds, LSP, git, GitHub, Kiro, autosave/reload, statusline, tabs, tools
  lua/plugins/       lazy.nvim specs, one file per area
  lua/theme/         Breadog colorscheme and palette
  after/ftplugin/    per-filetype indent (2-space types)
  colors/            colorscheme entry point
  lazy-lock.json     exact plugin commits
  mason-lock.json    exact Mason tool versions and the Mason registry release
  tests/             mini.test suite (helpers, lock readers, one test_*.lua per area, fixtures/)
```

## When you change something

| You change | Also update |
|---|---|
| Any nvim behavior | A test in `nvim/tests/` that fails without your change. Add to the matching `test_<area>.lua`, or start a new file for a new area. |
| A keymap (nvim or tmux) | `KEYMAPS.md`, in the matching section. `test_keymaps.lua` and `test_tmux.lua` fail if a mapping and the doc disagree. Every leader mapping needs a `desc`. |
| A test file or what it covers | The coverage table in `TESTING.md`. Add a manual check there if something can only be verified by eye or with real accounts. |
| A plugin | Pin it with `version = "^<major>"` when it has release tags, update `nvim/lazy-lock.json`, and keep `test_plugins.lua` passing. Prefer actively maintained plugins. |
| A language server, linter, or formatter | `nvim/lua/config/tools.lua` (installed by Mason, not Homebrew), and its exact version in `nvim/mason-lock.json`. |
| A Homebrew dependency | `deps.lock`, `DEPENDENCIES.md`, the `brew install` line in `README.md`, and the explanation list (`test_dependencies.lua` checks they agree). |
| A dependency's version (adding one, updating one, or finding one that floats) | Record the exact version in its lock (`deps.lock` `brew` or `bin` lines, `nvim/mason-lock.json`, `nvim/lazy-lock.json`, or a commit SHA in `.github/workflows/`), follow "Updating dependencies" in `TESTING.md`, and add a drift test if nothing checks it yet. |
| `bin/nv` | `test_nv.lua`, and the `nv` sections in `README.md` and `KEYMAPS.md`. |
| `bin/dev-tmux` | `test_dev_tmux.lua`, and the `dev-tmux` sections in `README.md` and `KEYMAPS.md`. |
| `workmux/config.yaml` or `kiro/agents/workmux.json` | `test_workmux.lua`, and the `dev-tmux` sections in `README.md` and `KEYMAPS.md`. Keep the agent's hooks an array: Kiro rewrites the object form in place, through the link. |
| `tmux/.tmux.conf` | `test_tmux.lua` and the tmux section of `KEYMAPS.md`. |
| `install.sh` | Keep it safe to re-run: check before appending, back up before replacing. Tests run it with a fake `brew`. |
| A file or folder in the layout above | This file. |

## Checks

- `make lint`: stylua formatting, Lua syntax, shell syntax. Takes a few seconds. CI runs it on every PR, and it is a required check.
- `make test`: the full suite, about two minutes. It needs the local plugins and Mason tools (`make bootstrap`), so CI can't run it.
- `make check`: both. Run it before opening a PR, and again on the PR's final commit before merging. This is the merge gate for the full suite. There is no git hook on purpose: a two-minute hook on every commit or push gets in the way more than it helps.
- `make test FILE=nvim/tests/test_git.lua`: one file, while you work.
- `make lock`: records the installed Homebrew versions in `deps.lock`, after a deliberate `brew upgrade` (see "Updating dependencies" in `TESTING.md`).

Tests should never touch the owner's real state. Use `H.tmp` for files, `H.git_repo()` for repos, private tmux servers (`tmux -L`), and `H.dictionary()` for spelling. Tests should not need the network. `TESTING.md` explains how to write tests that don't hang.

## Agent workflow

Changes run by agents (plan, implement, review, merge) follow [WORKFLOW.md](WORKFLOW.md). These safety rules apply to every agent, whatever the task:

- Never print environment variables (`env`, `printenv`). `~/.zshenv` holds secrets.
- Every tmux call in a test or experiment goes to a private server, addressed by socket path or a unique `-L` name. Never `-L default`, which is the owner's real server.
- Start fake programs by absolute path. A bare `kiro-cli` runs the real Kiro.
- Never run `workmux setup`, `workmux update`, or workmux against the real HOME: tests point HOME and the XDG dirs at a temp folder, as in test_workmux.lua.
- Never press Enter in tmux copy mode without a selection: it empties the clipboard. Tests use a fake `pbcopy`.
- Only the main session merges. Agents never force-push or run `install.sh` against the real `$HOME`.
- Never run a Homebrew command that changes state on the owner's machine (`install`, `upgrade`, `pin`, `unpin`, `cleanup`, `uninstall`, `update`), even when a test message suggests one. Read-only `brew list` and `brew info` are fine. Tests run install.sh with a fake `brew` (`BREW=`), as in test_install.lua.
- Agents don't run `make bootstrap`: it installs into the owner's real `~/.local/share/nvim`.

## Git and GitHub

- Work on a feature branch, ideally in its own worktree, and open a PR into `main`. `main` requires a PR, an up-to-date branch, and a passing `lint` check. No approvals are required.
- This personal repo does not use Jira or other ticket IDs. Leave them out of commits, branches, and PRs.
- Commit messages: a short imperative summary, for example `Fix hD diffing against the tip of main`.
- PR titles: lowercase, concrete, under about 70 characters, no trailing period. Name the actual change.
- PR bodies: at most two plain sentences. The first says what was wrong, in the past tense. The second starts with "This PR" and says what changes and what keeps working. Write keys as plain words ("Space hg"), because GitHub hides `<leader>`.
- Never commit `codebook/codebook.toml`, tokens, work hostnames, internal project names, or anything from `~/.config` outside this repo. Run `gitleaks git` and `gitleaks dir .` before pushing anything new.

## Style

- Lua follows `nvim/.stylua.toml`. Run `stylua --config-path nvim/.stylua.toml nvim` before committing. `nvim/.styluaignore` skips `tests/fixtures/`, whose files must keep their exact formatting.
- Match the existing patterns: config logic in `lua/config/`, plugin specs in `lua/plugins/`, colors from `lua/theme/palette.lua`.
- Comments explain only what the code can't, such as a plugin or OS behaving in a surprising way. Don't narrate what the code does.
- User-facing text (KEYMAPS.md, notifications, `desc` strings) is plain and short.
