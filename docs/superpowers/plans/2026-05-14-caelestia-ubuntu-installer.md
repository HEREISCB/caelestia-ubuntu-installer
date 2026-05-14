# Caelestia Ubuntu Installer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a single bash installer (`install.sh`) that takes fresh Ubuntu 26.04 LTS to a working Caelestia Hyprland desktop in one command, then publish it as `HEREISCB/caelestia-ubuntu-installer` on GitHub.

**Architecture:** One `install.sh` organized as named phase functions. Each phase is idempotent via sentinel files in `~/.cache/caelestia-installer/`. A top-level dispatcher runs phases in order, logs everything to `~/caelestia-install.log`, and prints a clear error with phase name + log excerpt on failure. Repo also contains README, LICENSE (MIT), `.gitignore`.

**Tech Stack:** Bash 5 (strict mode), shellcheck for static analysis, `bash -n` for syntax check, `gh` CLI for publication. Target environment: Ubuntu 26.04 LTS in VirtualBox.

**Spec:** [docs/superpowers/specs/2026-05-14-caelestia-ubuntu-installer-design.md](../specs/2026-05-14-caelestia-ubuntu-installer-design.md)

**Verification approach for bash on Windows dev:**
- `bash -n install.sh` — syntax check (always available)
- `shellcheck.exe install.sh` — lint (installed via `pip install shellcheck-py`, binary at `~/AppData/Local/Programs/Python/Python312/Scripts/shellcheck.exe`)
- Phase functions cannot be unit-tested on Windows (they touch apt, sudo, /usr) — the integration test is the VirtualBox VM run after the script is published
- Each task ends with a commit so the work is incrementally inspectable

**No AI attribution in commits, README, or LICENSE.** Author = Ashwin Chordiya (HEREISCB).

---

## File Structure

```
caelestia-ubuntu-installer/   (will become HEREISCB/caelestia-ubuntu-installer)
├── install.sh                # ~450-550 line bash script, single file
├── README.md                 # curl one-liner, what it does, caveats, troubleshooting
├── LICENSE                   # MIT, copyright Ashwin Chordiya 2026
├── .gitignore                # *.log, .cache/
└── docs/superpowers/         # existing spec + plan, kept in repo for reference
    ├── specs/2026-05-14-caelestia-ubuntu-installer-design.md
    └── plans/2026-05-14-caelestia-ubuntu-installer.md
```

`install.sh` internal layout (top to bottom):
1. Shebang + strict mode
2. Constants (`CACHE_DIR`, `LOG_FILE`, `CAELESTIA_HOME`)
3. Color/log helpers (`log`, `err`, `banner`)
4. Sentinel helpers (`phase_done`, `mark_done`)
5. Retry helper (`retry`)
6. Error trap (`on_error`)
7. Phase functions (preflight → done_banner, 11 phases)
8. Flag parsing (`parse_args`)
9. `main()`

---

## Task 1: Repo scaffold

**Files:**
- Create: `f:\shell\install.sh`
- Create: `f:\shell\README.md`
- Create: `f:\shell\LICENSE`
- Modify: `f:\shell\.gitignore`

- [ ] **Step 1: Write LICENSE (MIT)**

Create `f:\shell\LICENSE`:

```
MIT License

Copyright (c) 2026 Ashwin Chordiya

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

- [ ] **Step 2: Write README skeleton**

Create `f:\shell\README.md`:

```markdown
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
2. Once `Hyprland --version` works, run `~/.cache/caelestia-installer/install.sh --force` to resume from `quickshell` onward.

## License

MIT — see [LICENSE](LICENSE).
```

- [ ] **Step 3: Overwrite .gitignore**

Replace `f:\shell\.gitignore` with:

```
*.log
.cache/
node_modules/
__pycache__/
```

- [ ] **Step 4: Write install.sh skeleton**

Create `f:\shell\install.sh`:

```bash
#!/usr/bin/env bash
# caelestia-ubuntu-installer — one-command Caelestia Hyprland desktop setup for Ubuntu 26.04 LTS
# https://github.com/HEREISCB/caelestia-ubuntu-installer

set -euo pipefail
IFS=$'\n\t'

readonly SCRIPT_VERSION="0.1.0"
readonly CACHE_DIR="${HOME}/.cache/caelestia-installer"
readonly LOG_FILE="${HOME}/caelestia-install.log"
readonly CAELESTIA_HOME="${HOME}/.local/share/caelestia"
readonly SRC_DIR="${HOME}/.local/src"

# Flags (mutated by parse_args)
OPT_YES=0
OPT_SKIP_OPTIONAL=0
OPT_VERBOSE=0
OPT_FORCE=0

main() {
  echo "caelestia-ubuntu-installer v${SCRIPT_VERSION} — skeleton, not yet implemented"
}

