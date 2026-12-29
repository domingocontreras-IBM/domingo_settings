# Dependencies

Everything editor-specific (language servers, linters, formatters, tree-sitter CLI) is installed by Mason inside nvim. These are the only system packages the setup needs:

```sh
brew install neovim tmux fzf ripgrep gh node
```

- `neovim` 0.12+: the editor
- `tmux`: terminal multiplexer
- `fzf`: fuzzy finder binary used by fzf-lua
- `ripgrep`: project-wide search (`<leader>fg`)
- `gh`: GitHub CLI, used by octo.nvim and `<leader>hP` for PRs (run `gh auth login` once)
- `node`: runtime that several Mason servers need (prettier, yaml/json/bash/docker servers)

Optional:

- `terraform` (`brew install hashicorp/tap/terraform`): `<leader>cf` on `.tf` files runs `terraform fmt`. Already installed on this machine. Not pinned: it's optional, and work repos choose its version.
- `uv`: workmux runs `uv sync` in new worktrees of Python projects. Not pinned: work repos choose it.

Also needed: Xcode Command Line Tools (`xcode-select --install`), which provide git and the C compiler that tree-sitter parsers are built with. The test suite also uses the compiler to build its fake `kiro-cli`. git is Apple's (`/usr/bin/git`), and Apple updates it, so it isn't pinned.

## Release binaries

[workmux](https://github.com/raine/workmux) (MIT) gives each task its own git worktree and tmux session, and `dev-tmux` uses it. It isn't installed with Homebrew. `install.sh` downloads the exact release asset named in `deps.lock`, checks its sha256, keeps it in `~/.local/share/domingo_settings/bin/workmux-<version>/`, and links `~/.local/bin/workmux`. Don't use `workmux update`: the drift test catches it.

## Pinned versions

| What | Lock | Held by | Checked by |
|---|---|---|---|
| Homebrew packages | `deps.lock` | `brew pin`, run by `install.sh` | `test_dependencies.lua` |
| Release binaries (workmux) | `deps.lock` `bin` lines | `install.sh` (sha256-checked, versioned folder) | `test_dependencies.lua` |
| nvim plugins | `nvim/lazy-lock.json` | `make bootstrap` (`:Lazy restore`) | `test_plugins.lua` |
| Mason tools and the Mason registry | `nvim/mason-lock.json` | mason-tool-installer at startup, and `make bootstrap` | `test_plugins.lua` |
| Treesitter parsers | the nvim-treesitter commit | `make bootstrap` | `test_plugins.lua` |
| codediff's diff library and file watcher | the codediff.nvim commit | `make bootstrap` | `test_plugins.lua` (library) |
| vim-tmux-navigator's tmux half | `nvim/lazy-lock.json` | `tmux/.tmux.conf` runs nvim's copy of the plugin | `test_tmux.lua` |
| CI | commit SHA, image, and versions in `.github/workflows/lint.yml` | the workflow file | `test_dependencies.lua` |
| Test runner (mini.nvim) | `MINI_TAG` in the `Makefile` | the `Makefile` | |

Homebrew only installs the newest version of a formula, so its pin is "record, hold, detect": `deps.lock` records the version, `brew pin` stops `brew upgrade` from moving it, and `test_dependencies.lua` fails if it changes anyway. After an upgrade there's no going back. On a new machine `brew install` gets whatever is newest, and `make lock` records it.

A pin has costs. Installing or upgrading a formula that depends on a pinned, outdated one fails with "You must `brew unpin …`" (Homebrew issue #20887 reports the same for formulae that don't depend on it). A pinned formula's own libraries (for example neovim's libuv and luajit) still upgrade, and `make test` is what catches a break.

Not pinned:

- git and terraform (see above).
- The npm and pip dependencies of each Mason tool, which resolve when the tool is installed.
- The CI runner's weekly image patches, and the zsh it installs with apt (used only for `zsh -n`).
- codediff's downloads have no checksum. Their versions follow the plugin commit.

To update anything, follow "Updating dependencies" in [TESTING.md](TESTING.md#updating-dependencies).

## Machine-specific note

`~/.pip/pip.conf` on this machine sets `use-deprecated = legacy-certs`, which older pip versions reject. Mason's basedpyright install uses an older pip, so the config ignores `pip.conf` while Mason installs run (`nvim/lua/config/mason_pip.lua`). Nothing outside Mason is affected.
