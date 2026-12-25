# Ideas

Possible future work. Nothing here is built yet. Each idea has a short pitch and what it would take.

## workmux: one worktree and tmux session per Kiro task

**Pitch:** Two Kiro sessions editing the same checkout can overwrite each other's files and mix their changes into one diff. [workmux](https://github.com/raine/workmux) gives each task its own git worktree on its own branch, plus its own tmux session with the usual layout (nv, terminal, kiro-cli). `workmux add fix-login` sets it all up, and `workmux remove fix-login` cleans it up. The main session stays as it is.

**Flow:**

1. `workmux add fix-login` (optionally `-p "..."` to start Kiro with a prompt). It creates the worktree, copies `.env*`, runs `uv sync` when there's a `pyproject.toml`, opens the three windows, and switches to them.
2. Move between tasks with `prefix s`, or watch them with `workmux dashboard`.
3. Review in that session's nv, then commit and open a PR from its terminal window.
4. `workmux remove fix-login` once the PR merges. `workmux close` / `open` pause and resume a task, and `kiro-cli chat --resume` picks up its conversation.

**What it would take:**

- `nv` keyed on the git checkout root instead of the tmux session name (next idea). Without it, every worktree in one tmux session shares one nvim.
- `nv` as a script on `PATH`, so workmux can start it in new windows without loading `~/.zshrc`.
- A global `~/.config/workmux/config.yaml` in this repo: `mode: session`, `worktree_dir: ~/worktrees/{project}`, the three windows, `post_create` hooks, `default_session` to return to the main session.
- `brew install raine/workmux/workmux`, added to `DEPENDENCIES.md`.
- Optional: a Kiro custom agent whose hooks call `workmux set-window-status`, so the dashboard shows which Kiro is working or done. workmux lists Kiro status tracking as not yet supported, so this is manual.
- `<leader>ks` needs no change: it only looks for Kiro in nvim's own tmux session, so each task's nv sends to that task's Kiro.

## `nv` keyed on the git checkout root

**Pitch:** `nv` keeps one nvim per tmux session, which keeps two autosaving nvims off the same files. Keying it on the checkout root (`git rev-parse --show-toplevel`) keeps that guarantee and also gives each git worktree its own nvim. It also fixes a bug: the socket name keeps only the first 24 characters of the session name, so two sessions with similar long names share one nvim.

**What it would take:**

- Socket name like `nvim-v2-<repo name>-<short hash of the full path>.sock`, under the 104-character macOS limit.
- Outside a git repo, fall back to today's per-session behavior.
- `tmux switch-client` before `select-window`/`select-pane`, so `nv` can jump to an nvim in another session.
- Tests: two worktrees get two nvims, two panes in one checkout share one, long similar names don't collide, jumping across sessions works.

## Move the iTerm preferences into this repo

**Pitch:** iTerm loads its preferences from `~/Github/domingo_settings_old/iterm2`, the old settings repo. Keeping them here would leave one source of truth for the terminal setup.

**What it would take:** review `com.googlecode.iterm2.plist` for anything private (hostnames, profiles, paths) before committing it, then point iTerm's "Load settings from a custom folder" at `iterm/`.

## Open the usual layout when tmux starts in a repo

**Problem:** Every time I start working in a repo, I rebuild the same layout by hand: Kiro on the left half, nv top right, and a terminal bottom right for tests, commands, and commits.

**Pitch:** One command, run from the repo, creates or reattaches a tmux session named after the repo with that layout already open. Kiro starts on the left, `nv` on the top right, and a shell on the bottom right. If the session already exists, the command just attaches to it.

**What it would take:**

- A small script (for example `dev`) in `bin/`, using plain tmux commands. No new tool is needed.
- A session name taken from the repo folder, with a fallback for folders that aren't git repos.
- Pane sizes (50% left, roughly 60/40 split on the right), configurable later if needed.
- Tests in a private tmux server: the three panes exist with the right commands, and running it a second time reattaches instead of creating a duplicate session.
- Fits with workmux: workmux could later use the same layout for each worktree session, so this would be built once.

## Scroll Kiro's chat from the keyboard

**Problem:** Reading back through Kiro's chat needs the mouse. That's slow when your hands are already on the keyboard.

**Pitch:** Add keyboard scrolling for Kiro's chat with nvim-style keys: `Ctrl-u` / `Ctrl-d` for half a page, `Ctrl-b` / `Ctrl-f` for a full page, `k` / `j` for one line, `g` / `G` for the top / bottom, and `/` to search. Mouse scrolling, mouse selection, and copy keep working exactly as they do now. This adds the keys and takes nothing away.

**What it would take:**

- First, find out where Kiro's chat history lives. If it's in tmux's scrollback, copy mode (`prefix [`) already supports these keys. Then the work is a one-press shortcut that jumps to the Kiro pane and enters scroll mode, plus a `KEYMAPS.md` entry. If Kiro keeps its history in its own full-screen view, tmux can't scroll it, and the options are Kiro's own scroll keys or a request to the Kiro team.
- Keep `set -g mouse on` and the current mouse drag-to-copy bindings unchanged.
- Tests in a private tmux server: the keys scroll back through pane output, and the mouse bindings are still in place.

Already there today: `Ctrl-h` / `Ctrl-j` / `Ctrl-k` / `Ctrl-l` move between tmux panes and nvim splits without the mouse, including to and from Kiro. Inside nvim, `Ctrl-d` / `Ctrl-u`, `Ctrl-f` / `Ctrl-b`, `{` / `}`, `gg` / `G`, and `zz` scroll and jump faster than line by line.
