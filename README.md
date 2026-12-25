# domingo_settings

Neovim, tmux, and iTerm setup for working next to Kiro CLI on macOS. Python first, with Terraform, YAML, JSON, TOML, Markdown, CSV, Dockerfile, and bash support.

- [KEYMAPS.md](KEYMAPS.md): every key (`Space ?` opens it inside nvim)
- [DEPENDENCIES.md](DEPENDENCIES.md): the Homebrew packages needed (everything else comes from Mason)
- [TESTING.md](TESTING.md): the test suite and the manual checklist
- [AGENTS.md](AGENTS.md): repo layout and the rules for changing it
- [IDEAS.md](IDEAS.md): things that might come later

## Setup

```sh
git clone https://github.com/domingocontreras-IBM/domingo_settings ~/Github/domingo_settings
cd ~/Github/domingo_settings
brew install neovim tmux fzf ripgrep gh node git
git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
./install.sh        # links ~/.config/nvim, ~/.tmux.conf and ~/.local/bin/dev-tmux, adds nv to ~/.zshrc, installs fonts
make bootstrap      # plugins at lockfile versions, Mason tools, treesitter parsers, diff library
make test
```

Then:

- In iTerm, go to Settings → Profiles → Colors → Color Presets, import `iterm/Breadog.itermcolors`, and select it.
- Set the iTerm font to JetBrainsMono Nerd Font Mono.
- In tmux, press `Ctrl-s I` once to install the tmux plugins.

`install.sh` moves anything it replaces to `~/.domingo_settings-backup-<timestamp>/` and writes a `restore.sh` there that puts it back.

## `nv`

`nv` is a small zsh function (`bin/nv.zsh`) that keeps one nvim per tmux session. The first `nv` starts nvim. After that, `nv file.py` from any pane opens the file in that same nvim and jumps to its pane. This means two nvims never autosave over each other's edits. `nvim` is an alias for `nv`. Outside tmux, `nv` is plain nvim, and `command nvim` always starts a separate one. See [KEYMAPS.md](KEYMAPS.md#opening-files-nv).

## `dev-tmux`

`dev-tmux` (`bin/dev-tmux`, linked into `~/.local/bin` by `install.sh`) opens the usual layout for the repo you're in: Kiro CLI on the left half, `nv` top right, and a shell bottom right. The tmux session is named after the repo, so running it again, from inside or outside tmux, goes back to the same session. `dev-tmux ~/Github/foo` does the same for another folder. See [KEYMAPS.md](KEYMAPS.md#opening-a-repo-dev-tmux).
