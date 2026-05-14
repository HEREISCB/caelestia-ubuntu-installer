# Caelestia Ubuntu Installer — Design

**Date:** 2026-05-14
**Author:** Ashwin Chordiya (HEREISCB)
**Repo (planned):** `HEREISCB/caelestia-ubuntu-installer` (public)

## Goal

Produce a single bash installer that takes a fresh Ubuntu 26.04 LTS install (tested in VirtualBox) to a working Caelestia desktop in one command. The user logs out, picks the Hyprland session at the display manager, and the Caelestia shell autostarts.

Caelestia is an Arch-first Hyprland desktop. The upstream project ships an `install.fish` that assumes pacman/AUR (yay or paru) and that all binary dependencies already exist. We replicate the symlink logic for Ubuntu and replace the AUR step with apt + source builds.

## Non-goals

- Supporting Ubuntu versions other than 26.04 LTS. Older Ubuntu has too-old Qt6.
- Supporting non-x86_64 architectures.
- An uninstall flag. Target is VirtualBox — users snapshot before running.
- Reproducing every optional dotfile (Spotify/Spicetify, Discord, VSCodium themes). Cosmetic extras are gated behind a flag.
- Building Hyprland from source unconditionally. Only fallback if apt and PPA both fail.

## User flow

```
Fresh Ubuntu 26.04 VM (with VirtualBox guest additions)
  → curl -fsSL https://raw.githubusercontent.com/HEREISCB/caelestia-ubuntu-installer/main/install.sh | bash
  → confirmation prompt (skippable with --yes)
  → ~10-25 min of install/build (progress per phase)
  → "DONE. Reboot, choose Hyprland session at login."
  → reboot → SDDM/GDM → Hyprland session → Caelestia shell appears
```

## Architecture

Single bash script, `install.sh`, organized as named phase functions. Each phase:

1. Is idempotent — re-running picks up after a failure.
2. Writes a sentinel to `~/.cache/caelestia-installer/<phase>.done` on success.
3. Skips itself if its sentinel exists (unless `--force` passed).
4. Logs to `~/caelestia-install.log` (tee'd from stdout/stderr).

A top-level `trap ... ERR` prints which phase failed and the last 20 log lines.

### Phases (in execution order)

| # | Phase | What it does |
|---|---|---|
| 1 | `preflight` | Assert Ubuntu 26.04, x86_64, ≥10 GB free in `$HOME`, sudo available, internet reachable. Refuse otherwise. |
| 2 | `apt_base` | One `apt-get install` for all apt-available deps: build tools, libraries, runtimes, fish, network-manager, pipewire, etc. |
| 3 | `hyprland` | Try `apt-get install hyprland`; on failure, add `ppa:cppiber/hyprland` and retry; on second failure, abort with a clear error linking the README's "Manual Hyprland install" section (which points to upstream Hyprland source-build docs at `wiki.hypr.land`). Automatic source build is out of scope for v1 — too many failure modes for a one-click. |
| 4 | `quickshell` | `git clone https://github.com/quickshell-mirror/quickshell ~/.local/src/quickshell`, cmake/ninja build, `sudo ninja install` to `/usr/local`. |
| 5 | `cava` | `apt-get install libcava` if available; else clone karlstav/cava and build. |
| 6 | `fonts` | Download Material Symbols (Google Fonts) and CaskaydiaCove Nerd Font (release tarball) to `~/.local/share/fonts`. Run `fc-cache -f`. |
| 7 | `caelestia_cli` | `pipx install git+https://github.com/caelestia-dots/cli`. Install `pipx` first if absent. |
| 8 | `app2unit` | Fetch app2unit script to `~/.local/bin/app2unit`, chmod +x. |
| 9 | `caelestia_dots` | Clone `caelestia-dots/caelestia` to `~/.local/share/caelestia` (recursive — submodules are the shell, hyprland, fish, etc. configs). Symlink each subdirectory's contents into `~/.config/` matching upstream `install.fish` behavior. Back up any pre-existing config to `~/.config-backup-<timestamp>/`. |
| 10 | `verify` | `quickshell --version` exits 0; `/usr/share/wayland-sessions/hyprland.desktop` (or `Hyprland.desktop`) exists; `fc-list | grep -i 'material symbols'` finds the font; `~/.config/quickshell/caelestia` exists and is a symlink. |
| 11 | `done_banner` | Print clear next steps: reboot, choose Hyprland at display manager. |

### Flags

| Flag | Effect |
|---|---|
| `--yes` | Skip the single pre-install confirmation prompt. |
| `--skip-optional` | Don't symlink cosmetic configs (foot theme, btop, fish prompt). Just shell + hyprland + fonts. |
| `--verbose` | Show full subcommand output instead of per-phase banners. |
| `--force` | Ignore phase-completion sentinels; re-run every phase. |

### Repo layout

```
caelestia-ubuntu-installer/
├── install.sh        # the script (~400-600 lines bash)
├── README.md         # the one-liner, what it does, caveats, tested-on matrix
├── LICENSE           # MIT
└── .gitignore        # *.log, .cache/
```

## Error handling

- `set -euo pipefail` at top
- `IFS=$'\n\t'` to avoid word-splitting bugs
- Each phase is a function; the dispatcher calls them in order, checks return code, halts on non-zero
- `trap` on `ERR` prints: phase name, exit code, log path, last 20 lines of log
- Network operations (`curl`, `git clone`, `apt-get update`) retried up to 3 times with backoff
- `sudo -v` called at the start of `apt_base` to cache credentials; re-cached before each sudo-using phase

## Testing strategy

**This is a VM-only test path.** No CI in v1 — too expensive to spin up Ubuntu VMs in GitHub Actions for a personal tool.

Manual test matrix:
1. Fresh Ubuntu 26.04 desktop install in VirtualBox (≥6 GB RAM, ≥25 GB disk, 3D accel on, ≥2 vCPUs — Quickshell compile is RAM-hungry).
2. Run `install.sh`, time it, capture any errors.
3. Reboot, select Hyprland session.
4. Smoke-check: shell appears, launcher (Super) opens, notification center toggles, brightness/volume keys work.
5. Re-run the script on a successful install — must be a no-op (all phases skip via sentinels).
6. Re-run after `rm -rf ~/.cache/caelestia-installer` — must complete cleanly (idempotent symlink/install).

## Open risks

- **Ubuntu 26.04's Qt6 version** vs Quickshell's requirements. 26.04 should ship Qt 6.6+ which is enough, but unverified until tested.
- **cppiber PPA availability for 26.04.** If the PPA doesn't have a 26.04 build yet, fall back to abort-with-message (per phase 3) — user will need to wait or use a Hyprland source-build script we may add later.
- **caelestia-cli's Python deps** may have versions pinned to an Arch-current Python. `pipx` isolates this, but installation could still fail.
- **upstream Caelestia config breakage.** We pin to `caelestia-dots/caelestia@main` initially; if upstream churns, we may need to pin to a tag/commit. Document the pin in README so users can override.

## Publication

After local development:
1. `gh repo create HEREISCB/caelestia-ubuntu-installer --public --source=. --remote=origin --description="One-command installer for Caelestia Hyprland shell on Ubuntu 26.04"`
2. Push `main`
3. Verify the raw URL works: `curl -fsSL https://raw.githubusercontent.com/HEREISCB/caelestia-ubuntu-installer/main/install.sh | head`
