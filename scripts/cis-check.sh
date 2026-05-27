#!/bin/bash
# CIS Ubuntu 22.04 Benchmark Checker - key controls
# Outputs PASS/FAIL/WARN per control + summary score
set -euo pipefail

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

PASS=0
FAIL=0
WARN=0

pass() { echo -e "  ${GREEN}[PASS]${NC} $1"; ((PASS++)) || true; }
fail() { echo -e "  ${RED}[FAIL]${NC} $1"; ((FAIL++)) || true; }
warn() { echo -e "  ${YELLOW}[WARN]${NC} $1"; ((WARN++)) || true; }

echo ""
echo "=============================================="
echo " CIS Ubuntu 22.04 Benchmark - Compliance Check"
echo " Host: $(hostname) | $(date '+%Y-%m-%d %H:%M:%S')"
echo "=============================================="

# ─── 1. SSH Hardening ────────────────────────────────────────
echo ""
echo "[ SSH Configuration ]"

sshd_val() { sshd -T 2>/dev/null | grep -i "^$1 " | awk '{print $2}'; }

PERMIT_ROOT=$(sshd_val PermitRootLogin)
[ "$PERMIT_ROOT" = "no" ] && pass "PermitRootLogin = no" || fail "PermitRootLogin = $PERMIT_ROOT (expected: no)"

PASS_AUTH=$(sshd_val PasswordAuthentication)
[ "$PASS_AUTH" = "no" ] && pass "PasswordAuthentication = no" || fail "PasswordAuthentication = $PASS_AUTH (expected: no)"

MAX_AUTH=$(sshd_val MaxAuthTries)
[ "${MAX_AUTH:-99}" -le 4 ] && pass "MaxAuthTries = $MAX_AUTH (≤4)" || fail "MaxAuthTries = $MAX_AUTH (expected: ≤4)"

X11=$(sshd_val X11Forwarding)
[ "$X11" = "no" ] && pass "X11Forwarding = no" || warn "X11Forwarding = $X11 (expected: no)"

TCP_FWD=$(sshd_val AllowTcpForwarding)
[ "$TCP_FWD" = "no" ] && pass "AllowTcpForwarding = no" || warn "AllowTcpForwarding = $TCP_FWD"

SSH_PORT=$(sshd_val Port)
[ "$SSH_PORT" != "22" ] && pass "SSH port changed from default (port $SSH_PORT)" || fail "SSH running on default port 22"

# ─── 2. Firewall ─────────────────────────────────────────────
echo ""
echo "[ Firewall ]"

if command -v ufw &>/dev/null; then
    UFW_STATUS=$(ufw status | head -1 | awk '{print $2}')
    [ "$UFW_STATUS" = "active" ] && pass "UFW is active" || fail "UFW is inactive"
    DEFAULT_IN=$(ufw status verbose 2>/dev/null | grep "Default:" | grep -o "deny (incoming)" || echo "")
    [ -n "$DEFAULT_IN" ] && pass "UFW default incoming = deny" || fail "UFW default incoming is not deny"
else
    fail "UFW not installed"
fi

# ─── 3. Fail2ban ─────────────────────────────────────────────
echo ""
echo "[ Fail2ban ]"

if systemctl is-active --quiet fail2ban; then
    pass "Fail2ban service is running"
    JAILS=$(fail2ban-client status 2>/dev/null | grep "Jail list" | cut -d: -f2 | tr -d ' ')
    if echo "$JAILS" | grep -q "sshd"; then
        pass "Fail2ban SSH jail is active"
    else
        fail "Fail2ban SSH jail not found (jails: $JAILS)"
    fi
else
    fail "Fail2ban service is not running"
fi

# ─── 4. auditd ───────────────────────────────────────────────
echo ""
echo "[ Audit Logging ]"

if systemctl is-active --quiet auditd; then
    pass "auditd service is running"
else
    fail "auditd service is not running"
fi

AUDIT_RULES=$(auditctl -l 2>/dev/null | wc -l)
[ "$AUDIT_RULES" -gt 10 ] && pass "Audit rules loaded: $AUDIT_RULES rules" || warn "Few audit rules loaded: $AUDIT_RULES"

