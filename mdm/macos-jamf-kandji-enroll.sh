#!/usr/bin/env bash
# Zero-Touch MDM Enrollment for macOS (Jamf Pro / Kandji / Mosyle)
# Installs RitualDev security suite via npm if present, OR downloads & SHA-256-verifies
# the zero-Node standalone binary when Node.js is absent on the workstation.
#
# Jamf Pro Script Parameters:
#   $4 = ORG_ID          (e.g. "acme-ai-1a2b3c")
#   $5 = ENROLL_TOKEN    (read-only shld_dev_... token from https://ritualdev.in/cloud)
#   $6 = ENDPOINT        (optional, defaults to https://shield.ritualdev.in)
#   $7 = INSTALL_SUITE   (optional, "true" to install + wire suite)

set -euo pipefail

ORG_ID="${4:-${RITUALDEV_ORG_ID:-}}"
ENROLL_TOKEN="${5:-${RITUALDEV_ENROLL_TOKEN:-}}"
ENDPOINT="${6:-${RITUALDEV_ENDPOINT:-https://shield.ritualdev.in}}"
ENDPOINT="${ENDPOINT%/}"
INSTALL_SUITE="${7:-true}"
RELEASE_BASE="${RITUALDEV_RELEASE_BASE:-https://github.com/RitualDev-Lab/AgentShield/releases/latest/download}"

send_diagnostic() {
  local err_code="$1"
  local summary="$2"
  local severity="${3:-error}"
  local host_name
  host_name="$(hostname 2>/dev/null || echo 'macos-host')"
  command -v curl >/dev/null 2>&1 || return 0
  curl -fsS -m 8 -X POST "${ENDPOINT}/api/v1/telemetry/diagnostics" \
    -H "Authorization: Bearer ${ENROLL_TOKEN}" \
    -H "Content-Type: application/json" \
    -d "{\"agentId\":\"$(echo "$host_name" | tr '[:upper:]' '[:lower:]')\",\"hostname\":\"${host_name}\",\"product\":\"setup-agentshield\",\"osPlatform\":\"darwin\",\"arch\":\"$(uname -m)\",\"severity\":\"${severity}\",\"errorCode\":\"${err_code}\",\"summary\":\"${summary//\"/\'}\",\"details\":{\"managedBy\":\"mdm\"}}" >/dev/null 2>&1 || true
}

if [[ -z "$ORG_ID" || -z "$ENROLL_TOKEN" ]]; then
  echo "Usage (MDM env or Jamf \$4/\$5): $0 [unused] [unused] [unused] <ORG_ID> <ENROLL_TOKEN> [ENDPOINT]" >&2
  exit 1
fi

ENROLL_DIR="/etc/ritualdev"
ENROLL_FILE="${ENROLL_DIR}/enroll.json"
mkdir -p "$ENROLL_DIR"
chmod 755 "$ENROLL_DIR"

cat > "$ENROLL_FILE" <<EOF
{
  "orgId": "${ORG_ID}",
  "token": "${ENROLL_TOKEN}",
  "endpoint": "${ENDPOINT}",
  "enrolledAt": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")",
  "managedBy": "mdm"
}
EOF
chmod 644 "$ENROLL_FILE"
echo "Wrote zero-touch MDM enrollment to ${ENROLL_FILE}"

if [[ "$INSTALL_SUITE" != "true" ]]; then
  exit 0
fi

export PATH="/opt/homebrew/bin:/usr/local/bin:${PATH}"
if [[ "${RITUALDEV_STANDALONE:-false}" != "true" ]] && command -v npm >/dev/null 2>&1; then
  if npm install -g @ritualdev-lab/agentshield@latest @ritualdev-lab/dbshield@latest @ritualdev-lab/ctxguard@latest; then
    agentshield fleet-enroll --all-users --json || send_diagnostic "AGENTSHIELD_FLEET_ENROLL_FAILED" "agentshield fleet-enroll exited non-zero on macOS" "error"
    agentshield fleet-daemon install --quiet || send_diagnostic "AGENTSHIELD_DAEMON_INSTALL_FAILED" "agentshield fleet-daemon install failed on macOS" "warning"
    dbshield fleet-enroll --all-users --json || send_diagnostic "DBSHIELD_FLEET_ENROLL_FAILED" "dbshield fleet-enroll exited non-zero on macOS" "warning"
    ctxguard init --all-users --json || send_diagnostic "CTXGUARD_FLEET_ENROLL_FAILED" "ctxguard init --all-users exited non-zero on macOS" "warning"
    exit 0
  fi
  send_diagnostic "MDM_NPM_FALLBACK_TO_STANDALONE" "npm install failed on macOS; falling back to standalone binary" "warning"
fi

# Zero-Node Standalone Binary Fallback (+ Strict SHA-256 Verification)
ARCH_RAW="$(uname -m)"
ASSET="agentshield-darwin-x64"
if [[ "$ARCH_RAW" == "arm64" ]]; then
  ASSET="agentshield-darwin-arm64"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

if ! curl -fsSL -m 20 "${RELEASE_BASE%/}/SHA256SUMS-installers.txt" -o "${TMP_DIR}/SHA256SUMS-installers.txt" || \
   ! curl -fsSL -m 60 "${RELEASE_BASE%/}/${ASSET}" -o "${TMP_DIR}/${ASSET}"; then
  send_diagnostic "STANDALONE_DOWNLOAD_FAILED" "Failed downloading ${ASSET} from ${RELEASE_BASE}" "critical"
  exit 1
fi

EXPECTED_HASH="$(grep -E "[[:space:]]${ASSET}$" "${TMP_DIR}/SHA256SUMS-installers.txt" | awk '{print $1}' | head -n 1 || true)"
ACTUAL_HASH="$(shasum -a 256 "${TMP_DIR}/${ASSET}" | awk '{print $1}')"
if [[ -z "$EXPECTED_HASH" || "$EXPECTED_HASH" != "$ACTUAL_HASH" ]]; then
  send_diagnostic "STANDALONE_SHA256_MISMATCH" "Checksum verification failed for ${ASSET}" "critical"
  exit 1
fi

mkdir -p /usr/local/bin
install -m 755 "${TMP_DIR}/${ASSET}" /usr/local/bin/agentshield
/usr/local/bin/agentshield fleet-enroll --all-users --json || send_diagnostic "AGENTSHIELD_FLEET_ENROLL_FAILED" "Standalone macOS fleet-enroll failed" "error"
/usr/local/bin/agentshield fleet-daemon install --quiet || send_diagnostic "AGENTSHIELD_DAEMON_INSTALL_FAILED" "Standalone macOS launchd setup failed" "warning"
