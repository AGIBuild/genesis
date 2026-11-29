# Domain Ports & Plugin Registry (Linux / Bash 4+ & Bash 3.2 compatible).
# Decouples Domain and Use Cases from concrete package managers, version probes, config files, and UI presenters.

# --- Presenter Port (Observer Pattern) ---
PRESENTER_FN=''

presenter_bind() {
  PRESENTER_FN=$1
}

presenter_emit() {
  if [[ -n $PRESENTER_FN ]]; then
    "$PRESENTER_FN" "$@"
  fi
}

# --- Command Runner Port (allows Live Status Board to observe progress without coupling Use Cases) ---
RUNNER_FN=''

runner_bind() {
  RUNNER_FN=$1
}

runner_exec() {
  if [[ -n $RUNNER_FN ]]; then
    "$RUNNER_FN" "$@"
  else
    shift
    "$@"
  fi
}

# --- Auto-Installer Provider Registry (Strategy Pattern) ---
PROV_COUNT=0
PROV_SCHEMES=()
PROV_PRIORITIES=()
PROV_AVAIL_FNS=()
PROV_UNAVAIL_REASONS=()
PROV_SYNC_FNS=()
PROV_BATCH_FNS=()
PROV_SINGLE_FNS=()
PROV_REFRESH_FNS=()
PROV_VALIDATE_FNS=()
PROV_CLI_LABEL_FNS=()
PROV_BOOTSTRAP_FNS=()
PROV_PREREQ_FNS=()

registry_register_provider() {
  PROV_SCHEMES+=("$1")
  PROV_PRIORITIES+=("$2")
  PROV_AVAIL_FNS+=("$3")
  PROV_UNAVAIL_REASONS+=("$4")
  PROV_SYNC_FNS+=("$5")
  PROV_BATCH_FNS+=("$6")
  PROV_SINGLE_FNS+=("$7")
  PROV_REFRESH_FNS+=("$8")
  PROV_VALIDATE_FNS+=("$9")
  PROV_CLI_LABEL_FNS+=("${10}")
  PROV_BOOTSTRAP_FNS+=("${11:-}")
  PROV_PREREQ_FNS+=("${12:-}")
  PROV_COUNT=$((PROV_COUNT + 1))
}

registry_find_provider() {
  local scheme=$1 i
  for ((i = 0; i < PROV_COUNT; i++)); do
    if [[ ${PROV_SCHEMES[i]} == "$scheme" ]]; then
      printf '%d\n' "$i"
      return 0
    fi
  done
  return 1
}

# --- Version Detector Registry (Strategy + Chain of Responsibility) ---
DET_COUNT=0
DET_SCHEMES=()
DET_FNS=()
DET_VALIDATE_FNS=()

registry_register_detector() {
  DET_SCHEMES+=("$1")
  DET_FNS+=("$2")
  DET_VALIDATE_FNS+=("$3")
  DET_COUNT=$((DET_COUNT + 1))
}

registry_find_detector() {
  local scheme=$1 i
  for ((i = 0; i < DET_COUNT; i++)); do
    if [[ ${DET_SCHEMES[i]} == "$scheme" ]]; then
      printf '%d\n' "$i"
      return 0
    fi
  done
  return 1
}

# --- Configuration Target Registry (Strategy Pattern) ---
CFG_COUNT=0
CFG_KEYS=()
CFG_GROUPS=()
CFG_LABELS=()
CFG_DESCS=()
CFG_INTERACTIVE_ONLY=()
CFG_STATE_FNS=()
CFG_APPLY_FNS=()

registry_register_config() {
  CFG_KEYS+=("$1")
  CFG_GROUPS+=("$2")
  CFG_LABELS+=("$3")
  CFG_DESCS+=("$4")
  CFG_INTERACTIVE_ONLY+=("$5")
  CFG_STATE_FNS+=("$6")
  CFG_APPLY_FNS+=("$7")
  CFG_COUNT=$((CFG_COUNT + 1))
}

registry_find_config() {
  local key=$1 i
  for ((i = 0; i < CFG_COUNT; i++)); do
    if [[ ${CFG_KEYS[i]} == "$key" ]]; then
      printf '%d\n' "$i"
      return 0
    fi
  done
  return 1
}
