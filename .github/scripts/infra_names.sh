#!/usr/bin/env bash
set -euo pipefail

# Compute the VM and Terraform names of the infrastructure actions. Inputs come from the environment only.
# Prints key=value lines (simul_prefix, name_prefix, peer_prefix) for $GITHUB_OUTPUT.
# VM_NAME, when set, replaces the composed name and is not cut: the caller keeps it at 63 characters or less.

sanitize() {
  echo "$1" | sed 's/\./-/g' | sed 's/\//-/g' | sed 's/_/-/g' | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9-]/-/g' | sed 's/-\{2,\}/-/g' | sed 's/^-//;s/-$//'
}

name_prefix="$(sanitize "${NAME_PREFIX-}")"
name_prefix="${name_prefix:-sanity}"

if [[ -n "${VM_NAME-}" ]]; then
  simul_prefix="$(sanitize "$VM_NAME")"
  if [[ -z "$simul_prefix" ]]; then
    echo "VM_NAME '$VM_NAME' has no usable characters" >&2
    exit 1
  fi
else
  platform_version="$(sanitize "${PLATFORM_VERSION-}")"
  project_version="$(sanitize "${PROJECT_VERSION-}")"
  cluster_node="$(sanitize "${CLUSTER_NODE-}")"
  platform_repo_raw="$(echo "${PLATFORM_REPO-}" | tr '[:upper:]' '[:lower:]' | xargs)"
  project_repo_raw="$(echo "${PROJECT_REPO-}" | tr '[:upper:]' '[:lower:]' | xargs)"
  name_parts=("$name_prefix")

  if [[ "$platform_repo_raw" != "none" ]]; then
    name_parts+=("platform")
    if [[ -n "$platform_version" && "$platform_version" != "none" ]]; then
      name_parts+=("$platform_version")
    fi
  elif [[ "$project_repo_raw" != "none" ]]; then
    name_parts+=("project")
    if [[ -n "$project_version" && "$project_version" != "none" ]]; then
      name_parts+=("$project_version")
    fi
  fi

  name_parts+=("$cluster_node")
  simul_prefix="$(printf '%s-' "${name_parts[@]}" | sed 's/-$//')"
  simul_prefix="${simul_prefix:0:63}"
  simul_prefix="$(echo "$simul_prefix" | sed 's/^-//;s/-$//')"
fi

# Peer names are <prefix><n> and share the 63 character limit, so leave room for the suffix and a number
peer_prefix="$(sanitize "${FLEET_PEER_NAME_PREFIX-}")"
peer_prefix="${peer_prefix:0:59}"
if [[ -z "$peer_prefix" ]]; then
  peer_base="${simul_prefix:0:52}"
  peer_prefix="${peer_base%-}-worker"
fi

echo "simul_prefix=${simul_prefix}"
echo "name_prefix=${name_prefix}"
echo "peer_prefix=${peer_prefix}"
