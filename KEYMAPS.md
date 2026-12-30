# Keymaps

Leader is `Space`. Press `Space` and wait to see every group in a popup (which-key). `Space ?` opens this file in a split on the right.

Modes: `n` normal, `v` visual, `i` insert.

## General

| Keys | Mode | Action |
|---|---|---|
| `<Esc>` | n | Clear search highlight |
| `<leader>?` | n | Open keymap cheatsheet |
| `<` | v | Indent left (keep selection) |
| `>` | v | Indent right (keep selection) |

## Code

Code navigation lives under `<leader>g`. Code actions live under `<leader>c`.

| Keys | Mode | Action |
|---|---|---|
| `<leader>gd` | n | Go to definition |
| `<leader>gD` | n | Go to declaration |
| `<leader>gr` | n | Find references (usages) |
| `<leader>gi` | n | Go to implementation |
| `<leader>gt` | n | Go to type definition |
| `<leader>ca` | n v | Code action (quick fix, add word) |
| `<leader>cr` | n | Rename symbol |
| `<leader>ch` | n | Hover documentation |
| `<leader>cf` | n v | Format file (Python: fix + sort imports + format) |
| `<leader>cd` | n | Show line diagnostics |
| `]d` | n | Next diagnostic |
| `[d` | n | Previous diagnostic |

- `<leader>cf` is the only thing that formats. Saving (including autosave) never changes code.
- For Python, `<leader>cf` runs the project's ruff: safe fixes, then import sorting, then formatting, all following `pyproject.toml`.
- Spelling: on a flagged word, `<leader>ca` offers fixes and "Add to dictionary". Both add options write to the global list in `codebook/codebook.toml`.

## Completion

The completion menu opens on its own while you type, with nothing selected.

- `<Enter>`: new line, unless you picked an item with the arrows or `<C-n>`/`<C-p>`. Then it accepts that item.
- `<Tab>`: accept the picked item, or the first one if you didn't pick.
- `<Up>`/`<Down>` or `<C-n>`/`<C-p>`: move through the menu.
- `<C-e>`: close the menu. `<C-Space>`: open it.
- The docs popup shows for the item you picked.
- Markdown, plain text, commit messages, and Octo PR comments don't suggest plain words from the file. In code files, plain words show up only when the language server has nothing to suggest. There are no snippets.

## Find

The picker opens in a floating window with a preview on the right. Inside it: type to filter, `<C-j>`/`<C-k>` or arrows to move, `<Enter>` to open, `<C-v>` to open in a split on the right, `<C-s>` to open in a split below, `<Esc>` to close.

| Keys | Mode | Action |
|---|---|---|
| `<leader>ff` | n | Find files |
| `<leader>fg` | n | Search text in project |
| `<leader>fw` | n | Search word under cursor |
| `<leader>fw` | v | Search selection |
| `<leader>f/` | n | Search lines in this file |
| `<leader>fb` | n | Find open tabs (buffers) |
| `<leader>fr` | n | Recent files (this project) |
| `<leader>fp` | n | Command palette |
| `<leader>fk` | n | Search keymaps |
| `<leader>fh` | n | Search help |
| `<leader>fd` | n | Diagnostics in this file |
| `<leader>fD` | n | Diagnostics in project |
| `<leader>fs` | n | Symbols in this file |
| `<leader>fS` | n | Symbols in project |
| `<leader>fR` | n | Resume last search |

## File explorer

| Keys | Mode | Action |
|---|---|---|
| `<leader>n` | n | Toggle file explorer |
| `<leader>N` | n | Reveal current file in explorer |

The tree follows the file you're editing, shows dotfiles, and shows gitignored files dimmed. It picks up new files immediately, including ones Kiro creates.

## File explorer (inside the tree)

