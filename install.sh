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

phase_smoketest() {
  log "Hello from phase_smoketest. CACHE_DIR=${CACHE_DIR}"
}

main() {
  setup_logging
  banner "caelestia-ubuntu-installer v${SCRIPT_VERSION}"
  run_phase smoketest
  ok "Dispatcher works."
}

main "$@"
