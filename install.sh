#!/usr/bin/env bash
# Links this repo's configs into $HOME. Safe to re-run.
#   ~/.config/nvim  -> nvim/
#   ~/.tmux.conf    -> tmux/.tmux.conf
#   ~/.config/workmux/config.yaml -> workmux/config.yaml
#   ~/.kiro/agents/workmux.json   -> kiro/agents/workmux.json (a new agent; the default agent is untouched)
#   ~/.zshrc        gets alias nvim=nv (appended once)
#   ~/.local/bin/dev-tmux -> bin/dev-tmux, ~/.local/bin/nv -> bin/nv, and ~/.zshrc puts ~/.local/bin on PATH (appended once)
#   ~/Library/Fonts gets JetBrainsMono Nerd Font Mono if missing
#   Homebrew packages in deps.lock get `brew pin` (BREW=<path> replaces brew; tests use a fake)
#   deps.lock `bin` lines are downloaded, sha256-checked, kept in
#   ~/.local/share/domingo_settings/bin/<name>-<version>/, and linked into ~/.local/bin
#   (DEPS_LOCK=<path> replaces deps.lock; tests use a fixture)
#
# Anything replaced is moved to ~/.domingo_settings-backup-<timestamp>/, and a
# restore.sh is written there that puts the previous files/links back.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPS_LOCK="${DEPS_LOCK:-$REPO/deps.lock}"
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
link "$REPO/workmux/config.yaml" "$HOME/.config/workmux/config.yaml"
link "$REPO/kiro/agents/workmux.json" "$HOME/.kiro/agents/workmux.json"

echo "Shell alias"
ALIAS_MARKER="# domingo_settings: \`nvim\` reuses this tmux session's nvim"
if grep -qF "$ALIAS_MARKER" "$HOME/.zshrc" 2>/dev/null; then
  echo "ok   ~/.zshrc already has alias nvim=nv"
else
  printf '\n%s (nv is ~/.local/bin/nv; plain nvim: `command nvim`)\nalias nvim=nv\n' "$ALIAS_MARKER" >>"$HOME/.zshrc"
  echo "add  alias nvim=nv to ~/.zshrc"
fi

echo "Commands"
link "$REPO/bin/dev-tmux" "$HOME/.local/bin/dev-tmux"
link "$REPO/bin/nv" "$HOME/.local/bin/nv"
PATH_MARKER="# domingo_settings: commands in ~/.local/bin"
if grep -qF "$PATH_MARKER" "$HOME/.zshrc" 2>/dev/null; then
  echo "ok   ~/.zshrc already puts ~/.local/bin on PATH"
else
  printf '\n%s (dev-tmux, nv)\n[[ ":$PATH:" == *":$HOME/.local/bin:"* ]] || export PATH="$HOME/.local/bin:$PATH"\n' "$PATH_MARKER" >>"$HOME/.zshrc"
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
  done <"$DEPS_LOCK"
fi

echo "Release binaries (deps.lock)"
while read -r kind name version url sha _; do
  [ "$kind" = bin ] || continue
  dir="$HOME/.local/share/domingo_settings/bin/$name-$version"
  if [ -x "$dir/$name" ]; then
    echo "ok   $name $version"
  else
    rm -rf "$dir"
    tmp="$(mktemp -d)"
    if ! curl -fsSL -o "$tmp/archive" "$url" </dev/null; then
      echo "fail $name: couldn't download $url. Nothing was installed." >&2
      rm -rf "$tmp"
      exit 1
    fi
    actual="$(shasum -a 256 "$tmp/archive" | cut -d ' ' -f 1)"
    if [ "$actual" != "$sha" ]; then
      echo "fail $name: $url has sha256 $actual, deps.lock says $sha. Nothing was installed." >&2
      rm -rf "$tmp"
      exit 1
    fi
    mkdir -p "$tmp/x"
    tar -xzf "$tmp/archive" -C "$tmp/x"
    if [ ! -f "$tmp/x/$name" ]; then
      echo "fail $name: $url has no $name at the top level. Nothing was installed." >&2
      rm -rf "$tmp"
      exit 1
    fi
    chmod +x "$tmp/x/$name"
    mkdir -p "$(dirname "$dir")"
    mv "$tmp/x" "$dir"
    rm -rf "$tmp"
    echo "get  $name $version"
  fi
  link "$dir/$name" "$HOME/.local/bin/$name"
done <"$DEPS_LOCK"

echo
echo "Done. On a new machine, next run: make bootstrap"