auditctl -l 2>/dev/null | grep -q "identity" && pass "Identity change rules present" || fail "Missing identity audit rules"
auditctl -l 2>/dev/null | grep -q "sudo_usage" && pass "Sudo usage rules present" || fail "Missing sudo_usage audit rules"

# ─── 5. Users & Passwords ────────────────────────────────────
echo ""
echo "[ Users & Authentication ]"

ROOT_LOCKED=$(passwd -S root 2>/dev/null | awk '{print $2}')
[ "$ROOT_LOCKED" = "L" ] || [ "$ROOT_LOCKED" = "LK" ] && pass "Root account is locked" || warn "Root account status: $ROOT_LOCKED"

EMPTY_PASS=$(awk -F: '($2 == "" ) { print $1 }' /etc/shadow 2>/dev/null || echo "")
[ -z "$EMPTY_PASS" ] && pass "No accounts with empty passwords" || fail "Accounts with empty passwords: $EMPTY_PASS"

PASS_MIN=$(grep "^PASS_MIN_DAYS" /etc/login.defs | awk '{print $2}')
[ "${PASS_MIN:-0}" -ge 1 ] && pass "PASS_MIN_DAYS = $PASS_MIN (≥1)" || warn "PASS_MIN_DAYS = $PASS_MIN (expected: ≥1)"

PASS_MAX=$(grep "^PASS_MAX_DAYS" /etc/login.defs | awk '{print $2}')
[ "${PASS_MAX:-99999}" -le 365 ] && pass "PASS_MAX_DAYS = $PASS_MAX (≤365)" || warn "PASS_MAX_DAYS = $PASS_MAX (expected: ≤365)"

# ─── 6. File Permissions ─────────────────────────────────────
echo ""
echo "[ File Permissions ]"

check_perm() {
    local file="$1" expected="$2"
    if [ -e "$file" ]; then
        PERM=$(stat -c "%a" "$file")
        [ "$PERM" = "$expected" ] && pass "$file = $expected" || fail "$file = $PERM (expected: $expected)"
    else
        warn "$file not found"
    fi
}

check_perm /etc/passwd   644
check_perm /etc/shadow   640
check_perm /etc/group    644
check_perm /etc/sudoers  440

# ─── 7. Network Hardening ────────────────────────────────────
echo ""
echo "[ Network / Kernel Parameters ]"

sysctl_check() {
    local key="$1" expected="$2"
    VAL=$(sysctl -n "$key" 2>/dev/null || echo "N/A")
    [ "$VAL" = "$expected" ] && pass "$key = $expected" || fail "$key = $VAL (expected: $expected)"
}

sysctl_check net.ipv4.ip_forward 0
sysctl_check net.ipv4.conf.all.accept_redirects 0
sysctl_check net.ipv4.conf.all.send_redirects 0
sysctl_check net.ipv4.conf.all.accept_source_route 0
sysctl_check kernel.randomize_va_space 2

# ─── 8. Services ─────────────────────────────────────────────
echo ""
echo "[ Unnecessary Services ]"

UNWANTED_SERVICES=(telnet rsh-server rlogin vsftpd nis)
for svc in "${UNWANTED_SERVICES[@]}"; do
    if systemctl is-active --quiet "$svc" 2>/dev/null; then
        fail "$svc is running (should be disabled)"
    else
        pass "$svc is not running"
    fi
done

# ─── Summary ─────────────────────────────────────────────────
TOTAL=$((PASS + FAIL + WARN))
SCORE=$(( TOTAL > 0 ? (PASS * 100 / TOTAL) : 0 ))

echo ""
echo "=============================================="
echo " Results: ${PASS} PASS | ${FAIL} FAIL | ${WARN} WARN"
echo " Compliance Score: ${SCORE}% (${PASS}/${TOTAL} controls)"
echo "=============================================="

# Machine-readable output for push-metrics.sh
echo "CIS_SCORE=${SCORE}"
echo "CIS_PASS=${PASS}"
echo "CIS_FAIL=${FAIL}"
echo "CIS_WARN=${WARN}"
echo "CIS_TOTAL=${TOTAL}"

[ "$FAIL" -eq 0 ]
