# Homebrew dependencies

Everything editor-specific (language servers, linters, formatters, tree-sitter CLI) is installed by Mason inside nvim. These are the only system packages the setup needs:

```sh
brew install neovim tmux fzf ripgrep gh node git
```

- `neovim` 0.12+: the editor
- `tmux`: terminal multiplexer
- `fzf`: fuzzy finder binary used by fzf-lua
- `ripgrep`: project-wide search (`<leader>fg`)
- `gh`: GitHub CLI, used by octo.nvim for PRs (run `gh auth login` once)
- `node`: runtime that several Mason servers need (prettier, yaml/json/bash/docker servers)
- `git`: plugin installs, gitsigns, codediff

Also needed: Xcode Command Line Tools (`xcode-select --install`), which provide the C compiler that tree-sitter parsers are built with.
