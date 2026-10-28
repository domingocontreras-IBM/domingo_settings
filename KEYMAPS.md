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

## Toggles

| Keys | Mode | Action |
|---|---|---|
| `<leader>tn` | n | Toggle relative line numbers |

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
