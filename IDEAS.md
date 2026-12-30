# Ideas

Possible future work. Nothing here is built yet. Each idea has a short pitch and what it would take.

## Kiro "waiting" status in workmux

**Pitch:** The dashboard shows each worktree's Kiro as working or done, but not when it waits for a permission answer, because kiro-cli 2.37 has no hook for that. Kiro CLI 3.4 adds a `PermissionRequest` hook.

**What it would take:** after upgrading kiro-cli, add a `PermissionRequest` hook to `kiro/agents/workmux.json` that runs `workmux set-window-status waiting`, and a `postToolUse` hook that sets `working` again.

## Move the iTerm preferences into this repo

**Pitch:** iTerm loads its preferences from `~/Github/domingo_settings_old/iterm2`, the old settings repo. Keeping them here would leave one source of truth for the terminal setup.

**What it would take:** review `com.googlecode.iterm2.plist` for anything private (hostnames, profiles, paths) before committing it, then point iTerm's "Load settings from a custom folder" at `iterm/`.