| Keys | Mode | Action |
|---|---|---|
| `l` | n | Open file / expand folder |
| `<cr>` | n | Open file / expand folder |
| `h` | n | Collapse folder |
| `v` | n | Open in a split on the right |
| `s` | n | Open in a split on the right |
| `S` | n | Open in a split below |
| `a` | n | New file (end with `/` for a folder) |
| `A` | n | New folder |
| `d` | n | Delete |
| `r` | n | Rename |
| `y` | n | Copy |
| `x` | n | Cut |
| `p` | n | Paste |
| `P` | n | Preview file in a float |
| `H` | n | Show / hide hidden files |
| `R` | n | Refresh |
| `?` | n | Show all tree keys |

## Tabs

Tabs are open files (buffers). Click a tab to switch to it; click its `×` to close it.

| Keys | Mode | Action |
|---|---|---|
| `<S-h>` | n | Previous tab |
| `<S-l>` | n | Next tab |
| `<leader>bb` | n | Pick a tab by letter |
| `<leader>bd` | n | Close tab (keep layout) |
| `<leader>bD` | n | Close tab, discard changes |
| `<leader>bo` | n | Close other tabs (keep pinned) |
| `<leader>bp` | n | Pin / unpin tab |
| `<leader>bh` | n | Move tab left |
| `<leader>bl` | n | Move tab right |
| `<leader>bv` | n | Move tab to a split on the right |

## Windows and panes

These move between nvim splits and tmux panes the same way.

| Keys | Mode | Action |
|---|---|---|
| `<C-h>` | n | Move to split/pane on the left |
| `<C-j>` | n | Move to split/pane below |
| `<C-k>` | n | Move to split/pane above |
| `<C-l>` | n | Move to split/pane on the right |

## Git

The gutter shows a solid green bar for added lines, a dashed blue bar for changed lines and a red mark where lines were deleted. Blame for the cursor line appears at the end of the line, like "Jane Doe, 3 days ago • Fix parser" (or "Not Committed Yet").

| Keys | Mode | Action |
|---|---|---|
| `]h` | n | Next change |
| `[h` | n | Previous change |
| `<leader>hc` | n | Changed files |
| `<leader>hd` | n | Review changes (diff view) |
| `<leader>hD` | n | Diff against a branch (like a GitHub PR) |
| `<leader>hf` | n | File history |
| `<leader>hp` | n | Preview change |
| `<leader>hr` | n | Undo change (reset hunk) |
| `<leader>hg` | n | Gutter: toggle PR changes |
| `<leader>hb` | n | Toggle inline blame |
| `<leader>hB` | n | Blame popup (full commit) |
| `<leader>ho` | n | GitHub PRs |
| `<leader>hO` | n | Review the checked-out PR |
| `<leader>hP` | n | Open a PR's diff (no checkout) |

- `]h`/`[h` move between changed blocks in the current file.
- `<leader>hg` switches the gutter to everything the checked-out branch changed since it left main (or origin/main), so `]h` and `<leader>hp` walk the whole PR in normal files. Check out the PR branch first; press again to go back to your uncommitted changes.
- In the diff view (`<leader>hd`), the left panel lists changed files and updates live while Kiro edits files. Inside the diff view:
  - `]c` / `[c`: next / previous change; `]f` / `[f`: next / previous file
  - `<leader>n`: show / hide the changed-files panel
  - `<leader>hs` / `<leader>hu`: stage / unstage the change under the cursor; `<leader>hr` discards it
  - `t`: switch side-by-side / inline; `gc`: fold unchanged code
  - `g?`: all diff-view keys; `q`: close
- `<leader>hD` fetches origin first, then suggests the default branch with three dots, like `origin/main...`. That diffs against the merge base, like GitHub, so later commits on main don't show up.
- `<leader>hP` lists the repo's open PRs (from `gh`) and opens the one you pick in the diff view. It fetches the PR into hidden refs and doesn't check anything out; `:CodeDiff pr clean --all` removes those refs.
- `:CodeDiff pr 123` opens a PR in the diff view. `:Octo pr list` / `<leader>ho` is for reading and writing GitHub review comments.
- `<leader>hO` shows the real file on the right side, so LSP and `<leader>gd` work while you comment. That side is read-only until `:set modifiable`, then autosave writes your edits to the file. On another branch, Octo asks to check out the PR: answer No to stay on your branch, and both sides show GitHub's version.

