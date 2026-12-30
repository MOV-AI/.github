<!-- Keep a Changelog: https://keepachangelog.com/en/1.0.0/ -->
# Changelog

All notable changes to this repository will be documented in this file.

## [v3] - 2026-12-30
### Added
- N/A

### Changed
- N/A

### Fixed
- `ros-workflow.yml`: the generated release notes start from the highest released version below the new one. GitHub often compared with a much older tag, so the notes listed pull requests of earlier releases again (DP-2112).

### Removed
- N/A

---

## [v3] - 2026-12-09
### Added
- `rust-test-workflow.yml`: `registry` input and `registry_user` / `registry_password` secrets. When `registry` is set, the `rust` job logs in to it before the tests, so Testcontainers can pull private images (MPP-429).

### Changed
- N/A

### Fixed
- N/A

### Removed
- N/A

---

## [v3] - 2026-11-30
### Added
- `ros-workflow.yml`: `wheel_packages` input, the Python wheels to build and publish: `all` (default, every ROS package with a `setup.py`), a comma-separated list of package directories relative to the repository root (for example `movai_task_manager,src/foo`), or `''` for none. A listed directory without a `setup.py` fails the build (BP-1858).

### Changed
- N/A

### Fixed
- `ros-workflow.yml`: wheels of ROS packages more than one directory below the repository root are copied to the root `artifacts/` folder, so they are now published (BP-1858).

### Removed
- N/A

---

## [v3] - 2026-11-18
### Added
- N/A

### Changed
- `infra-recreation.yml`: the Metaplanner (MPP) runners also get `libssl-dev` and `pkg-config` from cloud-init, which the Rust builds need, so the nightly rebuild no longer leaves them to the first job of the day (MPP-346).
- `rust-test-workflow.yml`: on a self-hosted runner, the `rust` and `sonar` jobs put `~/.cargo/bin` on PATH when rustup is already there, so setup-rust-toolchain uses it instead of downloading the rustup installer on every job (MPP-346).

### Fixed
- N/A

### Removed
- N/A

---

## [v3] - 2026-11-17
### Added
- `rust-test-workflow.yml`: `system_packages` input, the apt packages a build needs (for example `libssl-dev pkg-config`), installed only when missing, for self-hosted runners whose image lacks them (MPP-346).
- `rust-test-workflow.yml`: on a self-hosted runner, which is not thrown away after a job, every job empties the workspace before its checkout; at the end the `rust` job removes Testcontainers containers and networks older than 2 hours and, except on push events (when the cache is saved), empties the checkout again (MPP-346).
- `infrastructure-setup` / `infrastructure-teardown` composite actions, new inputs (MPP-274):
  - `name_prefix` (default `sanity`): first part of the VM names and of the Terraform state key.
  - `fleet_peer_nr` (default `0`): number of fleet peer VMs to create besides the manager.
  - `fleet_peer_name_prefix`: prefix for peer VM names; defaults to `<manager name>-worker`.
  - `enable_traefik_exposure` (default `false`): expose the VM through Traefik (`hel0` only).
  - `provision_infra_env_file`: override the tfvars file derived from the cluster node.
- `infrastructure-setup`: `peer_ips` output, and a step that waits for cloud-init on each peer.
- `infra-recreation.yml`: Metaplanner (MPP) runner pool. New optional input `INFRA_MPP_CONFIGURATION`
  (runners per node, default `{"hel0": 0,"hel1": 0}`). Runners use the `gh_runner` profile and the
  labels `metaplanner-runner` and `metaplanner-runner-<node>`.

### Changed
- `infrastructure-setup` / `infrastructure-teardown`: the Terraform state key is now
  `<cluster_node>-<name_prefix>-<manager name>.tfstate` (unchanged with the default `name_prefix`).
  Pass the same inputs to setup and teardown, or teardown reads a different state.
- `fleet_peer_name_prefix`, `fleet_peer_nr` and `enable_traefik_exposure` are read through `env:`
  instead of being inserted into the shell scripts; `fleet_peer_name_prefix` is sanitized and cut
  to 59 characters.
- `service-py-deb-workflow`: `refresh_source` now defaults to `'false'`; the RefreshSource
  autoupdate runs only when a caller passes `'true'`, and never on pull requests labelled
  `no-autoupdate` (DP-2293).
- `service-py-deb-workflow` / `Package-Test`: with `test_tier: quick` only the jammy leg runs; the
  noble leg and the rocky8 clean-install leg run with `test_tier: full` only. `Package-Test-Rpm`
  still runs in both tiers (DP-2293).

### Fixed
- `integration-robotic-stack-tests.yml`: the project ROS 2 packages (`type: ros2`, `distro: humble`) are installed in
  ros2-workspace; before, only a noetic list was installed in ros1-workspace, and a wrong manifest entry put
  `ros-humble-*` packages in it (DP-2209). A new step, "Remote - Check and list project ROS packages", fails when a
  `ros-<distro>-*` entry of the project manifest has a `distro` or `type` that does not match its name, and lists the
  ROS 2 packages. The check is the `integration-pipeline` command `check_ros_package_placement`, so ci-tools is now
  `4.2.0.11`. When ros2-workspace is not running, the job warns which packages were not installed.
