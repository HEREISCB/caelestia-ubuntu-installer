#!/usr/bin/env bash
# caelestia-ubuntu-installer — one-command Caelestia Hyprland desktop setup for Ubuntu 26.04 LTS
# https://github.com/HEREISCB/caelestia-ubuntu-installer

set -euo pipefail
IFS=$'\n\t'

# Pre-declared globals — referenced by phase functions added in subsequent commits.
# shellcheck disable=SC2034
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
