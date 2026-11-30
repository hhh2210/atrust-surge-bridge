#!/bin/bash
set -euo pipefail
TEST_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=../lib/ui.sh
source "${TEST_ROOT}/lib/ui.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "${TMP}"' EXIT
# Exercise the real child pipeline without a terminal or gum animation.
gum() {
  [[ "$1" == spin ]] || return 0
  shift
  while [[ "$1" != -- ]]; do shift; done
  shift
  "$@"
}
cat >"${TMP}/action" <<'SH'
#!/bin/bash
printf 'Starting VM...\nPassword: test-generated-secret\nStarting container...\n'
exit "${1:-0}"
SH
chmod +x "${TMP}/action"
hitsz_ui_run_action 'test' "${TMP}/action" 0 >"${TMP}/output"
grep -q 'Starting VM' "${TMP}/output"
grep -q 'Starting container' "${TMP}/output"
grep -q 'redacted' "${TMP}/output"
if grep -q 'test-generated-secret' "${TMP}/output"; then exit 1; fi
if hitsz_ui_run_action 'test' "${TMP}/action" 42 >"${TMP}/output" 2>&1; then
  printf 'FAIL: child pipeline swallowed action failure\n' >&2
  exit 1
fi
if grep -q 'test-generated-secret' "${TMP}/output"; then exit 1; fi
printf 'PASS: action progress, credential redaction, failure propagation\n'
