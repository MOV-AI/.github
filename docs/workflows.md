# Shared Workflows Documentation

Detailed specifications and examples for all shared GitHub Actions workflows in MOV.AI.

## Table of Contents
1. [Build Docker Images](#build-docker-images)
2. [Build and Pack ROS Packages](#build-and-pack-ros-packages)
3. [Rust Tests and Coverage](#rust-tests-and-coverage)
4. [Quick Reference](#quick-reference)

---

## Build Docker Images

Performs static analysis (Hadolint), builds Docker images for single or multiple platforms, optionally runs Snyk security scans, auto-increments versions, and publishes registries with optional release creation. Supports matrix builds via YAML manifest to build multiple images in parallel with individual configurations, or single-image builds using direct input parameters.

**Inputs:**

| Input | Type | Default | Description |
|-------|------|---------|-------------|
| `docker_file` | string | - | Path to the Dockerfile used for build |
| `docker_image` | string | - | Image name in format `<directory>/<name>` |
| `manifest_file` | string | - | Path to YAML manifest for multi-image builds |
| `build_args` | string | - | Comma-separated list of build arguments |
| `platforms` | string | `linux/amd64` | Comma-separated list of platforms to build |
| `version` | string | `auto` | Version tag; `auto` to auto-increment on deploy |
| `deploy` | boolean | `false` | Enable image push to registries |
| `push_latest` | boolean | `false` | Override `latest` tag on push |
| `docker_registry` | string | `registry.cloud.mov.ai` | Primary registry for push |
| `public` | boolean | `false` | Enable secondary public registry push |
| `public_registry` | string | `pubregistry.aws.cloud.mov.ai` | AWS public registry for push |
| `github_registry` | string | `ghcr.io/mov-ai` | GitHub registry for push |
| `public_image` | string | - | Image name for public registries |
| `snyk_check` | boolean | `false` | Enable Snyk security scanning |
| `download_artifact` | boolean | `false` | Download build artifacts before build |
| `download_artifact_name` | string | `artifacts` | Artifact name to download |
| `download_artifact_path` | string | `./dist` | Path where artifact is downloaded |
| `target` | string | - | Docker build target stage |
| `create_release` | boolean | `false` | Create GitHub Release with metadata |

**Manifest File Format:**
```yaml
images:
  - name: image1
    docker_file: docker/Dockerfile-1
    docker_image: ci/app-1
    public_image: app-1
    platforms: linux/amd64,linux/arm64
    public: true
    snyk_check: true
    target: production
  - name: image2
    docker_file: docker/Dockerfile-2
    docker_image: ci/app-2
    public_image: app-2
    platforms: linux/amd64
    public: false
    snyk_check: false
    target: ""
```

**Required Secrets:**
- `registry_user`: Private registry username
- `registry_password`: Private registry password
- `pub_registry_user`: (Optional) AWS public registry username
- `pub_registry_password`: (Optional) AWS public registry password
- `github_registry_user`: (Optional) GitHub registry username
- `github_registry_password`: (Optional) GitHub registry password
- `snyk_token`: (Optional) Snyk API token for security scanning
- `commit_user`: (Optional) Git user for version bumps
- `commit_mail`: (Optional) Git email for version bumps
- `commit_token`: (Optional) Git token for pushing version bumps and releases

---

## Build and Pack ROS Packages

Builds, packages, and publishes ROS packages (Debian distributions) for the MOV.AI platform. Supports both ROS 1 (Noetic) and ROS 2 (Humble) distributions. This workflow handles building with different build modes (debug/release), running tests, and publishing to Nexus repositories.

**Inputs:**

| Input | Type | Default | Description |
|-------|------|---------|-------------|
| `ros_distro` | string | - | **Required.** ROS distribution(s) JSON array. E.g. `["humble"]` or `["noetic"]`, or `["humble", "noetic"]` for future multi-distro builds |
| `deploy` | string | `false` | Whether to deploy/publish artifacts to repositories |
| `release` | string | `false` | Whether to perform a production release (publishes to prod repositories) |
| `install_test` | boolean | `false` | Whether to run package installation tests |
| `run_stack_tests` | boolean | `false` | Whether to run stack-level integration tests |
| `prod_publish_repos` | string | `["ppa-main"]` | JSON array of production repository names to publish releases to |
| `test_publish_repo` | string | `ppa-testing` | Repository name for testing builds (used during development/testing phase) |
| `build_modes` | string | `["release"]` | JSON array of build modes. E.g. `["release"]`, `["debug"]`, or `["debug", "release"]` |
| `MOBROS_VERSION` | string | `2.1.1.2` | Version of Mobros build tool to use |
| `MOBTEST_VERSION` | string | `0.0.6.1` | Version of Mobtest tool to use for test validation |
| `ROS_BUILDTOOLS_TAG` | string | `v2.1.3` | Docker image tag for ROS build tools |
| `FLOW_INITIATOR_TAG` | string | `4.10.1.1` | Docker image tag for Flow Initiator (ROS 1 static analysis) |
| `INSTALL_CONFLICT_HANDLING` | string | `` | Additional packages to pass for handling installation conflicts |
| `handle_submodules_on_deploy` | string | `true` | Whether to recursively update Git submodules during deployment |
| `wheel_packages` | string | `all` | Python wheels to build and publish to PyPI Experimental (and PyPI Integration on deploy): `all` (every ROS package, i.e. directory with a `package.xml`, that has a `setup.py`), a comma-separated list of directories with a `setup.py`, relative to the repository root (e.g. `movai_task_manager,src/foo`; no `package.xml` needed), or `''` to build none |
| `propagate_to_projects` | boolean | `false` | Whether to propagate the release to dependent projects |
| `run_catkin_tests` | boolean | `true` | Whether to run catkin tests during build (ROS 1 only) |
| `cluster` | string | `mary` | Cluster name for stack tests |
| `debug_component_tests_keep_alive` | boolean | `false` | Keep test environment alive for debugging on failure |
| `component_name` | string | - | Component name for stack tests |
| `vs_product_name` | string | - | Product name for stack tests |
| `vs_product_version_pattern` | string | - | Product version pattern for stack tests |
| `test_repo_name` | string | - | Test repository name |
| `test_version` | string | - | Test version |
| `test_set` | string | - | Test set name for stack tests |

**Required Secrets:**
- `auto_commit_user`: Git username for automatic version bumps
- `auto_commit_mail`: Git email for automatic version bumps
- `auto_commit_pwd`: Git token/password for automatic commits
- `registry_user`: Docker registry username
- `registry_password`: Docker registry password
- `nexus_publisher_user`: Nexus repository username
- `nexus_publisher_password`: Nexus repository password
- `aws_sqs_rosdep_access_key`: AWS access key for rosdep publishing
- `aws_sqs_rosdep_secret_access_key`: AWS secret key for rosdep publishing
- `gh_token`: GitHub token for release creation
- `sonar_token`: SonarQube token for code analysis

**Optional Secrets:**
- `aws_access_key_id`: AWS access key for additional cloud operations
- `aws_secret_access_key`: AWS secret key for additional cloud operations
- `proxmox_ve_sim_username`: Proxmox VE username for simulation environment
- `proxmox_ve_sim_password`: Proxmox VE password for simulation environment
- `ssh_priv_key`: SSH private key for additional deployments
- `slack_token_id`: Slack token for notifications

**Workflow Stages:**

1. **Check-static-analysis-config**: Validates static analysis configuration and determines distro-specific settings
2. **Static-analysis**: Runs pre-commit hooks and linting checks
3. **Build**: Builds packages in specified build modes using appropriate Docker image per distro
4. **Package-Install-Test**: Tests package installation and validates with Mobtest
5. **Package-Stack-Tests**: Runs integration tests (if enabled)
6. **Publish**: Publishes built packages to test repository (when `deploy=true`)
7. **Release**: Publishes packages to production repository (when `release=true`)

**Example Usage:**

```yaml
jobs:
  build-and-pack:
    uses: MOV-AI/.github/.github/workflows/ros-workflow.yml@v3
    with:
      ros_distro: '["humble"]'
      deploy: 'true'
      install_test: true
      build_modes: '["release"]'
      test_publish_repo: 'ppa-testing'
    secrets: inherit
```

---

## Rust Tests and Coverage

Runs the white-box stage for a Rust repository: format check, clippy, unit tests, optional
Docker-backed component tests, coverage, and the SonarCloud quality gate.

The scope stops there on purpose. It does not build release binaries, raise versions,
publish to Nexus or cut releases, because that is where Rust repositories genuinely
differ — one ships musl binaries and a Python wheel, another ships container images.
Keep those stages in the consuming repository.

**Inputs:**

| Input | Type | Default | Description |
|-------|------|---------|-------------|
| `runner_label` | string | `ubuntu-24.04` | Runner label |
| `working_directories` | string | `["."]` | JSON list of directories that each hold a `Cargo.toml`, e.g. `["backend", "orderManagement"]`. Each is tested in its own matrix leg. For a repository of independent crates; a Cargo workspace keeps the default and sets `packages: --workspace` |
| `packages` | string | - | Cargo package selection, e.g. `--workspace` or `-p my-crate`. A virtual workspace manifest needs `--workspace` |
| `unit_test_args` | string | `--lib --bins` | Target selection for the unit tier. The default excludes `tests/`, where Docker- or network-dependent tests usually live. Pass an empty string when `tests/` is hermetic |
| `test_filter` | string | - | A cargo-nextest filter expression appended to the unit run, e.g. `not test(regression)`. This is the nextest equivalent of `cargo test -- --skip <pattern>`; nextest has no `--skip`, it filters by expression |
| `component_tests` | boolean | `false` | Run a second pass over `tests/` with a longer slow-test timeout. Requires a Docker daemon |
| `component_test_filters` | string | `{}` | JSON object of cargo-nextest filter expressions for the component pass, keyed by working directory, e.g. `{"backend": "not binary(needs_a_local_image)"}`, to leave out one suite a hosted runner cannot run while every other `tests/` target still runs. Per directory because nextest rejects a binary or package matcher that matches nothing in the crate; a directory with no entry runs unfiltered |
| `registry` | string | - | Container registry to log in to before the tests, e.g. `registry.cloud.mov.ai`, for tests that pull private images through Testcontainers. Needs the `registry_user` and `registry_password` secrets. Empty: no login |
| `component_test_threads` | number | `2` | Concurrency for the component pass. Several database containers plus an identity provider will exhaust a 4 GB hosted runner at full parallelism |
| `install_protoc` | boolean | `false` | Install `protobuf-compiler` from apt. Leave `false` when `build.rs` uses `protoc-bin-vendored` |
| `system_packages` | string | - | Space-separated apt packages the build needs, e.g. `libssl-dev pkg-config`. Only the missing ones are installed, with `sudo`. Hosted images carry most; self-hosted runners may not |
| `build_warnings` | string | `warn` | Passed to `setup-rust-toolchain`, which sets `CARGO_BUILD_WARNINGS`. That action defaults to `deny`; this defaults to `warn` so adopting the workflow does not immediately fail a repository with an existing warning backlog |
| `clippy` | boolean | `true` | Run clippy |
| `clippy_sarif` | boolean | `true` | Upload clippy findings to code scanning as SARIF. Needs Code Security on a private or internal repository; with `false`, findings stay in the job log and the results table, with a count per crate |
| `clippy_blocking` | boolean | `false` | When `false`, findings upload to code scanning as SARIF and the job does not fail. This is how a repository measures its backlog before committing to it |
| `coverage_format` | string | `lcov` | `lcov` or `cobertura` |
| `sonar` | boolean | `true` | Run the SonarCloud scan |
| `sonar_args` | string | - | Extra `-D` flags. Prefer a `sonar-project.properties` file in the consuming repository. The organization (`mov-ai`), the project key (`<owner>_<repo>`), the coverage report paths and the quality-gate wait are set automatically; a flag here overrides them |

**Optional Secrets:**
- `sonar_token`: SonarCloud token. Required when `sonar` is enabled.
- `registry_user`, `registry_password`: login for `registry`. Required when `registry` is set.

**Workflow Stages:**

Job `rust`, one matrix leg per entry in `working_directories`, all run in that directory:

1. **Checkout**
2. **Install protoc and system packages**: `protobuf-compiler` only when `install_protoc` is enabled, then the packages of `system_packages` that are not installed yet
3. **Setup toolchain**: Installs whatever `rust-toolchain.toml` declares and restores the cargo cache for that directory
4. **Registry login**: only when `registry` is set; logged out again when the job ends
5. **Format**: `cargo fmt --all --check`
6. **Clippy**: Uploads SARIF to code scanning, one category per leg; blocking or advisory per `clippy_blocking`
7. **Unit tests**: Coverage over `--lib --bins` by default, narrowed to the targets the crate has (a binary-only crate gets `--bins`). A crate with no unit tests passes with a warning
8. **Doc tests**: Skipped for a crate with no library target
9. **Component tests**: Second coverage pass over `tests/` when enabled
10. **Coverage artifact**: `rust-coverage-<dir>`
11. **Result**: `rust-result-<dir>`, a small JSON with each step's outcome, nextest's test counts, the names of failing tests and the line coverage

The test steps still run when formatting fails, so one push reports every problem.

Job `sonar`, once, after every leg passes:

1. **Checkout**: Full history (`fetch-depth: 0`), which SonarCloud needs for new-code blame
2. **Coverage**: Downloads every leg's report and passes them all as `sonar.rust.lcov.reportPaths` (or `sonar.rust.cobertura.reportPaths`)
3. **Sonar**: Creates the project if absent, disables Automatic Analysis, scans, waits on the quality gate

Job `report`, once, even when a leg failed:

1. **Table**: One row per crate — format, unit tests (passed / failed), doc tests, component tests, coverage — then a **To fix** list with each failing test and each crate to reformat, and the SonarCloud result. Written to the run summary.
2. **Pull-request comment**: The same table as one comment, updated on every push instead of adding a new one. On a pull request from a fork the token is read-only; the table is then only in the run summary.

**Notes:**

- Rust analysis in SonarCloud runs only in CI and needs `cargo` on `PATH`. Automatic Analysis
  must stay disabled, which the bootstrap step handles.
- Sonar runs once per call, never per matrix leg: one scan per leg would overwrite the previous
  one on the same project. The coverage report paths are set by the workflow; do not set
  `sonar.rust.*.reportPaths` in `sonar-project.properties` as well.
- `clippy` uploads to GitHub code scanning, which needs Code Security on a private or internal
  repository. Without it, set `clippy_sarif: false`: clippy still runs, and its findings appear
  in the job log and in the results table.
- `llvm-tools-preview`, which `cargo-llvm-cov` needs, is installed by the workflow. A
  repository's `rust-toolchain.toml` does not need to list it.
- The caller must grant the permissions the jobs request, because a called workflow cannot be
  given more than its caller: `contents: read`, `security-events: write` (clippy SARIF) and
  `pull-requests: write` (the results comment).
- On a self-hosted runner (`runner_label` set to one), which is not thrown away after a job, every job empties the workspace before its checkout. At the end, the `rust` job removes Testcontainers containers and networks older than 2 hours, which only a killed test leaves behind, and empties the checkout with its `target/` directories and coverage files, except on push events: the cache is saved after that step and needs `target/`, and the next job empties it first. Toolchains and download caches stay, and when rustup is already in `~/.cargo/bin` the `rust` and `sonar` jobs put that folder on PATH, so setup-rust-toolchain does not download the rustup installer again. Hosted runners skip these steps.
- The cache is written only on `push` events. Without that, every pull-request branch writes
  its own multi-gigabyte entry, the 10 GB repository cache limit starts evicting, and the
  cache silently stops helping.

**Example Usage:**

```yaml
jobs:
  rust:
    uses: MOV-AI/.github/.github/workflows/rust-test-workflow.yml@v3
    with:
      packages: '--workspace'
      component_tests: true
      build_warnings: warn
      clippy_blocking: false
    secrets:
      sonar_token: ${{ secrets.SONAR_TOKEN }}
```

A repository of independent crates, with no root workspace:

```yaml
jobs:
  rust:
    uses: MOV-AI/.github/.github/workflows/rust-test-workflow.yml@v3
    with:
      working_directories: '["backend", "orderManagement", "order-contract"]'
      component_tests: true
    secrets:
      sonar_token: ${{ secrets.SONAR_TOKEN }}
```

---

## Quick Reference

### Common Workflow Patterns

**Single Docker Build:**
```yaml
- uses: MOV-AI/.github/.github/workflows/docker-workflow.yml@v3
  with:
    docker_file: Dockerfile
    docker_image: myapp/myservice
    platforms: linux/amd64,linux/arm64
    deploy: true
```

**ROS Package Build and Test:**
```yaml
- uses: MOV-AI/.github/.github/workflows/ros-workflow.yml@v3
  with:
    ros_distro: '["humble"]'
    install_test: true
    deploy: false
  secrets: inherit
```

**Rust White-Box Stage:**
```yaml
- uses: MOV-AI/.github/.github/workflows/rust-test-workflow.yml@v3
  with:
    packages: '--workspace'
    component_tests: true
  secrets:
    sonar_token: ${{ secrets.SONAR_TOKEN }}
```

**Release to Production:**
```yaml
- uses: MOV-AI/.github/.github/workflows/ros-workflow.yml@v3
  with:
    ros_distro: '["humble"]'
    release: 'true'
    prod_publish_repos: '["ppa-main"]'
  secrets: inherit
```

---

For more information, see the [main README](../README.md) or open a GitHub issue.
