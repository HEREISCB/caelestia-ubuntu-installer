# caelestia-ubuntu-installer

One-command installer for the [Caelestia](https://github.com/caelestia-dots/caelestia) Hyprland desktop on Ubuntu 26.04 LTS.

## Quick start

On a fresh Ubuntu 26.04 install (VirtualBox or bare metal):

```bash
curl -fsSL https://raw.githubusercontent.com/HEREISCB/caelestia-ubuntu-installer/main/install.sh | bash
```

After it finishes: reboot, choose **Hyprland** at the display manager login screen.

## What it does

Eleven phases, each idempotent (safe to re-run):

1. **preflight** — verifies Ubuntu 26.04 LTS, x86_64, ≥10 GB free, sudo, internet
2. **apt_base** — installs build tools + library deps via apt
3. **hyprland** — apt → PPA fallback → abort with manual-install pointer
4. **quickshell** — builds Quickshell from source to `/usr/local`
5. **cava** — apt if available, else source build
6. **fonts** — Material Symbols + CaskaydiaCove Nerd Font to `~/.local/share/fonts`
7. **caelestia_cli** — `pipx install` from upstream
8. **app2unit** — fetch script to `~/.local/bin`
9. **caelestia_dots** — clones the meta repo, symlinks configs to `~/.config/`
10. **verify** — sanity-checks every install
11. **done_banner** — prints next steps

## Flags

| Flag | Effect |
|---|---|
| `--yes` | skip pre-install confirmation |
| `--skip-optional` | skip cosmetic configs (foot, btop, fish) |
| `--verbose` | show full subcommand output |
| `--force` | ignore phase sentinels, re-run everything |

## Tested on

| Ubuntu | Status |
|---|---|
| 26.04 LTS | (pending VirtualBox test) |

## Caveats

- VirtualBox guest must have **3D acceleration enabled** and **≥6 GB RAM, ≥2 vCPUs** — Quickshell compile is RAM-hungry.
- Cosmetic theming (Spicetify, Discord theme) is intentionally not installed by default — those are Arch-tested.
- If `hyprland` apt + PPA both fail, see **Manual Hyprland install** below.

## Manual Hyprland install

If phase 3 (`hyprland`) aborts because neither apt nor the cppiber PPA has a 26.04 build:

1. Follow upstream Hyprland source-build instructions: <https://wiki.hypr.land/Getting-Started/Installation/>
2. Once `Hyprland --version` works, run `bash install.sh --force` to resume from `quickshell` onward.

## License

MIT — see [LICENSE](LICENSE).
