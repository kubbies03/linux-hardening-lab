#!/bin/bash
# Push CIS compliance score to Prometheus Pushgateway
# Usage: bash push-metrics.sh [pushgateway-url]
# Cron: */30 * * * * bash /path/to/push-metrics.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PUSHGATEWAY="${PUSHGATEWAY_URL:-http://192.168.159.132:9091}"
JOB="cis_compliance"
INSTANCE="$(hostname)"

# Run CIS check
RAW=$("$SCRIPT_DIR/cis-check.sh" 2>/dev/null || true)

get_val() { echo "$RAW" | grep "^$1=" | cut -d= -f2; }

SCORE=$(get_val CIS_SCORE || echo 0)
PASS=$(get_val CIS_PASS   || echo 0)
FAIL=$(get_val CIS_FAIL   || echo 0)
WARN=$(get_val CIS_WARN   || echo 0)
TOTAL=$(get_val CIS_TOTAL || echo 0)

# Push to Pushgateway
cat <<EOF | curl -s --data-binary @- "${PUSHGATEWAY}/metrics/job/${JOB}/instance/${INSTANCE}"
# HELP cis_compliance_score CIS benchmark compliance percentage
# TYPE cis_compliance_score gauge
cis_compliance_score{host="${INSTANCE}"} ${SCORE}

# HELP cis_checks_pass Number of passing CIS controls
# TYPE cis_checks_pass gauge
cis_checks_pass{host="${INSTANCE}"} ${PASS}

# HELP cis_checks_fail Number of failing CIS controls
# TYPE cis_checks_fail gauge
cis_checks_fail{host="${INSTANCE}"} ${FAIL}

# HELP cis_checks_warn Number of warning CIS controls
# TYPE cis_checks_warn gauge
cis_checks_warn{host="${INSTANCE}"} ${WARN}

# HELP cis_checks_total Total CIS controls evaluated
# TYPE cis_checks_total gauge
cis_checks_total{host="${INSTANCE}"} ${TOTAL}
EOF

echo "Pushed CIS metrics to ${PUSHGATEWAY} - score: ${SCORE}% (${PASS}/${TOTAL})"
