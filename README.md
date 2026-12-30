# domingo_settings

Neovim, tmux, and iTerm setup for working next to Kiro CLI on macOS. Python first, with Terraform, YAML, JSON, TOML, Markdown, CSV, Dockerfile, and bash support.

- [KEYMAPS.md](KEYMAPS.md): every key (`Space ?` opens it inside nvim)
- [DEPENDENCIES.md](DEPENDENCIES.md): the Homebrew packages needed and how every version is pinned
- [TESTING.md](TESTING.md): the test suite and the manual checklist
- [AGENTS.md](AGENTS.md): repo layout and the rules for changing it
- [IDEAS.md](IDEAS.md): things that might come later

## Setup

```sh
git clone https://github.com/domingocontreras-IBM/domingo_settings ~/Github/domingo_settings
cd ~/Github/domingo_settings
brew install neovim tmux fzf ripgrep gh node
./install.sh        # links ~/.config/nvim, ~/.tmux.conf, workmux and Kiro agent configs, and ~/.local/bin/{dev-tmux,nv,workmux}, adds alias nvim=nv to ~/.zshrc, installs fonts, pins the Homebrew packages
make bootstrap      # plugins, Mason tools, treesitter parsers, and diff library at their locked versions
make test
```

Then:

- In iTerm, go to Settings → Profiles → Colors → Color Presets, import `iterm/Breadog.itermcolors`, and select it.
- Set the iTerm font to JetBrainsMono Nerd Font Mono.

`install.sh` moves anything it replaces to `~/.domingo_settings-backup-<timestamp>/` and writes a `restore.sh` there that puts it back.

## `nv`

`nv` is a small zsh script (`bin/nv`, linked into `~/.local/bin`) that keeps one nvim per git checkout. The first `nv` starts nvim. After that, `nv file.py` opens the file in that same nvim, and from the pane you're working in it also jumps there, even into another tmux session. This means two nvims never autosave over each other's edits, and git worktrees each get their own. `nvim` is an alias for `nv`. Outside tmux, `nv` is plain nvim, and `command nvim` always starts a separate one. See [KEYMAPS.md](KEYMAPS.md#opening-files-nv).

## `dev-tmux`

`dev-tmux` (`bin/dev-tmux`, linked into `~/.local/bin` by `install.sh`) opens the usual layout for the repo you're in: Kiro CLI on the left half, `nv` top right, and a shell bottom right. The tmux session is named after the repo. Running it again in the same repo, from inside or outside tmux, asks whether to open a new worktree (its own branch, tmux session, Kiro conversation, and nvim, made by [workmux](https://github.com/raine/workmux)) or go back to the session. `dev-tmux new <task>` skips the question, and `Ctrl-s a` shows which worktree's Kiro is working or done. `dev-tmux ~/Github/foo` does the same for another folder. See [KEYMAPS.md](KEYMAPS.md#opening-a-repo-dev-tmux).