main "$@"
```

- [ ] **Step 5: Syntax check**

Run from `f:\shell`:

```bash
bash -n install.sh
```

Expected: no output, exit 0.

- [ ] **Step 6: Shellcheck**

Run from `f:\shell`:

```bash
shellcheck.exe install.sh
```

Expected: no output, exit 0.

- [ ] **Step 7: Smoke run**

Run from `f:\shell`:

```bash
bash install.sh
```

Expected output: `caelestia-ubuntu-installer v0.1.0 — skeleton, not yet implemented`

- [ ] **Step 8: Commit**

```bash
git add LICENSE README.md .gitignore install.sh
git commit -m "Scaffold installer repo: LICENSE, README, install.sh skeleton"
```

---

## Task 2: Logger, colors, error trap, log tee

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Add color + log helpers after the readonly block**

Insert between the `readonly SRC_DIR=...` line and the `# Flags` comment:

```bash
# Colors (disabled if not a TTY)
if [[ -t 1 ]]; then
  readonly C_RESET=$'\033[0m'
  readonly C_DIM=$'\033[2m'
  readonly C_RED=$'\033[1;31m'
  readonly C_GREEN=$'\033[1;32m'
  readonly C_YELLOW=$'\033[1;33m'
  readonly C_BLUE=$'\033[1;34m'
  readonly C_BOLD=$'\033[1m'
else
  readonly C_RESET="" C_DIM="" C_RED="" C_GREEN="" C_YELLOW="" C_BLUE="" C_BOLD=""
fi

log()    { printf '%s[INFO]%s %s\n'    "${C_BLUE}"   "${C_RESET}" "$*"; }
warn()   { printf '%s[WARN]%s %s\n'    "${C_YELLOW}" "${C_RESET}" "$*" >&2; }
err()    { printf '%s[ERROR]%s %s\n'   "${C_RED}"    "${C_RESET}" "$*" >&2; }
ok()     { printf '%s[OK]%s %s\n'      "${C_GREEN}"  "${C_RESET}" "$*"; }
banner() {
  printf '\n%s═══════════════════════════════════════════════════════════════════%s\n' "${C_BOLD}" "${C_RESET}"
  printf '%s  %s%s\n' "${C_BOLD}" "$*" "${C_RESET}"
  printf '%s═══════════════════════════════════════════════════════════════════%s\n\n' "${C_BOLD}" "${C_RESET}"
}

setup_logging() {
  mkdir -p "${CACHE_DIR}"
  # Tee stdout+stderr to the log file while keeping the terminal output
  exec > >(tee -a "${LOG_FILE}") 2>&1
  log "Log file: ${LOG_FILE}"
}

# Phase currently running (set by run_phase, read by on_error)
CURRENT_PHASE="(none)"

on_error() {
  local exit_code=$?
  err "Phase '${CURRENT_PHASE}' failed with exit code ${exit_code}"
  err "Last 20 lines of ${LOG_FILE}:"
  if [[ -f "${LOG_FILE}" ]]; then
    tail -n 20 "${LOG_FILE}" | sed 's/^/  /' >&2
  fi
  err "Fix the issue, then re-run: bash install.sh   (sentinels skip completed phases)"
  exit "${exit_code}"
}
trap on_error ERR
```

- [ ] **Step 2: Update main() to call setup_logging and use banner**

Replace the current `main()`:

```bash
main() {
  setup_logging
  banner "caelestia-ubuntu-installer v${SCRIPT_VERSION}"
  log "Skeleton + logging works. Phases not yet implemented."
  ok "Smoke test complete."
}
```

- [ ] **Step 3: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0 with no output.

- [ ] **Step 4: Smoke run**

```bash
rm -f ~/caelestia-install.log
bash install.sh
cat ~/caelestia-install.log | head -10
```

Expected: terminal shows colored banner + "Skeleton + logging works..." + "Smoke test complete". Log file contains the same text (ANSI codes may or may not be stripped depending on shell — both fine).

- [ ] **Step 5: Commit**

```bash
git add install.sh
git commit -m "Add log helpers, color output, log tee, ERR trap"
```

---

## Task 3: Phase dispatcher + sentinel + retry helpers

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Add helpers after the `trap on_error ERR` line**

