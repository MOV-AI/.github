#!/usr/bin/env bash
set -euo pipefail

# Select the Proxmox node with the most free memory that fits a VM, from a priority list of one cluster.
# Free memory and cores count what running VMs are assigned (maxmem, maxcpu), not their current use.
# Prints the node (or a JSON line with --json); exit 1 when no node fits or the API fails.

PVE_HOST="${PVE_HOST:-https://127.0.0.1:8006}"
PVE_USER="${PVE_USER:-}"
PVE_PASSWORD="${PVE_PASSWORD:-}"
INSECURE_SSL="${INSECURE_SSL:-false}"
VERBOSE="${VERBOSE:-false}"
NODES=""
MEM_MB=""
CORES=""
MAX_PER_NODE=1
NAME_PREFIX="studio-"
RESERVE_MEM_MB=0
CPU_OVERCOMMIT=2
GPU=false
JSON=false

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS] --nodes a,b --mem-mb N --cores N

Options:
  -H, --host URL            Proxmox API endpoint (default: https://127.0.0.1:8006)
  -u, --user USER           PVE Username (e.g. root@pam) OR Token ID (e.g. root@pam!mytoken)
  -p, --password PASS       PVE Password OR Token Secret (UUID)
  --nodes LIST              Comma-separated candidate nodes of this cluster, in priority order (ties go to the first)
  --mem-mb N                Memory the VM needs (MiB)
  --cores N                 Cores the VM needs
  --max-per-node N          Skip a node already holding N VMs named with a prefix, any status (default: 1)
  --name-prefix P,Q         Comma list of VM name prefixes counted by --max-per-node (default: studio-)
  --reserve-mem-mb N        Memory kept free on a node whose GPU is not busy (default: 0)
  --gpu                     Select only a node whose GPU is free (no running VM with a hostpci device)
  --cpu-overcommit N        Cores per physical core that VMs may be assigned (default: 2)
  --json                    Print {"node","free_mem_mb","free_cores"} instead of the node name
  -v, --verbose, --debug    Print one line per node on stderr: node | free_mem_mb | free_cores | studio_vms | gpu_busy | verdict
                            gpu_busy is true, false or unknown (a VM config could not be read)
  -k, --insecure            Disable SSL certificate verification (default: false)
  --secure                  Enable SSL certificate verification
  -h, --help                Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -H|--host)          PVE_HOST="$2"; shift 2 ;;
    -u|--user)          PVE_USER="$2"; shift 2 ;;
    -p|--password)      PVE_PASSWORD="$2"; shift 2 ;;
    --nodes)            NODES="$2"; shift 2 ;;
    --mem-mb)           MEM_MB="$2"; shift 2 ;;
    --cores)            CORES="$2"; shift 2 ;;
    --max-per-node)     MAX_PER_NODE="$2"; shift 2 ;;
    --name-prefix)      NAME_PREFIX="$2"; shift 2 ;;
    --reserve-mem-mb)   RESERVE_MEM_MB="$2"; shift 2 ;;
    --gpu)              GPU=true; shift ;;
    --cpu-overcommit)   CPU_OVERCOMMIT="$2"; shift 2 ;;
    --json)             JSON=true; shift ;;
    -v|--verbose|-d|--debug) VERBOSE="true"; shift ;;
    -k|--insecure)      INSECURE_SSL="true"; shift ;;
    --secure)           INSECURE_SSL="false"; shift ;;
    -h|--help)          usage; exit 0 ;;
    *)                  echo "Error: Unknown option '$1'" >&2; usage >&2; exit 1 ;;
  esac
done

for cmd in curl jq; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Error: Required binary '$cmd' is not installed." >&2
    exit 1
  fi
done

if [[ -z "${PVE_USER}" || -z "${PVE_PASSWORD}" ]]; then
  echo "Error: Missing credentials. Both -u/--user and -p/--password are required." >&2
  exit 1
fi
for opt in NODES MEM_MB CORES; do
  [[ -n "${!opt}" ]] || { echo "Error: --$(tr '[:upper:]_' '[:lower:]-' <<<"$opt") is required." >&2; exit 1; }
done
for opt in MEM_MB CORES MAX_PER_NODE RESERVE_MEM_MB CPU_OVERCOMMIT; do
  [[ "${!opt}" =~ ^[0-9]+$ ]] || { echo "Error: $opt must be a non-negative integer, got '${!opt}'." >&2; exit 1; }
done

CURL_ARGS=(-s -S)
if [[ "${INSECURE_SSL}" == "true" ]]; then
  CURL_ARGS+=(-k)
fi

# Authentication, as in select_gpu_free_node.sh: API token when the user has a '!', else a ticket
if [[ "${PVE_USER}" =~ ^[^@]+@[^!]+!.+$ ]]; then
  AUTH_HEADER="Authorization: PVEAPIToken=${PVE_USER}=${PVE_PASSWORD}"
