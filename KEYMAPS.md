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

## Git

The gutter shows a solid green bar for added lines, a dashed blue bar for changed lines and a red mark where lines were deleted. Blame for the cursor line appears at the end of the line, like "Jane Doe, 3 days ago • Fix parser" (or "Not Committed Yet").

| Keys | Mode | Action |
|---|---|---|
| `]h` | n | Next change |
| `[h` | n | Previous change |
| `<leader>hc` | n | Changed files |
| `<leader>hd` | n | Review changes (diff view) |
| `<leader>hD` | n | Diff against a branch or commit |
| `<leader>hf` | n | File history |
| `<leader>hp` | n | Preview change |
| `<leader>hr` | n | Undo change (reset hunk) |
| `<leader>hb` | n | Toggle inline blame |
| `<leader>hB` | n | Blame popup (full commit) |
| `<leader>ho` | n | GitHub PRs |
| `<leader>hO` | n | Review the checked-out PR |

- `]h`/`[h` move between changed blocks in the current file.
- In the diff view (`<leader>hd`), the left panel lists changed files and updates live while Kiro edits files. Inside the diff view:
  - `]c` / `[c`: next / previous change; `]f` / `[f`: next / previous file
  - `<leader>n`: show / hide the changed-files panel
  - `<leader>hs` / `<leader>hu`: stage / unstage the change under the cursor; `<leader>hr` discards it
  - `t`: switch side-by-side / inline; `gc`: fold unchanged code
  - `g?`: all diff-view keys; `q`: close
- `:CodeDiff pr 123` opens a PR in the diff view. `:Octo pr list` / `<leader>ho` is for reading and writing GitHub review comments.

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

`nv` works like `nvim`, but keeps one nvim per tmux session:

- `nv` or `nv .` starts nvim the first time. Later calls jump to the pane where it's running.
- `nv path/to/file` opens the file in that nvim and jumps to its pane, from any pane or window in the session.
- Outside tmux, `nv` is plain `nvim`.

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