```bash
phase_done() {
  local name="$1"
  [[ -f "${CACHE_DIR}/${name}.done" ]]
}

mark_done() {
  local name="$1"
  mkdir -p "${CACHE_DIR}"
  touch "${CACHE_DIR}/${name}.done"
}

run_phase() {
  local name="$1"
  local fn="phase_${name}"

  if phase_done "${name}" && [[ "${OPT_FORCE}" -eq 0 ]]; then
    log "Skipping phase '${name}' (already complete; use --force to re-run)"
    return 0
  fi

  CURRENT_PHASE="${name}"
  banner "Phase: ${name}"
  "${fn}"
  mark_done "${name}"
  ok "Phase '${name}' complete"
  CURRENT_PHASE="(none)"
}

# retry CMD ARGS... — runs CMD with backoff up to 3 attempts (2s, 4s, 8s)
retry() {
  local attempt=1
  local max=3
  local delay=2
  while (( attempt <= max )); do
    if "$@"; then
      return 0
    fi
    if (( attempt < max )); then
      warn "Command failed (attempt ${attempt}/${max}): $* — retrying in ${delay}s"
      sleep "${delay}"
      delay=$(( delay * 2 ))
    fi
    attempt=$(( attempt + 1 ))
  done
  err "Command failed after ${max} attempts: $*"
  return 1
}
```

- [ ] **Step 2: Add a stub phase function to verify the dispatcher works**

Add anywhere after the helpers:

```bash
phase_smoketest() {
  log "Hello from phase_smoketest. CACHE_DIR=${CACHE_DIR}"
}
```

- [ ] **Step 3: Wire it into main()**

Replace `main()`:

```bash
main() {
  setup_logging
  banner "caelestia-ubuntu-installer v${SCRIPT_VERSION}"
  run_phase smoketest
  ok "Dispatcher works."
}
```

- [ ] **Step 4: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0.

- [ ] **Step 5: Smoke run twice to confirm idempotency**

```bash
rm -rf ~/.cache/caelestia-installer ~/caelestia-install.log
bash install.sh
echo "---SECOND RUN---"
bash install.sh
```

Expected: first run shows "Phase: smoketest" + "Hello from phase_smoketest" + "Phase 'smoketest' complete"; second run shows "Skipping phase 'smoketest' (already complete...)".

- [ ] **Step 6: Verify --force behavior**

```bash
# Manually simulate --force (flag parsing isn't done yet)
OPT_FORCE=1 bash -c 'source install.sh; main' 2>&1 | tail -20
```

Skip this step if sourcing breaks due to strict mode — flag parsing test happens in Task 4.

- [ ] **Step 7: Commit**

```bash
git add install.sh
git commit -m "Add phase dispatcher with sentinel-based idempotency + retry helper"
```

---

## Task 4: Flag parsing + help + main dispatcher

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Add parse_args before main()**

```bash
print_help() {
  cat <<'HELP'
caelestia-ubuntu-installer — one-command Caelestia Hyprland desktop setup

USAGE:
    bash install.sh [FLAGS]

FLAGS:
    --yes              Skip the pre-install confirmation prompt
    --skip-optional    Skip cosmetic configs (foot, btop, fish prompt)
    --verbose          Show full subcommand output
    --force            Ignore phase sentinels; re-run every phase
    -h, --help         Show this help and exit

The installer is idempotent. If it fails mid-way, fix the issue and re-run —
completed phases are skipped via sentinels in ~/.cache/caelestia-installer/.

Log file: ~/caelestia-install.log
HELP
}

parse_args() {
  while (( $# > 0 )); do
    case "$1" in
      --yes)           OPT_YES=1 ;;
      --skip-optional) OPT_SKIP_OPTIONAL=1 ;;
      --verbose)       OPT_VERBOSE=1 ;;
      --force)         OPT_FORCE=1 ;;
      -h|--help)       print_help; exit 0 ;;
      *)
        err "Unknown flag: $1"
        print_help >&2
        exit 2
        ;;
    esac
    shift
  done
}

confirm() {
  if (( OPT_YES == 1 )); then
    return 0
  fi
  printf '\n%sThis will install Hyprland, build Quickshell from source, and write configs to ~/.config.%s\n' "${C_BOLD}" "${C_RESET}"
  printf 'Logs go to %s. Estimated time: 10-25 minutes.\n\n' "${LOG_FILE}"
  read -r -p "Continue? [y/N] " ans
  case "${ans}" in
    [yY]|[yY][eE][sS]) return 0 ;;
    *) err "Aborted by user."; exit 1 ;;
  esac
}
```

- [ ] **Step 2: Rewrite main() to dispatch all phases (most still stubs)**

```bash
main() {
  parse_args "$@"
  setup_logging
  banner "caelestia-ubuntu-installer v${SCRIPT_VERSION}"
  confirm

  run_phase preflight
  run_phase apt_base
  run_phase hyprland
  run_phase quickshell
  run_phase cava
  run_phase fonts
  run_phase caelestia_cli
  run_phase app2unit
  run_phase caelestia_dots
  run_phase verify
  run_phase done_banner
}
```

- [ ] **Step 3: Add stub phase functions for each name above**

Insert ABOVE `main()` (the dispatcher calls them by name):

