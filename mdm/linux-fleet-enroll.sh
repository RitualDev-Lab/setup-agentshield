#!/usr/bin/env bash
# Zero-Touch Fleet Enrollment for Linux Workstations / CI Images / DevContainers
# Uses npm when available or downloads & SHA-256-verifies the standalone AgentShield
# binary when Node.js is absent.

set -euo pipefail

ORG_ID="${1:-${RITUALDEV_ORG_ID:-}}"
ENROLL_TOKEN="${2:-${RITUALDEV_ENROLL_TOKEN:-}}"
ENDPOINT="${3:-${RITUALDEV_ENDPOINT:-https://shield.ritualdev.in}}"
ENDPOINT="${ENDPOINT%/}"
INSTALL_SUITE="${INSTALL_SUITE:-true}"
RELEASE_BASE="${RITUALDEV_RELEASE_BASE:-https://github.com/RitualDev-Lab/AgentShield/releases/latest/download}"

send_diagnostic() {
  local err_code="$1"
  local summary="$2"
  local severity="${3:-error}"
  local host_name
  host_name="$(hostname 2>/dev/null || echo 'linux-host')"
  command -v curl >/dev/null 2>&1 || return 0
  curl -fsS -m 8 -X POST "${ENDPOINT}/api/v1/telemetry/diagnostics" \
    -H "Authorization: Bearer ${ENROLL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "{\"agentId\":\"$(echo "$host_name" | tr '[:upper:]' '[:lower:]')\",\"hostname\":\"${host_name}\",\"product\":\"setup-agentshield\",\"osPlatform\":\"linux\",\"arch\":\"$(uname -m)\",\"severity\":\"${severity}\",\"errorCode\":\"${err_code}\",\"summary\":\"${summary//\"/\'}\",\"details\":{\"managedBy\":\"linux-fleet\"}}" >/dev/null 2>&1 || true
}

if [[ -z "$ORG_ID" || -z "$ENROLL_TOKEN" ]]; then
  echo "Usage: $0 <ORG_ID> <ENROLL_TOKEN> [ENDPOINT]" >&2
  exit 1
fi

install -d -m 755 /etc/ritualdev
cat > /etc/ritualdev/enroll.json <<EOF
{
  "orgId": "${ORG_ID}",
  "token": "${ENROLL_TOKEN}",
  "endpoint": "${ENDPOINT}",
  "enrolledAt": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")",
  "managedBy": "linux-fleet"
}
EOF
chmod 644 /etc/ritualdev/enroll.json
echo "Wrote zero-touch Linux enrollment to /etc/ritualdev/enroll.json"

if [[ "$INSTALL_SUITE" != "true" ]]; then
  exit 0
fi

export PATH="/usr/local/bin:/usr/bin:${PATH}"
if [[ "${RITUALDEV_STANDALONE:-false}" != "true" ]] && command -v npm >/dev/null 2>&1; then
  if npm install -g @ritualdev-lab/agentshield@latest @ritualdev-lab/dbshield@latest @ritualdev-lab/ctxguard@latest; then
    agentshield fleet-enroll --all-users --json || send_diagnostic "AGENTSHIELD_FLEET_ENROLL_FAILED" "agentshield fleet-enroll exited non-zero on Linux" "error"
    agentshield fleet-daemon install --quiet || send_diagnostic "AGENTSHIELD_DAEMON_INSTALL_FAILED" "agentshield fleet-daemon install failed on Linux" "warning"
    dbshield fleet-enroll --all-users --json || send_diagnostic "DBSHIELD_FLEET_ENROLL_FAILED" "dbshield fleet-enroll exited non-zero on Linux" "warning"
    ctxguard init --all-users --json || send_diagnostic "CTXGUARD_FLEET_ENROLL_FAILED" "ctxguard init --all-users exited non-zero on Linux" "warning"
    exit 0
  fi
  send_diagnostic "MDM_NPM_FALLBACK_TO_STANDALONE" "npm install failed on Linux; falling back to standalone binary" "warning"
fi

# Zero-Node Standalone Binary Fallback (+ Strict SHA-256 Verification)
ARCH_RAW="$(uname -m)"
ASSET="agentshield-linux-x64"
if [[ "$ARCH_RAW" == "aarch64" || "$ARCH_RAW" == "arm64" ]]; then
  ASSET="agentshield-linux-arm64"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

if ! curl -fsSL -m 20 "${RELEASE_BASE%/}/SHA256SUMS-installers.txt" -o "${TMP_DIR}/SHA256SUMS-installers.txt" || \
   ! curl -fsSL -m 60 "${RELEASE_BASE%/}/${ASSET}" -o "${TMP_DIR}/${ASSET}"; then
  send_diagnostic "STANDALONE_DOWNLOAD_FAILED" "Failed downloading ${ASSET} from ${RELEASE_BASE}" "critical"
  exit 1
fi

EXPECTED_HASH="$(grep -E "[[:space:]]${ASSET}$" "${TMP_DIR}/SHA256SUMS-installers.txt" | awk '{print $1}' | head -n 1 || true)"
ACTUAL_HASH="$(sha256sum "${TMP_DIR}/${ASSET}" | awk '{print $1}')"
if [[ -z "$EXPECTED_HASH" || "$EXPECTED_HASH" != "$ACTUAL_HASH" ]]; then
  send_diagnostic "STANDALONE_SHA256_MISMATCH" "Checksum verification failed for ${ASSET}" "critical"
  exit 1
fi

install -m 755 "${TMP_DIR}/${ASSET}" /usr/local/bin/agentshield
/usr/local/bin/agentshield fleet-enroll --all-users --json || send_diagnostic "AGENTSHIELD_FLEET_ENROLL_FAILED" "Standalone Linux fleet-enroll failed" "error"
/usr/local/bin/agentshield fleet-daemon install --quiet || send_diagnostic "AGENTSHIELD_DAEMON_INSTALL_FAILED" "Standalone Linux systemd setup failed" "warning"
