#!/bin/bash
set -euo pipefail
TEST_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../lib/common.sh
source "${TEST_ROOT}/lib/common.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT

atrust_build_context_hash() { printf 'new-fingerprint\n'; }
mock_label=new-fingerprint
docker_ctx() { printf '%s\n' "${mock_label}"; }
docker-buildx() { printf 'build\n' >>"${TMP}/builds"; return "${build_rc:-0}"; }

build_atrust_image >"${TMP}/output"
[[ ! -f "${TMP}/builds" ]] # An unchanged startup must never reach the registry.
grep -q 'skipping build' "${TMP}/output"
mock_label=old-fingerprint
build_atrust_image >"${TMP}/output"
[[ "$(wc -l <"${TMP}/builds" | tr -d ' ')" == 1 ]]
grep -q 'Image inputs changed' "${TMP}/output"
mock_label=new-fingerprint
HITSZ_FORCE_BUILD=1 build_atrust_image >"${TMP}/output"
[[ "$(wc -l <"${TMP}/builds" | tr -d ' ')" == 2 ]]
grep -q 'explicitly requested' "${TMP}/output"
mock_label='<no value>'
build_rc=42
rc=0
build_atrust_image >"${TMP}/output" || rc=$?
[[ "${rc}" == 42 ]]
if grep -q 'Image ready' "${TMP}/output"; then exit 1; fi
printf 'PASS: image reuse, rebuild explanation, force, build failure propagation\n'