```bash
phase_preflight()      { log "preflight (stub)"; }
phase_apt_base()       { log "apt_base (stub)"; }
phase_hyprland()       { log "hyprland (stub)"; }
phase_quickshell()     { log "quickshell (stub)"; }
phase_cava()           { log "cava (stub)"; }
phase_fonts()          { log "fonts (stub)"; }
phase_caelestia_cli()  { log "caelestia_cli (stub)"; }
phase_app2unit()       { log "app2unit (stub)"; }
phase_caelestia_dots() { log "caelestia_dots (stub)"; }
phase_verify()         { log "verify (stub)"; }
phase_done_banner()    { log "done_banner (stub)"; }
```

Remove the earlier `phase_smoketest` stub.

- [ ] **Step 4: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0.

- [ ] **Step 5: Smoke run with --help and --yes**

```bash
bash install.sh --help
echo "---"
rm -rf ~/.cache/caelestia-installer ~/caelestia-install.log
bash install.sh --yes
```

Expected: `--help` prints the USAGE block and exits 0. `--yes` runs through every stub in order without prompting.

- [ ] **Step 6: Re-run to confirm sentinels skip phases**

```bash
bash install.sh --yes
```

Expected: every phase shows "Skipping phase 'X' (already complete...)".

- [ ] **Step 7: Commit**

```bash
git add install.sh
git commit -m "Add flag parsing, confirmation prompt, main dispatcher, phase stubs"
```

---

## Task 5: preflight phase

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Replace phase_preflight stub**

```bash
phase_preflight() {
  log "Checking Ubuntu version..."
  if [[ ! -r /etc/os-release ]]; then
    err "/etc/os-release missing — cannot identify distro"
    return 1
  fi
  # shellcheck disable=SC1091
  source /etc/os-release
  if [[ "${ID:-}" != "ubuntu" ]]; then
    err "This installer supports Ubuntu only (detected: ${ID:-unknown})"
    return 1
  fi
  if [[ "${VERSION_ID:-}" != "26.04" ]]; then
    err "This installer supports Ubuntu 26.04 LTS only (detected: ${VERSION_ID:-unknown})"
    err "For other versions, see README troubleshooting."
    return 1
  fi
  ok "Ubuntu 26.04 confirmed"

  log "Checking architecture..."
  local arch
  arch="$(uname -m)"
  if [[ "${arch}" != "x86_64" ]]; then
    err "Only x86_64 supported (detected: ${arch})"
    return 1
  fi
  ok "x86_64 confirmed"

  log "Checking free disk space in \$HOME (need ≥10 GB)..."
  local free_gb
  free_gb=$(df -BG --output=avail "${HOME}" | tail -1 | tr -dc '0-9')
  if (( free_gb < 10 )); then
    err "Only ${free_gb} GB free in ${HOME}; need at least 10 GB"
    return 1
  fi
  ok "Disk space OK (${free_gb} GB free)"

  log "Checking sudo..."
  if ! sudo -n true 2>/dev/null; then
    log "Caching sudo credentials (you may be prompted)..."
    sudo -v
  fi
  ok "Sudo OK"

  log "Checking internet..."
  if ! retry curl -fsSL --max-time 10 -o /dev/null https://github.com; then
    err "Cannot reach github.com — check network"
    return 1
  fi
  ok "Internet OK"
}
```

- [ ] **Step 2: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0. If shellcheck warns about SC1091 (source from non-constant), the `# shellcheck disable=SC1091` line should silence it.

- [ ] **Step 3: Commit**

```bash
git add install.sh
git commit -m "Implement preflight phase: OS/arch/disk/sudo/network checks"
```

(No smoke run — this phase intentionally fails on Windows because OS check rejects non-Ubuntu.)

---

## Task 6: apt_base phase

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Replace phase_apt_base stub**

```bash
phase_apt_base() {
  log "Updating apt index..."
  retry sudo apt-get update -y

  log "Installing base dependencies (this may take a few minutes)..."
  # Single apt-get install so we only pay one dependency-resolution cost
  local pkgs=(
    # Build toolchain
    build-essential cmake ninja-build git pkg-config

    # Qt6 (Quickshell)
    qt6-base-dev qt6-declarative-dev qt6-svg-dev qt6-wayland-dev
    qt6-shadertools-dev qt6-tools-dev

    # Wayland + portal
    wayland-protocols libwayland-dev xdg-desktop-portal xdg-desktop-portal-gtk

    # Shell utilities used by Caelestia
    fish brightnessctl ddcutil network-manager lm-sensors swappy
    libqalculate-dev qalc bash

    # Audio (cava, aubio, pipewire)
    libpipewire-0.3-dev pipewire wireplumber pipewire-pulse libaubio-dev

    # Misc runtime
    curl wget jq fontconfig pipx
  )
  retry sudo apt-get install -y "${pkgs[@]}"

  ok "Base deps installed"
}
```

- [ ] **Step 2: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0.

- [ ] **Step 3: Commit**

