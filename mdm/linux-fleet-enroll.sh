#!/usr/bin/env bash
# Zero-Touch Fleet Enrollment for Linux Workstations / CI Images / DevContainers
# Usage: sudo RITUALDEV_ORG_ID=acme-ai-1a2b3c RITUALDEV_ENROLL_TOKEN=shld_dev_... ./linux-fleet-enroll.sh

set -euo pipefail

ORG_ID="${1:-${RITUALDEV_ORG_ID:-}}"
ENROLL_TOKEN="${2:-${RITUALDEV_ENROLL_TOKEN:-}}"
ENDPOINT="${3:-${RITUALDEV_ENDPOINT:-https://shield.ritualdev.in}}"
INSTALL_SUITE="${INSTALL_SUITE:-true}"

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

if [[ "$INSTALL_SUITE" == "true" ]] && command -v npm >/dev/null 2>&1; then
  npm install -g @ritualdev-lab/agentshield@latest @ritualdev-lab/dbshield@latest @ritualdev-lab/ctxguard@latest
  agentshield policy sync || true
  dbshield policy sync || true
fi