- `integration-robotic-stack-tests.yml`: brings in the changes made on `hotfix/robotic-tests-failing` after #617:
  ci-tools `4.2.0.10` (now `4.2.0.11`, see above), the `REGISTRY` jq quoting fix, the orchestrator and ros1-workspace feature flags, and the robot
  stop before restart.
- `integration-build-platform.yml`: calls `integration-robotic-stack-tests.yml@v3` again instead of
  `@hotfix/robotic-tests-failing` (reverts the reference set in #617).
- `service-py-deb-workflow` / `Package-Test`: `apt-get` times out each request after 30 s and
  retries 3 times, instead of hanging on a stalled mirror until the job timeout (DP-2293).

### Removed
- N/A

---

## [v3] - 2026-10-31
### Added
- N/A

### Changed
- `infra-recreation.yml`: `PROVISION_INFRA_VERSION` bumped to `0.1.0-3`.
- `infra-recreation.yml`: Provision jobs run `terraform apply` with `-parallelism=2`
  (`PROVISION_TF_PARALLELISM`) to limit concurrent Proxmox operations (DP-2134).
- `infra-recreation.yml`: `terraform apply` and `terraform destroy` are retried up to 3 times,
  60 s apart (`PROVISION_TF_ATTEMPTS`, `PROVISION_TF_RETRY_DELAY`), with a warning annotation
  per failed attempt, to absorb transient Proxmox errors (DP-2134).

### Fixed
- `infra-recreation.yml`: each Destroy job unregisters its GitHub runners through the API right
  after `terraform destroy` (`devops-tf-bpg-runners` `scripts/unregister-runners.sh`), so
  destroyed runners no longer pile up as offline runners in the org (DP-1801).

### Removed
- N/A

---

## [v3] - 2026-09-15
### Added
- `rust-test-workflow.yml`: shared white-box stage for Rust repositories — rustfmt, clippy with
  SARIF upload to code scanning, unit tests, optional Docker-backed component tests, coverage in
  lcov or cobertura, and the SonarCloud quality gate. Scoped to testing only; build, versioning
  and publishing stay in the consuming repository.
- `working_directories` input on `rust-test-workflow.yml`: a JSON list of crate directories,
  each tested in its own matrix leg, for repositories of independent crates with no root
  workspace. Sonar runs once, in its own job, over the coverage of every leg.
- `report` job on `rust-test-workflow.yml`: one table of every crate's format, test and coverage
  results with the failing tests listed, in the run summary and as a single pull-request
  comment updated on each push.
- `clippy_sarif` input on `rust-test-workflow.yml`: run clippy without the SARIF upload, for
  repositories without Code Security; the results table gains a Clippy column with a count.
- `rust-test-workflow.yml` installs `llvm-tools-preview` itself.
- `component_test_filters` input on `rust-test-workflow.yml`: cargo-nextest filter expressions
  for the component pass, keyed by working directory, to leave out one suite without turning
  off every `tests/` target.
- `test_filter` input on `rust-test-workflow.yml`: a cargo-nextest filter expression, the
  equivalent of `cargo test -- --skip <pattern>` for repositories that exclude a class of
  tests from the main run.
- `test_tier` input on `service-py-deb-workflow.yml`: `quick` or `full` (default `full`). `quick`
  runs `-m "not liverobot or smoke"` under a 20-minute cap in `Package-Test` and
  `Package-Test-Rpm`; `full` keeps the previous selection and a 90-minute cap. Other values fail
  the leg.
- `service-py-deb-workflow.yml` sets `fail-fast: false` on the `Package-Test` matrix, so one distro's
  failure no longer cancels the other legs. Every consumer inherits this without opting in.
- `refresh_source` input on `service-py-deb-workflow.yml` (default `'true'`, so existing consumers
  are unchanged): `'false'` skips the `RefreshSource` job. On a push event the auto-update action
  merges the pushed branch into every open pull request based on it, so callers triggered by push
  to a shared branch such as `dev` should pass `'false'`.
- Documentation for `Rust Tests and Coverage` in README.md and docs/workflows.md.

### Changed
- N/A

### Fixed
- N/A

### Removed
- N/A

---

## [v3] - 2026-03-27
### Added
- Support for multiple ROS distros (Noetic and Humble) in `ros-workflow.yml` with dynamic Docker image selection based on distro
- New input parameter `test_publish_repo` for `ros-workflow.yml` to specify the repository name for testing builds (defaults to `ppa-testing`)
- Comprehensive documentation for `Build and Pack ROS Packages` workflow in README.md with detailed parameter descriptions and usage examples

### Changed
- Enhanced ros-workflow documentation to include full input/output specifications and workflow stages

### Fixed
- N/A

### Removed
- N/A

---

## [v3] - 2025-08-04
### Added
- Initial version of shared workflows for MOV.AI projects.
- `service-py-deb-workflow`: Build, package, and test movai-service for Debian and RPM.
- `publish-to-nexus`: Composite action to publish artifacts to Nexus (Debian/RPM).

### Changed
- Documentation improvements in README.md.

### Fixed
- N/A

### Removed
- N/A

---
Older changes and details can be found in previous branches or releases.