else
  TICKET_RESPONSE=$(curl "${CURL_ARGS[@]}" \
    --data-urlencode "username=${PVE_USER}" \
    --data-urlencode "password=${PVE_PASSWORD}" \
    "${PVE_HOST}/api2/json/access/ticket" 2>/dev/null) || {
      echo "Error: Network failure connecting to Proxmox API at ${PVE_HOST}" >&2
      exit 1
  }
  PVE_TICKET=$(jq -r '.data.ticket // empty' <<<"$TICKET_RESPONSE" 2>/dev/null || true)
  if [[ -z "$PVE_TICKET" ]]; then
    echo "Error: Authentication failed for user '${PVE_USER}' at ${PVE_HOST}." >&2
    exit 1
  fi
  AUTH_HEADER="Cookie: PVEAuthCookie=${PVE_TICKET}"
fi

api_get() {
  curl "${CURL_ARGS[@]}" -H "$AUTH_HEADER" "${PVE_HOST}/api2/json$1"
}

RESOURCES_JSON=$(api_get "/cluster/resources" 2>/dev/null) || {
  echo "Error: Failed to read /cluster/resources at ${PVE_HOST}" >&2
  exit 1
}
if ! jq -e '.data | type == "array"' <<<"$RESOURCES_JSON" >/dev/null 2>&1; then
  echo "Error: Invalid /cluster/resources response from ${PVE_HOST}. Verify credentials and permissions." >&2
  exit 1
fi

# gpu_state <node>: true when a running VM on the node has a hostpci device (same check as select_gpu_free_node.sh),
# unknown when a running VM's config cannot be read and none has one, false otherwise
gpu_state() {
  local vmid cfg state=false
  for vmid in $(jq -r --arg n "$1" '.data[] | select(.type == "qemu" and .node == $n and .status == "running") | .vmid' <<<"$RESOURCES_JSON"); do
    if cfg=$(api_get "/nodes/$1/qemu/${vmid}/config" 2>/dev/null) && jq -e '.data | type == "object"' <<<"$cfg" >/dev/null 2>&1; then
      if jq -e '.data | keys | any(startswith("hostpci"))' <<<"$cfg" >/dev/null 2>&1; then
        echo true
        return 0
      fi
    else
      state=unknown
    fi
  done
  echo "$state"
}

best_node="" best_mem=-1 best_cores=0
IFS=',' read -ra candidates <<<"$NODES"
for node in "${candidates[@]}"; do
  # free_mem_mb free_cores studio_vms, or nothing when the node is offline or not in the cluster
  read -r free_mem free_cores studio_vms < <(jq -r --arg n "$node" --arg p "$NAME_PREFIX" --argjson oc "$CPU_OVERCOMMIT" '
    ($p | split(",")) as $ps
    | [.data[] | select(.type == "node" and .node == $n and .status == "online")][0] as $nd
    | if $nd == null then empty else
        [.data[] | select(.type == "qemu" and .node == $n)] as $vms
        | [$vms[] | select(.status == "running")] as $run
        | [ ((($nd.maxmem // 0) - ([$run[].maxmem // 0] | add // 0)) / 1048576 | floor),
            (($nd.maxcpu // 0) * $oc - ([$run[].maxcpu // 0] | add // 0)),
            ([$vms[] | (.name // "") as $nm | select($ps | any(. as $x | $nm | startswith($x)))] | length) ] | @tsv
      end' <<<"$RESOURCES_JSON") || true

  if [[ -z "${free_mem:-}" ]]; then
    [[ "$VERBOSE" == true ]] && echo "$node | - | - | - | - | offline" >&2
    continue
  fi
  gpu=""
  if [[ "$GPU" == true || "$RESERVE_MEM_MB" -gt 0 || "$VERBOSE" == true ]]; then gpu=$(gpu_state "$node"); fi
  if [[ "$gpu" == true ]]; then avail=$free_mem; else avail=$((free_mem - RESERVE_MEM_MB)); fi

  if (( studio_vms >= MAX_PER_NODE )); then verdict=at-cap
  elif [[ "$GPU" == true && ( "$gpu" == true || "$gpu" == unknown ) ]]; then verdict="gpu-busy"
  elif (( avail < MEM_MB )); then verdict=no-memory
  elif (( free_cores < CORES )); then verdict=no-cpu
  else
    verdict=fits
    if (( avail > best_mem )); then best_node=$node best_mem=$avail best_cores=$free_cores; fi
  fi
  [[ "$VERBOSE" == true ]] && echo "$node | $free_mem | $free_cores | $studio_vms | $gpu | $verdict" >&2
  unset free_mem free_cores studio_vms gpu
done

if [[ -z "$best_node" ]]; then
  echo "Error: no node fits ${MEM_MB} MiB and ${CORES} cores among [${NODES}] at ${PVE_HOST}." >&2
  exit 1
fi
[[ "$VERBOSE" == true ]] && echo "selected: $best_node" >&2
if [[ "$JSON" == true ]]; then
  jq -cn --arg n "$best_node" --argjson m "$best_mem" --argjson c "$best_cores" '{node: $n, free_mem_mb: $m, free_cores: $c}'
else
  echo "$best_node"
fi