## Kiro

Write a prompt in nvim and paste it into Kiro CLI, with Kiro's chat still visible. Nothing is submitted: read it over in Kiro, then press Enter there.

| Keys | Mode | Action |
|---|---|---|
| `<leader>kp` | n | Open Kiro prompt |
| `<leader>ks` | n | Send buffer to Kiro |
| `<leader>ks` | v | Send selection to Kiro |

- Kiro is the pane in this tmux session running `kiro-cli`, preferably in the same window as nvim. With several, a picker asks which one. Focus moves to Kiro after sending.
- `<leader>kp` opens a markdown scratch buffer below. It isn't a file, so autosave never writes it. Sending it empties it; `u` brings the text back.
- If Kiro's pane is scrolled back (copy mode), sending leaves copy mode first.

## Toggles

| Keys | Mode | Action |
|---|---|---|
| `<leader>tn` | n | Toggle relative line numbers |
| `<leader>tc` | n | Toggle CSV table view |
| `<leader>ta` | n | Toggle autosave |

## Saving and reloading

- **Autosave** writes 1 second after you stop typing (also in insert mode), and right away when you switch tabs or leave nvim. It never formats; use `<leader>cf` for that.
- **Files changed outside nvim** (by Kiro, git, the shell) reload on their own within about a second, even if nvim isn't focused. No prompt.
- If a file changes on disk while you have unsaved edits, the disk version wins and your edits stay in undo history: press `u` to get them back.

## Opening files: `nv`

`nv` works like `nvim`, but keeps one nvim per git checkout. `nvim` is an alias for `nv`, so `nvim .` behaves the same way:

- `nv` or `nv .` starts nvim the first time. Later calls jump to the pane where it's running, even in another tmux session (the terminal switches there).
- Run from a pane you aren't looking at (another pane or window, or a session no terminal shows, like the pane `dev-tmux` types `nv` into), `nv` still opens the files but doesn't move you. It prints which tmux session has that nvim.
- `nv path/to/file` opens the file in that nvim and jumps to its pane. The checkout is the folder you run `nv` in, not the file's.
- Each git worktree is its own checkout, so it gets its own nvim.
- Outside a git repo, there's one nvim per tmux session. Outside tmux, `nv` is plain `nvim`.
- For a separate, independent nvim, run `command nvim`.

## Opening a repo: `dev-tmux`

`dev-tmux` opens the usual layout for the repo you're in, in a tmux session named after the repo:

