#!/usr/bin/env bash
# Zero-Touch Fleet Enrollment for Linux Workstations / CI Images / DevContainers
# Usage: sudo RITUALDEV_ORG_ID=acme-ai-1a2b3c RITUALDEV_ENROLL_TOKEN=shld_dev_... ./linux-fleet-enroll.sh

set -euo pipefail

ORG_ID="${1:-${RITUALDEV_ORG_ID:-}}"
ENROLL_TOKEN="${2:-${RITUALDEV_ENROLL_TOKEN:-}}"
ENDPOINT="${3:-${RITUALDEV_ENDPOINT:-https://shield.ritualdev.in}}"
ENDPOINT="${ENDPOINT%/}"
INSTALL_SUITE="${INSTALL_SUITE:-true}"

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
if ! command -v npm >/dev/null 2>&1; then
  MSG="npm not found on Linux endpoint PATH. Install Node.js >= 20 before fleet rollout."
  echo "WARNING: $MSG" >&2
  send_diagnostic "NODE_OR_NPM_MISSING" "$MSG" "critical"
  exit 1
fi

if ! npm install -g @ritualdev-lab/agentshield@latest @ritualdev-lab/dbshield@latest @ritualdev-lab/ctxguard@latest; then
  send_diagnostic "MDM_NPM_INSTALL_FAILED" "npm install -g failed during Linux fleet rollout" "critical"
  exit 1
fi

agentshield fleet-enroll --all-users --json || send_diagnostic "AGENTSHIELD_FLEET_ENROLL_FAILED" "agentshield fleet-enroll exited non-zero on Linux" "error"
agentshield fleet-daemon install --quiet || send_diagnostic "AGENTSHIELD_DAEMON_INSTALL_FAILED" "agentshield fleet-daemon install failed on Linux" "warning"
dbshield fleet-enroll --all-users --json || send_diagnostic "DBSHIELD_FLEET_ENROLL_FAILED" "dbshield fleet-enroll exited non-zero on Linux" "warning"
ctxguard init --all-users --json || send_diagnostic "CTXGUARD_FLEET_ENROLL_FAILED" "ctxguard init --all-users exited non-zero on Linux" "warning"
