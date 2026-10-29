#!/usr/bin/env bash
# Links the v2 setup into $HOME. Safe to re-run.
#   ~/.config/nvim  -> v2/nvim
#   ~/.tmux.conf    -> v2/tmux/.tmux.conf
#   ~/.zshrc        gets one `source` line for bin/nv.zsh (appended once)
#   ~/Library/Fonts gets JetBrainsMono Nerd Font Mono if missing
#
# Anything replaced is moved to ~/.v2-backup-<timestamp>/, and a restore.sh is
# written there that puts the previous files/links back.
set -euo pipefail

V2="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP="$HOME/.v2-backup-$(date +%Y%m%d%H%M%S)"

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
link "$V2/nvim" "$HOME/.config/nvim"
link "$V2/tmux/.tmux.conf" "$HOME/.tmux.conf"

echo "Shell helper"
MARKER="# v2: nv helper (open files in this tmux session's nvim)"
if [ -f "$V2/bin/nv.zsh" ]; then
  if grep -qF "$MARKER" "$HOME/.zshrc" 2>/dev/null; then
    echo "ok   ~/.zshrc already sources bin/nv.zsh"
  else
    printf '\n%s\n[[ -f "%s/bin/nv.zsh" ]] && source "%s/bin/nv.zsh"\n' "$MARKER" "$V2" "$V2" >>"$HOME/.zshrc"
    echo "add  source line to ~/.zshrc"
  fi
  ALIAS_MARKER="# v2: \`nvim\` reuses this tmux session's nvim"
  if grep -qF "$ALIAS_MARKER" "$HOME/.zshrc" 2>/dev/null; then
    echo "ok   ~/.zshrc already has alias nvim=nv"
  else
    printf '%s (see nv above; plain nvim: `command nvim`)\nalias nvim=nv\n' "$ALIAS_MARKER" >>"$HOME/.zshrc"
    echo "add  alias nvim=nv to ~/.zshrc"
  fi
else
  echo "skip ~/.zshrc (no bin/nv.zsh yet)"
fi

echo "Fonts"
for f in "$V2"/fonts/*.ttf; do
  name="$(basename "$f")"
  if [ -f "$HOME/Library/Fonts/$name" ]; then
    echo "ok   $name"
  else
    cp "$f" "$HOME/Library/Fonts/" && echo "copy $name"
  fi
done

echo
echo "Done. On a new machine, next run: make bootstrap"
