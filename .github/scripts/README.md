# GitHub Actions Scripts

This directory contains utility scripts used by GitHub Actions workflows.

## parse_docker_manifest.py

Parses Docker build matrix configuration for multi-image builds and generates release notes.

### Usage

**Parse matrix from manifest file:**
```bash
python3 parse_docker_manifest.py --manifest-file path/to/manifest.yaml
```

**Parse matrix from individual inputs:**
```bash
python3 parse_docker_manifest.py \
  --docker-file Dockerfile \
  --docker-image org/image-name \
  --platforms "linux/amd64,linux/arm64" \
  --public true \
  --snyk-check true
```

**Generate release notes (requires matrix parsing arguments and registry environment variables):**
```bash
python3 parse_docker_manifest.py \
  --manifest-file path/to/manifest.yaml \
  --version 1.2.3 \
  --release-notes-output release_notes.md
```

### Manifest File Format

```yaml
images:
  - name: image-1
    docker_file: docker/Dockerfile.image1
    docker_image: org/image-1
    public_image: org/public-image-1
    platforms: linux/amd64
    public: true
    snyk_check: true
    target: production
  - name: image-2
    docker_file: docker/Dockerfile.image2
    docker_image: org/image-2
    public_image: org/public-image-2
    platforms: linux/amd64,linux/arm64
    public: false
    snyk_check: false
    target: ""
```

### Outputs

The script writes to `$GITHUB_OUTPUT`:
- `is_matrix`: "true" if using manifest, "false" otherwise
- `matrix`: JSON-encoded build matrix for GitHub Actions
- `first_image`: Name of the first image (used for version bumping)
- `last_image`: Name of the last image (used for release creation)

The script also generates release notes based on the provided information:
- Creates a markdown file at the specified `--release-notes-output` path
- Contains formatted information about all Docker images in the build
- Includes version, registry URLs, platform details, and build configuration
- Designed to be uploaded as a GitHub Actions artifact and downloaded by the `create-release` job

### Workflow Integration

The script is used in two places in the Docker workflow:

1. **parse-matrix job**: Parses the manifest to generate the build matrix, and conditionally generates release notes template with version placeholder `{{VERSION}}`
2. **create-release job**: Downloads the artifact and uses sed to replace `{{VERSION}}` with the actual version from raise-version output

This approach ensures the script is only called once per workflow run, with simple text replacement handling the version substitution.

### Dependencies

- Python 3.7+
- PyYAML (`pip install pyyaml`)

## select_free_node.sh

Selects the Proxmox node with the most free memory that fits a VM, among a priority list of nodes of one cluster.
Free memory and cores count what the running VMs are assigned (`maxmem`, `maxcpu`), not their current use, so a VM
that is still booting already counts. Used by Studio Sanity (`MOV-AI/qa_platform_sanity_tests`) to place its
GPU-free VMs; `select_gpu_free_node.sh` does the same for GPU VMs.

```bash
bash select_free_node.sh -H https://marvin.mov.ai:8006 -u "$USER" -p "$PASSWORD" \
  --nodes marvin,kx-01,kx-02 --mem-mb 24576 --cores 8 \
  --max-per-node 1 --name-prefix studio- --reserve-mem-mb 51200 --json -v
```

- A node is skipped when it is offline, when it already holds `--max-per-node` VMs whose name starts with any prefix
  of `--name-prefix` (a comma list such as `sanity-,studio-`; any status, so a leftover VM blocks it), when its GPU is
  busy and `--gpu` is set, or when the VM does not fit.
- The GPU is busy when a running VM has a `hostpci` device. `--gpu` selects only a node whose GPU is free, for a GPU
  VM. `--reserve-mem-mb` is kept free on every node except one whose GPU is busy, so a GPU VM can still start there.
- The GPU state is `unknown` when a running VM's config cannot be read: with `--gpu` that node is busy, with the
  reserve the reserve applies. The config is read only for `--gpu`, a non-zero reserve or `-v`.
- Cores may be overcommitted (`--cpu-overcommit`, default 2); memory is not.
- Output: the node name, or with `--json` one line `{"node":…,"free_mem_mb":…,"free_cores":…}`. Exit 1 when no node
  fits or the API fails. `-v` prints one line per node on stderr:
  `node | free_mem_mb | free_cores | studio_vms | gpu_busy | verdict`, where `gpu_busy` is `true`, `false` or `unknown`
  and the verdict is `at-cap`, `gpu-busy`, `no-memory`, `no-cpu`, `fits` or `offline`.
- Tests: `bats .github/scripts/tests/select_free_node.bats` (curl stubbed, recorded `/cluster/resources`).
