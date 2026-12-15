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

# Names the v3 actions gave before infra_names.sh, for the inputs other callers send (expected values from v3)
@test "same names as v3: qa_metaplanner_tests inputs (no repos, own peer prefix)" {
  run -0 names NAME_PREFIX=mpp PLATFORM_REPO=none PROJECT_REPO=none PROJECT_VERSION=none CLUSTER_NODE=kx-01 \
    FLEET_PEER_NAME_PREFIX=mpp-dev-env-member
  [ "$(get simul_prefix)" = "mpp-kx-01" ]
  [ "$(get name_prefix)" = "mpp" ]
  [ "$(get peer_prefix)" = "mpp-dev-env-member" ]
}

@test "same names as v3: mixed case, dots, slashes and underscores are sanitised" {
  run -0 names NAME_PREFIX=MPP_Env.Test/1 PLATFORM_REPO=EE-Project-Platform PLATFORM_VERSION=3.0.1.43_rc \
    PROJECT_REPO=none PROJECT_VERSION=none CLUSTER_NODE=Hel0
  [ "$(get simul_prefix)" = "mpp-env-test-1-platform-3-0-1-43-rc-hel0" ]
  [ "$(get name_prefix)" = "mpp-env-test-1" ]
  [ "$(get peer_prefix)" = "mpp-env-test-1-platform-3-0-1-43-rc-hel0-worker" ]
}

@test "same names as v3: a long name is cut at 63 characters, the peer prefix at 52 + -worker" {
  run -0 names NAME_PREFIX=a-very-long-name-prefix-for-testing-truncation PLATFORM_REPO=ee-project-platform \
    PLATFORM_VERSION=3.0.1-43-with-a-long-suffix-too PROJECT_REPO=none CLUSTER_NODE=kx-02
  [ "$(get simul_prefix)" = "a-very-long-name-prefix-for-testing-truncation-platform-3-0-1-4" ]
  [ "$(get peer_prefix)" = "a-very-long-name-prefix-for-testing-truncation-platf-worker" ]
}

@test "same names as v3: an empty name prefix is sanity" {
  run -0 names NAME_PREFIX= PLATFORM_REPO=none PROJECT_REPO=none CLUSTER_NODE=bb-9
  [ "$(get simul_prefix)" = "sanity-bb-9" ]
  [ "$(get name_prefix)" = "sanity" ]
  [ "$(get peer_prefix)" = "sanity-bb-9-worker" ]
}