```bash
git add install.sh
git commit -m "Implement apt_base phase: install build + runtime deps"
```

---

## Task 7: hyprland phase

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Replace phase_hyprland stub**

```bash
phase_hyprland() {
  log "Trying to install Hyprland from Ubuntu repos..."
  if sudo apt-get install -y hyprland 2>/dev/null; then
    ok "Hyprland installed from Ubuntu repos"
    return 0
  fi

  warn "Hyprland not in Ubuntu repos; trying PPA cppiber/hyprland..."
  if ! command -v add-apt-repository >/dev/null 2>&1; then
    retry sudo apt-get install -y software-properties-common
  fi
  if sudo add-apt-repository -y ppa:cppiber/hyprland 2>&1; then
    retry sudo apt-get update -y
    if sudo apt-get install -y hyprland; then
      ok "Hyprland installed from cppiber PPA"
      return 0
    fi
  fi

  err "Neither apt nor the cppiber PPA provided a Hyprland package for Ubuntu 26.04."
  err "Manual install required — see README section 'Manual Hyprland install'."
  err "After Hyprland is on PATH, re-run this script to resume."
  return 1
}
```

- [ ] **Step 2: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0.

- [ ] **Step 3: Commit**

```bash
git add install.sh
git commit -m "Implement hyprland phase: apt then cppiber PPA fallback"
```

---

## Task 8: quickshell phase

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Replace phase_quickshell stub**

```bash
phase_quickshell() {
  local repo_dir="${SRC_DIR}/quickshell"
  mkdir -p "${SRC_DIR}"

  if [[ -d "${repo_dir}/.git" ]]; then
    log "Updating existing Quickshell clone..."
    git -C "${repo_dir}" fetch --depth=1 origin
    git -C "${repo_dir}" reset --hard origin/HEAD
  else
    log "Cloning Quickshell..."
    retry git clone --depth=1 https://github.com/quickshell-mirror/quickshell "${repo_dir}"
  fi

  log "Configuring Quickshell build (cmake)..."
  cmake -S "${repo_dir}" -B "${repo_dir}/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/usr/local

  log "Building Quickshell (this is the slow part — 5-15 min)..."
  cmake --build "${repo_dir}/build"

  log "Installing Quickshell to /usr/local..."
  sudo cmake --install "${repo_dir}/build"

  ok "Quickshell installed: $(quickshell --version 2>&1 | head -1 || echo 'version check failed but binary present')"
}
```

- [ ] **Step 2: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0.

- [ ] **Step 3: Commit**

```bash
git add install.sh
git commit -m "Implement quickshell phase: clone + cmake/ninja source build"
```

---

## Task 9: cava phase

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Replace phase_cava stub**

```bash
phase_cava() {
  log "Trying cava from apt..."
  if sudo apt-get install -y cava 2>/dev/null; then
    ok "cava installed from apt"
    return 0
  fi

  warn "cava not in apt; building from source..."
  local repo_dir="${SRC_DIR}/cava"
  mkdir -p "${SRC_DIR}"

  if [[ -d "${repo_dir}/.git" ]]; then
    git -C "${repo_dir}" fetch --depth=1 origin
    git -C "${repo_dir}" reset --hard origin/HEAD
  else
    retry git clone --depth=1 https://github.com/karlstav/cava "${repo_dir}"
  fi

  retry sudo apt-get install -y libfftw3-dev libasound2-dev libncursesw5-dev \
    libpulse-dev libtool autoconf automake

  (
    cd "${repo_dir}"
    ./autogen.sh
    ./configure
    make -j"$(nproc)"
    sudo make install
  )

  ok "cava built from source"
}
```

- [ ] **Step 2: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0.

- [ ] **Step 3: Commit**

```bash
git add install.sh
git commit -m "Implement cava phase: apt first, source build fallback"
```

---

## Task 10: fonts phase

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Replace phase_fonts stub**

