#!/usr/bin/env bash
# =============================================================================
# run_analysis.sh
# Batch-run the atlas-neuro R pipeline for a sequence of group-mask thresholds.
#
# Usage:
#   ./run_analysis.sh [OPTIONS]
#
# Options:
#   -s, --start   <int>   First threshold value (default: 9)
#   -e, --end     <int>   Last  threshold value (default: 18)
#   -t, --step    <int>   Increment between thresholds (default: 3)
#   -r, --script  <path>  Path to main.R (default: <script_dir>/main.R)
#   -l, --logdir  <path>  Directory for the shell log (default: logs/)
#   -h, --help            Show this help message and exit
#
# Environment variables (override defaults):
#   ATLAS_NEURO_START   – equivalent to --start
#   ATLAS_NEURO_END     – equivalent to --end
#   ATLAS_NEURO_STEP    – equivalent to --step
#
# Exit codes:
#   0 – all iterations completed successfully
#   1 – usage / configuration error
#   2 – one or more R script invocations failed
# =============================================================================

set -euo pipefail

# --------------------------------------------------------------------------- #
# Determine script directory (works with both direct execution and sourcing)  #
# --------------------------------------------------------------------------- #
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --------------------------------------------------------------------------- #
# Defaults (may be overridden by environment variables or CLI flags)          #
# --------------------------------------------------------------------------- #
START="${ATLAS_NEURO_START:-9}"
END="${ATLAS_NEURO_END:-18}"
STEP="${ATLAS_NEURO_STEP:-3}"
MAIN_SCRIPT="${SCRIPT_DIR}/main.R"
LOG_DIR="${SCRIPT_DIR}/logs"

# --------------------------------------------------------------------------- #
# Logging helper                                                              #
# --------------------------------------------------------------------------- #
_log() {
    local level="${1:-INFO}"
    shift
    printf "[%s] [%-5s] %s\n" "$(date '+%Y-%m-%d %H:%M:%S')" "${level}" "$*"
}

_log_info()  { _log "INFO"  "$@"; }
_log_warn()  { _log "WARN"  "$@"; }
_log_error() { _log "ERROR" "$@"; }

# --------------------------------------------------------------------------- #
# Usage                                                                       #
# --------------------------------------------------------------------------- #
usage() {
    cat <<EOF
Usage: $(basename "${BASH_SOURCE[0]}") [OPTIONS]

Batch-run the atlas-neuro R pipeline for a range of mask thresholds.

Options:
  -s, --start   INT   First threshold value  (default: ${START})
  -e, --end     INT   Last  threshold value  (default: ${END})
  -t, --step    INT   Threshold increment    (default: ${STEP})
  -r, --script  PATH  Path to main.R         (default: ${MAIN_SCRIPT})
  -l, --logdir  PATH  Shell log directory    (default: ${LOG_DIR})
  -h, --help          Show this message and exit

Examples:
  ./run_analysis.sh
  ./run_analysis.sh --start 9 --end 18 --step 3
  ./run_analysis.sh --script /opt/atlas-neuro/main.R --logdir /var/log/atlas
EOF
}

# --------------------------------------------------------------------------- #
# Parse CLI arguments                                                         #
# --------------------------------------------------------------------------- #
while [[ $# -gt 0 ]]; do
    case "$1" in
        -s|--start)   START="${2:?"--start requires an argument"}"; shift 2 ;;
        -e|--end)     END="${2:?"--end requires an argument"}";     shift 2 ;;
        -t|--step)    STEP="${2:?"--step requires an argument"}";   shift 2 ;;
        -r|--script)  MAIN_SCRIPT="${2:?"--script requires an argument"}"; shift 2 ;;
        -l|--logdir)  LOG_DIR="${2:?"--logdir requires an argument"}"; shift 2 ;;
        -h|--help)    usage; exit 0 ;;
        *)            _log_error "Unknown option: $1"; usage; exit 1 ;;
    esac
done

# --------------------------------------------------------------------------- #
# Validate arguments                                                          #
# --------------------------------------------------------------------------- #
for var in START END STEP; do
    if ! [[ "${!var}" =~ ^[0-9]+$ ]]; then
        _log_error "${var} must be a positive integer, got: '${!var}'"
        exit 1
    fi
done

if (( STEP == 0 )); then
    _log_error "--step must be greater than 0."
    exit 1
fi

if ! [[ -f "${MAIN_SCRIPT}" ]]; then
    _log_error "main.R not found at: '${MAIN_SCRIPT}'"
    exit 1
fi

if ! command -v Rscript &>/dev/null; then
    _log_error "Rscript is not available on PATH. Is R installed?"
    exit 1
fi

# --------------------------------------------------------------------------- #
# Prepare shell log file                                                      #
# --------------------------------------------------------------------------- #
mkdir -p "${LOG_DIR}"
SHELL_LOG="${LOG_DIR}/run_analysis_$(date '+%Y%m%d_%H%M%S').log"

# Tee stdout+stderr to the shell log
exec > >(tee -a "${SHELL_LOG}") 2>&1

# --------------------------------------------------------------------------- #
# Session header                                                              #
# --------------------------------------------------------------------------- #
_log_info "$(printf '%0.s=' {1..72})"
_log_info "  atlas-neuro | batch analysis started"
_log_info "  Script      : ${MAIN_SCRIPT}"
_log_info "  Thresholds  : ${START} to ${END} (step ${STEP})"
_log_info "  Shell log   : ${SHELL_LOG}"
_log_info "  R version   : $(Rscript --version 2>&1 | head -1)"
_log_info "$(printf '%0.s=' {1..72})"

# --------------------------------------------------------------------------- #
# Main loop                                                                   #
# --------------------------------------------------------------------------- #
FAIL_COUNT=0

for i in $(seq "${START}" "${STEP}" "${END}"); do

    INPUT_DIR="${SCRIPT_DIR}/data/structural_connectivity_group_mask_fa_${i}/"
    OUTPUT_DIR="${SCRIPT_DIR}/results/figures_group_mask_fa_${i}/"

    _log_info "$(printf '%0.s-' {1..50})"
    _log_info "Processing threshold: ${i}"
    _log_info "  Input  : ${INPUT_DIR}"
    _log_info "  Output : ${OUTPUT_DIR}"

    # Validate input directory before invoking R
    if [[ ! -d "${INPUT_DIR}" ]]; then
        _log_warn "Input directory does not exist: '${INPUT_DIR}' — skipping."
        (( FAIL_COUNT++ )) || true
        continue
    fi

    mkdir -p "${OUTPUT_DIR}"

    START_EPOCH=$(date +%s)

    if Rscript "${MAIN_SCRIPT}" "${INPUT_DIR}" "${OUTPUT_DIR}"; then
        ELAPSED=$(( $(date +%s) - START_EPOCH ))
        _log_info "Threshold ${i} completed in ${ELAPSED}s."
    else
        ELAPSED=$(( $(date +%s) - START_EPOCH ))
        _log_error "Rscript failed for threshold ${i} after ${ELAPSED}s."
        (( FAIL_COUNT++ )) || true
    fi

done

# --------------------------------------------------------------------------- #
# Summary                                                                     #
# --------------------------------------------------------------------------- #
_log_info "$(printf '%0.s=' {1..72})"
if (( FAIL_COUNT == 0 )); then
    _log_info "  Batch processing complete — all iterations succeeded."
    _log_info "$(printf '%0.s=' {1..72})"
    exit 0
else
    _log_error "  Batch processing complete — ${FAIL_COUNT} iteration(s) FAILED."
    _log_info "$(printf '%0.s=' {1..72})"
    exit 2
fi
