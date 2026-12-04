#!/usr/bin/env bash
# Run the SecureFlow security gates locally with Docker, before pushing.
# Usage: ./scripts/local-scan.sh [--image]
#   --image   also build the container image and scan it
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPORTS="$ROOT/reports/local"
TRIVY_IMAGE="${TRIVY_IMAGE:-aquasec/trivy:0.71.0}"
FAILED=()

mkdir -p "$REPORTS"
cd "$ROOT"

run_gate() {
  local name="$1"; shift
  printf '\n\033[1m==> %s\033[0m\n' "$name"
  if "$@"; then
    printf '\033[32mPASS\033[0m %s\n' "$name"
  else
    printf '\033[31mFAIL\033[0m %s\n' "$name"
    FAILED+=("$name")
  fi
}

command -v docker >/dev/null || { echo "docker is required" >&2; exit 2; }

run_gate "Secrets (Gitleaks)" \
  docker run --rm -v "$ROOT:/repo" zricethezav/gitleaks:latest git --redact /repo

run_gate "SAST (Semgrep)" \
  docker run --rm -v "$ROOT:/src" -w /src semgrep/semgrep \
    semgrep scan --config p/python --config p/owasp-top-ten --config .semgrep/ \
    --metrics off --severity ERROR --error

run_gate "IaC (Checkov)" \
  docker run --rm -v "$ROOT:/src" -w /src bridgecrew/checkov:latest \
    -d . --framework terraform kubernetes dockerfile --skip-path k8s/tests --compact --quiet

run_gate "Dependencies (Trivy fs)" \
  docker run --rm -v "$ROOT:/src" -w /src "$TRIVY_IMAGE" fs \
    --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 /src

if [[ "${1:-}" == "--image" ]]; then
  run_gate "Build image" docker build -t secureflow:local .
  run_gate "Image scan (Trivy)" \
    docker run --rm -v /var/run/docker.sock:/var/run/docker.sock "$TRIVY_IMAGE" image \
      --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 secureflow:local
fi

echo
if (( ${#FAILED[@]} )); then
  echo "Blocked by: ${FAILED[*]}"
  exit 1
fi
echo "All local security gates passed."