- Kiro CLI on the left half, `nv` top right, and a shell bottom right for tests, commands, and commits. Focus starts on Kiro.
- Inside tmux it switches to the session. Outside tmux it attaches. It never starts tmux inside tmux.
- When the repo's session already exists, it asks: press Enter for a new worktree (then type a task name), or `a` to go back to that session.
- `dev-tmux new <task>` skips the question, and reopens that task's worktree if it exists.
- A new worktree lives in `~/worktrees/<repo>/<task>` on branch `<task>`, in tmux session `wm-<task>`, with the same layout. Its Kiro is a fresh conversation (answer "Trust this workspace?" once), and it has its own nvim. `.env*` files are copied from the repo, and `uv sync` runs when there's a `pyproject.toml`.
- Inside a worktree, `dev-tmux` works on the main checkout: its question and `a` go to the repo's session.
- Clean up with `workmux remove <task>` (or `workmux merge <task>`). It refuses while there are uncommitted changes and asks before deleting commits that aren't merged. `workmux close <task>` and `workmux open -c <task>` pause and resume a worktree's session (`-c` picks Kiro's conversation back up).
- Status: `Ctrl-s a` shows each worktree's Kiro as working (🤖) or done (✅), after its first prompt. Kiro has no hook for "waiting for you", so a Kiro waiting on a permission question still shows working.
- Without workmux installed, `dev-tmux` goes back to the existing session as before.
- `dev-tmux ~/Github/foo` does the same for another folder. Outside a git repo, the session is named after the folder, and running it again goes back to that session without asking. `dev-tmux new` needs a git repo.
- Session names keep letters, digits, `-` and `_`. Anything else becomes `_`, so `my.repo` becomes `my_repo`. Task names may only use letters, digits, `-` and `_`.
- Each pane is a normal shell with the command typed in, so quitting Kiro or nvim leaves a shell there. `nv file` in the bottom pane opens the file in the top-right nvim.

## tmux (prefix is Ctrl-s)

Press `Ctrl-s`, let go, then the key.

| Keys | Mode | Action |
|---|---|---|
| `\|` | prefix | Split left/right (current folder) |
| `-` | prefix | Split top/bottom (current folder) |
| `c` | prefix | New window (current folder) |
| `1`-`9` | prefix | Go to window 1-9 |
| `z` | prefix | Zoom / unzoom the current pane |
| `x` | prefix | Close the current pane |
| `[` | prefix | Copy mode (scroll and select) |
| `u` | prefix | Copy mode, scrolled up half a page |
| `C-u` | prefix | Same as `u`, with Ctrl still held |
| `r` | prefix | Reload tmux config |
| `a` | prefix | Agents dashboard (workmux): which Kiro is working or done |
| `d` | prefix | Detach (`tmux attach` to come back) |

In copy mode (`Ctrl-s u`, `Ctrl-s [`, or scroll up with the mouse):

| Keys | Mode | Action |
|---|---|---|
| `C-u` / `C-d` | copy | Half a page up / down |
| `C-b` / `C-f` | copy | A page up / down |
| `k` / `j` | copy | A line up / down |
| `g` / `G` | copy | Top / bottom of the history |
| `v` | copy | Start selecting |
| `C-v` | copy | Switch to block selection |
| `y` | copy | Copy to the macOS clipboard |
| `/` | copy | Search down (`?` up, `n` next) |
| `Escape` / `q` | copy | Leave copy mode |

- Mouse: dragging selects within one pane and copies when you let go. Hold `Option` while dragging to use iTerm's own selection, which can cross panes.
- Copying from Kiro's chat: use the mouse drag, or `Ctrl-s [`, then `v`, move, `y`.
- Reading back through Kiro's chat: in the Kiro pane, `Ctrl-s u` scrolls up half a page, then the keys above move like in nvim. `q` goes back to Kiro's prompt. The mouse wheel scrolls the same history.
- Kiro folds long tool output into a `lines hidden` row. Press `Ctrl-o` in Kiro to print it in full, or type `/transcript` to read the whole chat in `less`, which takes the same keys.
- In Kiro's `/fullscreen` mode, the chat isn't in tmux's history. Scroll there with `PageUp` / `PageDown`, and `Home` / `End` when the prompt is empty.

## Built-in keys worth knowing

These come with Neovim; nothing in the config defines them.

| Keys | Mode | Action |
|---|---|---|
| `K` | n | Hover documentation (same as `<leader>ch`) |
| `grn` | n | Rename symbol |
| `grr` | n | References |
| `gra` | n v | Code action |
| `gO` | n | Document symbols |
| `<C-s>` | i | Signature help |
| `<C-]>` or Ctrl+click | n | Go to definition |
| `gcc` / `gc` | n / v | Toggle comment |
| `<C-w>v` / `<C-w>s` | n | Split right / below |
| `<C-o>` / `<C-i>` | n | Jump back / forward |
| `<C-d>` / `<C-u>` | n | Scroll half a page down / up |
| `<C-f>` / `<C-b>` | n | Scroll a page down / up |
| `}` / `{` | n | Next / previous blank line |
| `gg` / `G` | n | First / last line |
| `zz` | n | Center the cursor line on screen |
