#!/usr/bin/env bats

bats_require_minimum_version 1.5.0

# select_free_node.sh against a recorded /cluster/resources (fixtures/), with curl stubbed on PATH.

setup() {
  SCRIPT="$BATS_TEST_DIRNAME/../select_free_node.sh"
  FX="$BATS_TEST_DIRNAME/fixtures"
  BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$BIN"
  cat >"$BIN/curl" <<STUB
#!/usr/bin/env bash
url="\${*: -1}"
case "\$url" in
  */access/ticket) if [ -n "\${STUB_LOGIN_FAIL:-}" ]; then echo '{"data":null}'; else echo '{"data":{"ticket":"T"}}'; fi ;;
  */cluster/resources) cat "$FX/cluster_resources.json" ;;
  */nodes/kx-01/qemu/101/config) cat "$FX/vm_config_gpu.json" ;;
  */qemu/*/config) echo '{"data":{"cores":8}}' ;;
  *) echo "unexpected url \$url" >&2; exit 22 ;;
esac
STUB
  chmod +x "$BIN/curl"
  export PATH="$BIN:$PATH"
  unset STUB_LOGIN_FAIL
}

sel() { bash "$SCRIPT" -H https://pve.test:8006 -u ci@pve -p secretpw --mem-mb 24576 --cores 8 "$@"; }

@test "selects the node with the most available memory" {
  run --separate-stderr sel --nodes marvin,kx-01,kx-02 --max-per-node 2
  [ "$status" -eq 0 ]
  [ "$output" = marvin ]
}

@test "reserve applies only where the GPU is free" {
  run --separate-stderr sel --nodes kx-01,kx-02 --max-per-node 2 --reserve-mem-mb 51200
  [ "$status" -eq 0 ]
  [ "$output" = kx-01 ]
}

@test "a booting Studio VM counts by its assigned memory" {
  run --separate-stderr sel --nodes kx-02 --max-per-node 2 -v
  [ "$status" -eq 0 ]
  grep -E '^kx-02 \| 106496 \|' <<<"$stderr"
}

@test "Studio VMs of any status count toward the cap" {
  run --separate-stderr sel --nodes marvin,kx-01,kx-02 -v
  [ "$status" -eq 0 ]
  [ "$output" = kx-01 ]
  grep -E '^marvin \|.*\| at-cap$' <<<"$stderr"
  grep -E '^kx-02 \|.*\| at-cap$' <<<"$stderr"
}

@test "offline or unknown nodes are never selected" {
  run --separate-stderr sel --nodes bb-8,nope -v
  [ "$status" -eq 1 ]
  grep -E '^bb-8 \|.*\| offline$' <<<"$stderr"
  grep -E '^nope \|.*\| offline$' <<<"$stderr"
}

@test "no node fits exits 1 with a message" {
  run --separate-stderr sel --nodes marvin,kx-01,kx-02 --mem-mb 999999
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"no node fits"* ]]
}

@test "--json prints node, free_mem_mb and free_cores" {
  run --separate-stderr sel --nodes kx-01 --json
  [ "$status" -eq 0 ]
  jq -e '.node == "kx-01" and .free_mem_mb == 79872 and .free_cores == 48' <<<"$output"
}

@test "login failure exits 1 and never prints the password" {
  STUB_LOGIN_FAIL=1 run sel --nodes kx-01 -v
  [ "$status" -eq 1 ]
  [[ "$output" != *secretpw* ]]
}