```bash
phase_fonts() {
  local fonts_dir="${HOME}/.local/share/fonts"
  mkdir -p "${fonts_dir}"

  # Material Symbols — variable font from Google
  if ! fc-list 2>/dev/null | grep -qi 'material symbols'; then
    log "Downloading Material Symbols (variable font)..."
    retry curl -fsSL -o "${fonts_dir}/MaterialSymbolsRounded.ttf" \
      "https://github.com/google/material-design-icons/raw/master/variablefont/MaterialSymbolsRounded%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf"
  else
    log "Material Symbols already installed"
  fi

  # CaskaydiaCove Nerd Font
  if ! fc-list 2>/dev/null | grep -qi 'caskaydiacove'; then
    log "Downloading CaskaydiaCove Nerd Font..."
    local tmpzip
    tmpzip="$(mktemp -t caskaydia-XXXX.zip)"
    retry curl -fsSL -o "${tmpzip}" \
      "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/CascadiaCode.zip"
    unzip -o -q "${tmpzip}" -d "${fonts_dir}/CascadiaCode" \
      'CaskaydiaCoveNerdFont-*.ttf' 'CaskaydiaCoveNerdFontMono-*.ttf' || \
      unzip -o -q "${tmpzip}" -d "${fonts_dir}/CascadiaCode"
    rm -f "${tmpzip}"
  else
    log "CaskaydiaCove Nerd Font already installed"
  fi

  log "Rebuilding font cache..."
  fc-cache -f "${fonts_dir}"

  if ! fc-list 2>/dev/null | grep -qi 'material symbols'; then
    err "Material Symbols not visible to fc-list after install"
    return 1
  fi
  if ! fc-list 2>/dev/null | grep -qi 'caskaydiacove'; then
    err "CaskaydiaCove not visible to fc-list after install"
    return 1
  fi
  ok "Fonts installed and cached"
}
```

- [ ] **Step 2: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0.

- [ ] **Step 3: Add unzip to apt_base deps**

In `phase_apt_base`, append `unzip` to the `pkgs` array (any position — alphabetically near `wget` works).

- [ ] **Step 4: Re-shellcheck**

```bash
shellcheck.exe install.sh
```

- [ ] **Step 5: Commit**

```bash
git add install.sh
git commit -m "Implement fonts phase: Material Symbols + CaskaydiaCove Nerd Font"
```

---

## Task 11: caelestia_cli phase

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Replace phase_caelestia_cli stub**

```bash
phase_caelestia_cli() {
  log "Ensuring pipx is on PATH..."
  if ! command -v pipx >/dev/null 2>&1; then
    err "pipx not found — apt_base should have installed it. Try --force."
    return 1
  fi
  # pipx's user bin dir; add to current session PATH so the post-install check works
  pipx ensurepath >/dev/null 2>&1 || true
  export PATH="${HOME}/.local/bin:${PATH}"

  log "Installing caelestia-cli via pipx..."
  if pipx list 2>/dev/null | grep -q 'caelestia'; then
    log "caelestia-cli already installed via pipx; upgrading..."
    pipx upgrade caelestia || pipx reinstall caelestia
  else
    retry pipx install "git+https://github.com/caelestia-dots/cli"
  fi

  if ! command -v caelestia >/dev/null 2>&1; then
    err "caelestia command not on PATH after pipx install"
    return 1
  fi
  ok "caelestia-cli installed: $(caelestia --version 2>&1 | head -1 || echo 'installed')"
}
```

- [ ] **Step 2: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0.

- [ ] **Step 3: Commit**

```bash
git add install.sh
git commit -m "Implement caelestia_cli phase: pipx install from upstream repo"
```

---

## Task 12: app2unit phase

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Replace phase_app2unit stub**

```bash
phase_app2unit() {
  local bin_dir="${HOME}/.local/bin"
  local target="${bin_dir}/app2unit"
  mkdir -p "${bin_dir}"

  if [[ -x "${target}" ]]; then
    log "app2unit already installed at ${target}"
    return 0
  fi

  log "Downloading app2unit..."
  retry curl -fsSL -o "${target}" \
    "https://raw.githubusercontent.com/Vladimir-csp/app2unit/main/app2unit"
  chmod +x "${target}"

  if [[ ! -x "${target}" ]]; then
    err "app2unit did not become executable at ${target}"
    return 1
  fi
  ok "app2unit installed at ${target}"
}
```

- [ ] **Step 2: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0.

- [ ] **Step 3: Commit**

```bash
git add install.sh
git commit -m "Implement app2unit phase: download script to ~/.local/bin"
```

---

## Task 13: caelestia_dots phase (clone + symlink)

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Add the helper before phase_caelestia_dots**

```bash
# symlink_config SRC_PATH DEST_PATH
# Backs up an existing DEST (not already pointing to SRC) to <DEST>-backup-<timestamp>.
symlink_config() {
  local src="$1"
  local dest="$2"
  if [[ ! -e "${src}" ]]; then
    warn "Source missing, skipping symlink: ${src}"
    return 0
  fi
  if [[ -L "${dest}" ]]; then
    local current
    current="$(readlink -f "${dest}")"
    if [[ "${current}" == "$(readlink -f "${src}")" ]]; then
      log "Already linked: ${dest} → ${src}"
      return 0
    fi
  fi
  if [[ -e "${dest}" ]]; then
    local backup
    backup="${dest}-backup-$(date +%Y%m%d-%H%M%S)"
    log "Backing up existing ${dest} → ${backup}"
    mv "${dest}" "${backup}"
  fi
  mkdir -p "$(dirname "${dest}")"
  ln -s "${src}" "${dest}"
  log "Linked: ${dest} → ${src}"
}
```

