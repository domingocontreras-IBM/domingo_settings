# Homebrew dependencies

Everything editor-specific (language servers, linters, formatters, tree-sitter CLI) is installed by Mason inside nvim. These are the only system packages the setup needs:

```sh
brew install neovim tmux fzf ripgrep gh node git
```

- `neovim` 0.12+: the editor
- `tmux`: terminal multiplexer
- `fzf`: fuzzy finder binary used by fzf-lua
- `ripgrep`: project-wide search (`<leader>fg`)
- `gh`: GitHub CLI, used by octo.nvim and `<leader>hP` for PRs (run `gh auth login` once)
- `node`: runtime that several Mason servers need (prettier, yaml/json/bash/docker servers)
- `git`: plugin installs, gitsigns, codediff

Optional:

- `terraform` (`brew install hashicorp/tap/terraform`): `<leader>cf` on `.tf` files runs `terraform fmt`. Already installed on this machine.

Also needed: Xcode Command Line Tools (`xcode-select --install`), which provide the C compiler that tree-sitter parsers are built with. The test suite also uses it to build its fake `kiro-cli`.

## Machine-specific note

`~/.pip/pip.conf` on this machine sets `use-deprecated = legacy-certs`, which older pip versions reject. Mason's basedpyright install uses an older pip, so the config ignores `pip.conf` while Mason installs run (`nvim/lua/config/mason_pip.lua`). Nothing outside Mason is affected.
