#!/usr/bin/env bash
# Zero-Touch MDM Enrollment for macOS (Jamf Pro / Kandji / Mosyle)
# Installs RitualDev security CLIs and drops /etc/ritualdev/enroll.json
# so AgentShield, DBShield, and ctxguard enforce org rules on first launch.
#
# Jamf Pro Script Parameters:
#   $4 = ORG_ID          (e.g. "acme-ai-1a2b3c")
#   $5 = ENROLL_TOKEN    (read-only shld_dev_... token from https://ritualdev.in/cloud)
#   $6 = ENDPOINT        (optional, defaults to https://shield.ritualdev.in)
#   $7 = INSTALL_SUITE   (optional, "true" to npm install -g agentshield, dbshield, ctxguard)

set -euo pipefail

ORG_ID="${4:-${RITUALDEV_ORG_ID:-}}"
ENROLL_TOKEN="${5:-${RITUALDEV_ENROLL_TOKEN:-}}"
ENDPOINT="${6:-${RITUALDEV_ENDPOINT:-https://shield.ritualdev.in}}"
INSTALL_SUITE="${7:-true}"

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

if [[ "$INSTALL_SUITE" == "true" ]] && command -v npm >/dev/null 2>&1; then
  npm install -g @ritualdev-lab/agentshield@latest @ritualdev-lab/dbshield@latest @ritualdev-lab/ctxguard@latest
  agentshield policy sync || true
  dbshield policy sync || true
fi
