#!/usr/bin/env bash
# Links this repo's configs into $HOME. Safe to re-run.
#   ~/.config/nvim  -> nvim/
#   ~/.tmux.conf    -> tmux/.tmux.conf
#   ~/.zshrc        gets a `source` line for bin/nv.zsh and `alias nvim=nv` (appended once)
#   ~/.local/bin/dev-tmux -> bin/dev-tmux, and ~/.zshrc puts ~/.local/bin on PATH (appended once)
#   ~/Library/Fonts gets JetBrainsMono Nerd Font Mono if missing
#   Homebrew packages in deps.lock get `brew pin` (BREW=<path> replaces brew; tests use a fake)
#
# Anything replaced is moved to ~/.domingo_settings-backup-<timestamp>/, and a
# restore.sh is written there that puts the previous files/links back.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP="$HOME/.domingo_settings-backup-$(date +%Y%m%d%H%M%S)"

backup() {
  local dest="$1"
  mkdir -p "$BACKUP"
  if [ ! -f "$BACKUP/restore.sh" ]; then
    printf '#!/usr/bin/env bash\nset -euo pipefail\n' >"$BACKUP/restore.sh"
    chmod +x "$BACKUP/restore.sh"
  fi
  if [ -L "$dest" ]; then
    local target
    target="$(readlink "$dest")"
    printf 'rm -f %q && ln -s %q %q\n' "$dest" "$target" "$dest" >>"$BACKUP/restore.sh"
    rm "$dest"
  else
    mv "$dest" "$BACKUP/"
    printf 'rm -rf %q && mv %q %q\n' "$dest" "$BACKUP/$(basename "$dest")" "$dest" >>"$BACKUP/restore.sh"
  fi
  echo "  backed up $dest (restore with $BACKUP/restore.sh)"
}

link() {
  local src="$1" dest="$2"
  if [ ! -e "$src" ]; then
    echo "skip $dest (no $src yet)"
    return
  fi
  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
    echo "ok   $dest -> $src"
    return
  fi
  if [ -e "$dest" ] || [ -L "$dest" ]; then backup "$dest"; fi
  mkdir -p "$(dirname "$dest")"
  ln -s "$src" "$dest"
  echo "link $dest -> $src"
}

echo "Linking configs"
link "$REPO/nvim" "$HOME/.config/nvim"
link "$REPO/tmux/.tmux.conf" "$HOME/.tmux.conf"

echo "Shell helper"
MARKER="# domingo_settings: nv helper (open files in this tmux session's nvim)"
if [ -f "$REPO/bin/nv.zsh" ]; then
  if grep -qF "$MARKER" "$HOME/.zshrc" 2>/dev/null; then
    echo "ok   ~/.zshrc already sources bin/nv.zsh"
  else
    printf '\n%s\n[[ -f "%s/bin/nv.zsh" ]] && source "%s/bin/nv.zsh"\n' "$MARKER" "$REPO" "$REPO" >>"$HOME/.zshrc"
    echo "add  source line to ~/.zshrc"
  fi
  ALIAS_MARKER="# domingo_settings: \`nvim\` reuses this tmux session's nvim"
  if grep -qF "$ALIAS_MARKER" "$HOME/.zshrc" 2>/dev/null; then
    echo "ok   ~/.zshrc already has alias nvim=nv"
  else
    printf '%s (see nv above; plain nvim: `command nvim`)\nalias nvim=nv\n' "$ALIAS_MARKER" >>"$HOME/.zshrc"
    echo "add  alias nvim=nv to ~/.zshrc"
  fi
else
  echo "skip ~/.zshrc (no bin/nv.zsh yet)"
fi

echo "Commands"
link "$REPO/bin/dev-tmux" "$HOME/.local/bin/dev-tmux"
PATH_MARKER="# domingo_settings: commands in ~/.local/bin (dev-tmux)"
if grep -qF "$PATH_MARKER" "$HOME/.zshrc" 2>/dev/null; then
  echo "ok   ~/.zshrc already puts ~/.local/bin on PATH"
else
  printf '\n%s\n[[ ":$PATH:" == *":$HOME/.local/bin:"* ]] || export PATH="$HOME/.local/bin:$PATH"\n' "$PATH_MARKER" >>"$HOME/.zshrc"
  echo "add  ~/.local/bin to PATH in ~/.zshrc"
fi

echo "Fonts"
mkdir -p "$HOME/Library/Fonts"
for f in "$REPO"/fonts/*.ttf; do
  name="$(basename "$f")"
  if [ -f "$HOME/Library/Fonts/$name" ]; then
    echo "ok   $name"
  else
    cp "$f" "$HOME/Library/Fonts/" && echo "copy $name"
  fi
done

echo "Homebrew pins (deps.lock)"
BREW="${BREW:-brew}"
if ! command -v "$BREW" >/dev/null 2>&1; then
  echo "skip Homebrew pins (no brew on PATH)"
else
  pinned="$("$BREW" list --pinned)"
  while read -r kind name version _; do
    [ "$kind" = brew ] || continue
    installed="$("$BREW" list --versions "$name" 2>/dev/null || true)"
    installed="${installed#"$name" }"
    if [ -z "$installed" ]; then
      echo "skip $name (not installed: brew install $name)"
      continue
    fi
    if grep -qxF "$name" <<<"$pinned"; then
      echo "ok   $name $installed pinned"
    else
      "$BREW" pin "$name"
      echo "pin  $name $installed"
    fi
    if [ "$installed" != "$version" ]; then
      echo "warn $name is $installed, deps.lock says $version (see Updating dependencies in TESTING.md)"
    fi
  done <"$REPO/deps.lock"
fi

echo
echo "Done. On a new machine, next run: make bootstrap"
