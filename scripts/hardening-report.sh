#!/bin/bash
# Generate JSON compliance report from cis-check.sh output
# Usage: bash hardening-report.sh [output-file]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUTPUT="${1:-/tmp/hardening-report-$(date +%Y%m%d_%H%M%S).json}"

# Run CIS check, capture both output and metrics
RAW=$("$SCRIPT_DIR/cis-check.sh" 2>/dev/null || true)

# Parse metrics lines
get_val() { echo "$RAW" | grep "^$1=" | cut -d= -f2; }

SCORE=$(get_val CIS_SCORE)
PASS=$(get_val CIS_PASS)
FAIL=$(get_val CIS_FAIL)
WARN=$(get_val CIS_WARN)
TOTAL=$(get_val CIS_TOTAL)

# Build JSON
cat > "$OUTPUT" <<EOF
{
  "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "hostname": "$(hostname)",
  "host_ip": "$(hostname -I | awk '{print $1}')",
  "compliance": {
    "score": ${SCORE:-0},
    "pass":  ${PASS:-0},
    "fail":  ${FAIL:-0},
    "warn":  ${WARN:-0},
    "total": ${TOTAL:-0}
  },
  "checks": {
    "ssh_root_disabled":      $(sshd -T 2>/dev/null | grep -i "^permitrootlogin no" &>/dev/null && echo true || echo false),
    "ssh_password_disabled":  $(sshd -T 2>/dev/null | grep -i "^passwordauthentication no" &>/dev/null && echo true || echo false),
    "ufw_active":             $(ufw status 2>/dev/null | grep -q "Status: active" && echo true || echo false),
    "fail2ban_running":       $(systemctl is-active --quiet fail2ban 2>/dev/null && echo true || echo false),
    "auditd_running":         $(systemctl is-active --quiet auditd 2>/dev/null && echo true || echo false),
    "root_locked":            $(passwd -S root 2>/dev/null | grep -qE " L | LK " && echo true || echo false)
  }
}
EOF

echo "Report written to: $OUTPUT"
cat "$OUTPUT"