- [ ] **Step 2: Replace phase_caelestia_dots stub**

```bash
phase_caelestia_dots() {
  if [[ -d "${CAELESTIA_HOME}/.git" ]]; then
    log "Updating existing caelestia-dots clone..."
    git -C "${CAELESTIA_HOME}" fetch --recurse-submodules origin
    git -C "${CAELESTIA_HOME}" reset --hard origin/HEAD
    git -C "${CAELESTIA_HOME}" submodule update --init --recursive
  else
    log "Cloning caelestia-dots/caelestia (with submodules)..."
    retry git clone --recurse-submodules \
      https://github.com/caelestia-dots/caelestia "${CAELESTIA_HOME}"
  fi

  log "Symlinking core configs (shell + hyprland)..."
  symlink_config "${CAELESTIA_HOME}/shell"    "${HOME}/.config/quickshell/caelestia"
  symlink_config "${CAELESTIA_HOME}/hypr"     "${HOME}/.config/hypr"

  if (( OPT_SKIP_OPTIONAL == 0 )); then
    log "Symlinking optional configs (foot, btop, fish, fastfetch)..."
    # Each is best-effort — upstream may rename/move things
    for sub in foot btop fish fastfetch; do
      if [[ -d "${CAELESTIA_HOME}/${sub}" ]]; then
        symlink_config "${CAELESTIA_HOME}/${sub}" "${HOME}/.config/${sub}"
      fi
    done
  else
    log "Skipping optional configs (--skip-optional)"
  fi

  ok "caelestia-dots configs linked"
}
```

- [ ] **Step 3: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0.

- [ ] **Step 4: Commit**

```bash
git add install.sh
git commit -m "Implement caelestia_dots phase: clone meta repo + symlink configs"
```

---

## Task 14: verify phase

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Replace phase_verify stub**

```bash
phase_verify() {
  local failures=0

  log "Verifying Hyprland..."
  if command -v Hyprland >/dev/null 2>&1; then
    ok "Hyprland on PATH: $(Hyprland --version 2>&1 | head -1)"
  else
    err "Hyprland not on PATH"
    failures=$(( failures + 1 ))
  fi
  if [[ -f /usr/share/wayland-sessions/hyprland.desktop ]] || \
     [[ -f /usr/share/wayland-sessions/Hyprland.desktop ]]; then
    ok "Hyprland Wayland session file present"
  else
    err "No /usr/share/wayland-sessions/*yprland.desktop found"
    failures=$(( failures + 1 ))
  fi

  log "Verifying Quickshell..."
  if command -v quickshell >/dev/null 2>&1; then
    ok "Quickshell on PATH: $(quickshell --version 2>&1 | head -1 || echo installed)"
  else
    err "quickshell not on PATH"
    failures=$(( failures + 1 ))
  fi

  log "Verifying caelestia-cli..."
  if command -v caelestia >/dev/null 2>&1; then
    ok "caelestia on PATH"
  else
    warn "caelestia not on PATH (may need shell restart for pipx ensurepath)"
  fi

  log "Verifying fonts..."
  if fc-list 2>/dev/null | grep -qi 'material symbols'; then
    ok "Material Symbols font visible"
  else
    err "Material Symbols font NOT visible to fc-list"
    failures=$(( failures + 1 ))
  fi

  log "Verifying configs..."
  if [[ -L "${HOME}/.config/quickshell/caelestia" ]] && \
     [[ -e "${HOME}/.config/quickshell/caelestia" ]]; then
    ok "Caelestia shell config symlinked"
  else
    err "Caelestia shell config missing or broken: ${HOME}/.config/quickshell/caelestia"
    failures=$(( failures + 1 ))
  fi
  if [[ -L "${HOME}/.config/hypr" ]] && [[ -e "${HOME}/.config/hypr" ]]; then
    ok "Hyprland config symlinked"
  else
    err "Hyprland config missing or broken: ${HOME}/.config/hypr"
    failures=$(( failures + 1 ))
  fi

  if (( failures > 0 )); then
    err "${failures} verification check(s) failed"
    return 1
  fi
  ok "All verification checks passed"
}
```

- [ ] **Step 2: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0.

- [ ] **Step 3: Commit**

```bash
git add install.sh
git commit -m "Implement verify phase: post-install sanity checks"
```

---

## Task 15: done_banner phase

**Files:**
- Modify: `f:\shell\install.sh`

- [ ] **Step 1: Replace phase_done_banner stub**

