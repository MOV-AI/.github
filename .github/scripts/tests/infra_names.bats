#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

# infra_names.sh: name outputs of the infrastructure actions, from the environment only.

setup() {
  SCRIPT="$BATS_TEST_DIRNAME/../infra_names.sh"
}

names() { env -i PATH="$PATH" "$@" bash "$SCRIPT"; }
get() { grep "^$1=" <<<"$output" | cut -d= -f2-; }

@test "today's platform name" {
  run -0 names NAME_PREFIX=sanity PLATFORM_REPO=ee-project-platform PLATFORM_VERSION=3.0.1-23 \
    PROJECT_REPO=project-hik CLUSTER_NODE=mary
  [ "$(get simul_prefix)" = "sanity-platform-3-0-1-23-mary" ]
}

@test "today's project name" {
  run -0 names NAME_PREFIX=studio-123 PLATFORM_REPO=none PROJECT_REPO=project-hik \
    PROJECT_VERSION=4.0.0-9 CLUSTER_NODE=kx-01
  [ "$(get simul_prefix)" = "studio-123-project-4-0-0-9-kx-01" ]
}

@test "default peer prefix" {
  run -0 names NAME_PREFIX=sanity PLATFORM_REPO=ee-project-platform PLATFORM_VERSION=3.0.1-23 \
    PROJECT_REPO=project-hik CLUSTER_NODE=mary
  [ "$(get peer_prefix)" = "sanity-platform-3-0-1-23-mary-worker" ]
}

@test "vm_name replaces the composed name" {
  run -0 names NAME_PREFIX=sanity PLATFORM_REPO=none PROJECT_REPO=project-hik \
    PROJECT_VERSION=4.0.0-9 CLUSTER_NODE=kx-01 VM_NAME=qa-studio-4-0-0-8-hik-4-0-0-9-kx-01
  [ "$(get simul_prefix)" = "qa-studio-4-0-0-8-hik-4-0-0-9-kx-01" ]
}

@test "vm_name is not cut" {
  vm="qa-$(printf 'a%.0s' {1..60})"
  [ "${#vm}" -eq 63 ]
  run -0 names NAME_PREFIX=sanity CLUSTER_NODE=kx-01 VM_NAME="$vm"
  [ "$(get simul_prefix)" = "$vm" ]
}
