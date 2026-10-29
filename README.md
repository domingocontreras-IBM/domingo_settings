# v2: terminal dev setup

Neovim + tmux + iTerm, built around working next to Kiro CLI. Python first, with Terraform, YAML, JSON, TOML, Markdown, CSV, Dockerfile and bash support.

- `KEYMAPS.md`: every key, open it in nvim with `Space ?`
- `TESTING.md`: the test suite (`make test`) and the manual checklist
- `DEPENDENCIES.md`: the few Homebrew packages needed (everything else comes from Mason)

## Layout

```
nvim/              Neovim config (~/.config/nvim links here)
  init.lua
  lua/config/      options, keymaps, autocmds, LSP, git, autosave/reload, statusline, tabs
  lua/plugins/     one file per area (lazy.nvim specs)
  lua/theme/       Breadog colorscheme and palette
  after/ftplugin/  2-space file types
  lazy-lock.json   exact plugin versions
tmux/.tmux.conf    tmux config (~/.tmux.conf links here)
bin/nv.zsh         `nv`: one nvim per tmux session (sourced from ~/.zshrc)
codebook/          global spelling dictionary
iterm/             Breadog color preset (source of the palette)
fonts/             JetBrainsMono Nerd Font Mono
tests/             mini.test suite
```

## Setup on a new machine

```sh
brew install neovim tmux fzf ripgrep gh node git
git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
./install.sh        # links ~/.config/nvim and ~/.tmux.conf, adds `nv` and `alias nvim=nv` to ~/.zshrc, installs fonts
make bootstrap      # plugins at lockfile versions, Mason tools, treesitter parsers, diff library
make test
```

Then, in iTerm: Profiles → Colors → Color Presets → Import `iterm/Breadog.itermcolors` and select it, and set the font to JetBrainsMono Nerd Font Mono. In tmux, press `Ctrl-s I` once to install tmux plugins.

## Rolling back

`install.sh` moves anything it replaces to `~/.v2-backup-<timestamp>/` and writes a `restore.sh` there. Run it to put the previous `~/.tmux.conf` back. To stop using the nvim config, remove the `~/.config/nvim` link. To stop using `nv`, delete the four `v2:` lines at the bottom of `~/.zshrc` (the `source` line and `alias nvim=nv`).