```bash
phase_done_banner() {
  banner "Caelestia installation complete"
  cat <<BANNER

${C_GREEN}${C_BOLD}Done!${C_RESET} Next steps:

  1. ${C_BOLD}Reboot${C_RESET} the machine:
       sudo reboot

  2. At the display manager login screen, click the session selector
     (gear icon, usually) and choose ${C_BOLD}Hyprland${C_RESET}.

  3. Log in. The Caelestia shell will autostart.

  ${C_DIM}Logs: ${LOG_FILE}${C_RESET}
  ${C_DIM}Configs: \$XDG_CONFIG_HOME (~/.config), symlinked into ${CAELESTIA_HOME}${C_RESET}
  ${C_DIM}Re-run safely: bash install.sh   (sentinels skip completed phases)${C_RESET}

BANNER
}
```

- [ ] **Step 2: Syntax + shellcheck**

```bash
bash -n install.sh
shellcheck.exe install.sh
```

Expected: both exit 0. The heredoc with `\$XDG_CONFIG_HOME` is intentional — the `\$` keeps the literal `$XDG_CONFIG_HOME` in the output.

- [ ] **Step 3: Commit**

```bash
git add install.sh
git commit -m "Implement done_banner phase: print next-steps message"
```

---

## Task 16: Final shellcheck + bash -n + line count sanity

**Files:**
- Read-only: `f:\shell\install.sh`

- [ ] **Step 1: Full lint pass at the strictest level**

```bash
shellcheck.exe --severity=style install.sh
```

Expected: exit 0. If there are style warnings, fix or `# shellcheck disable=SCxxxx` them with a comment explaining why.

- [ ] **Step 2: Syntax check**

```bash
bash -n install.sh
echo "exit: $?"
```

Expected: `exit: 0`.

- [ ] **Step 3: Line count and structure sanity**

```bash
wc -l install.sh
grep -c '^phase_' install.sh
```

Expected: ~400-600 lines; exactly 11 phase_* function definitions (preflight, apt_base, hyprland, quickshell, cava, fonts, caelestia_cli, app2unit, caelestia_dots, verify, done_banner).

- [ ] **Step 4: --help renders correctly**

```bash
bash install.sh --help
```

Expected: USAGE block prints, exit 0.

- [ ] **Step 5: Unknown flag rejected**

```bash
bash install.sh --bogus 2>&1
echo "exit: $?"
```

Expected: error message + USAGE block, exit 2.

- [ ] **Step 6: Commit (only if changes made)**

```bash
git status
# If anything changed:
git add install.sh
git commit -m "Final lint cleanup pre-publication"
```

---

## Task 17: Publish to GitHub

**Files:**
- Read-only: working tree

- [ ] **Step 1: Confirm git state is clean**

```bash
git status
git log --oneline
```

Expected: working tree clean, multiple commits on `main`.

- [ ] **Step 2: Create the GitHub repo via gh CLI**

```bash
gh repo create HEREISCB/caelestia-ubuntu-installer \
  --public \
  --description "One-command installer for the Caelestia Hyprland shell on Ubuntu 26.04 LTS" \
  --source=. \
  --remote=origin \
  --push
```

Expected: gh prints the new repo URL; remote `origin` added; `main` pushed.

- [ ] **Step 3: Verify the raw URL the README advertises actually works**

```bash
sleep 3
curl -fsSL -o /dev/null -w '%{http_code}\n' \
  https://raw.githubusercontent.com/HEREISCB/caelestia-ubuntu-installer/main/install.sh
```

Expected: `200`.

- [ ] **Step 4: Print the test command for the user**

```bash
echo "Test in your VM with:"
echo "  curl -fsSL https://raw.githubusercontent.com/HEREISCB/caelestia-ubuntu-installer/main/install.sh | bash"
```

- [ ] **Step 5: Open the repo page (optional)**

```bash
gh repo view HEREISCB/caelestia-ubuntu-installer --web
```

---

## Self-review checklist (run after Task 17)

After all tasks pass, verify against the spec:

- [ ] **Spec coverage:** every phase listed in spec section "Phases" exists as `phase_<name>` and is called from `main()`.
- [ ] **Flags:** `--yes`, `--skip-optional`, `--verbose`, `--force`, `--help` all parsed and honored.
- [ ] **Idempotency:** running the published script twice on the same machine — second run skips all phases.
- [ ] **Error handling:** intentionally break something (e.g., revoke sudo via a wrong password), confirm the ERR trap prints the failing phase + last 20 log lines.
- [ ] **No AI attribution** anywhere in the repo: `grep -ri 'claude\|co-authored-by: claude\|generated with' .` returns nothing.

## What's NOT in this plan (deferred)

- **Bats tests** for pure-bash helpers. Single-user installer, VM is the integration test. Add later if the script grows.
- **CI** (GitHub Actions running the installer in an Ubuntu container). Container ≠ Wayland session, so most phases would fail or be skipped. Not worth the upkeep for v1.
- **Source-build fallback for Hyprland.** Too many failure modes for a one-click; document the manual path in README and abort with a pointer.
- **Uninstall flag.** VirtualBox snapshot is the rollback.
