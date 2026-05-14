#!/usr/bin/env bash
# caelestia-ubuntu-installer — one-command Caelestia Hyprland desktop setup for Ubuntu 26.04 LTS
# https://github.com/HEREISCB/caelestia-ubuntu-installer

set -euo pipefail
IFS=$'\n\t'

# Pre-declared globals — some are referenced by phase functions added in
# subsequent commits, so SC2034 (unused) is intentionally suppressed.
# shellcheck disable=SC2034
readonly SCRIPT_VERSION="0.1.0"
readonly CACHE_DIR="${HOME}/.cache/caelestia-installer"
readonly LOG_FILE="${HOME}/caelestia-install.log"
# shellcheck disable=SC2034
readonly CAELESTIA_HOME="${HOME}/.local/share/caelestia"
# shellcheck disable=SC2034
readonly SRC_DIR="${HOME}/.local/src"

# Flags (mutated by parse_args)
# shellcheck disable=SC2034
OPT_YES=0
# shellcheck disable=SC2034
OPT_SKIP_OPTIONAL=0
# shellcheck disable=SC2034
OPT_VERBOSE=0
# shellcheck disable=SC2034
OPT_FORCE=0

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
  # shellcheck disable=SC2034  # C_DIM used by done_banner phase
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

is_phase_done() {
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

  if is_phase_done "${name}" && [[ "${OPT_FORCE}" -eq 0 ]]; then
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

# shellcheck disable=SC2034  # OPT_SKIP_OPTIONAL consumed by phase_caelestia_dots
parse_args() {
  while (( $# > 0 )); do
    case "$1" in
      --yes)           OPT_YES=1 ;;
      --skip-optional) OPT_SKIP_OPTIONAL=1 ;;
      --verbose)       OPT_VERBOSE=1; set -x ;;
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
    curl wget jq fontconfig pipx unzip
  )
  retry sudo apt-get install -y "${pkgs[@]}"

  ok "Base deps installed"
}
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

main "$@"
