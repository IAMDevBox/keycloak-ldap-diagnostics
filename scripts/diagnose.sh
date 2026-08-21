#!/bin/bash
# =============================================================================
# Keycloak LDAP Connection Diagnostic Script
# Runs the same 4-step sequence from the troubleshooting guide: TCP
# connectivity, TLS/certificate chain, bind credentials, then prints the
# debug-logging commands to enable if the error is still not clear.
#
# Usage: ./diagnose.sh <ldap-host> <ldaps-port> <bind-dn> [search-base]
# Example: ./diagnose.sh ad.example.com 636 \
#            "CN=keycloak-svc,CN=Users,DC=corp,DC=example,DC=com" \
#            "DC=corp,DC=example,DC=com"
#
# Full tutorial: https://www.iamdevbox.com/posts/keycloak-ldap-connection-troubleshooting-complete-guide/
# =============================================================================

set -uo pipefail

LDAP_HOST="${1:?Usage: diagnose.sh <ldap-host> <ldaps-port> <bind-dn> [search-base]}"
LDAP_PORT="${2:?Usage: diagnose.sh <ldap-host> <ldaps-port> <bind-dn> [search-base]}"
BIND_DN="${3:?Usage: diagnose.sh <ldap-host> <ldaps-port> <bind-dn> [search-base]}"
SEARCH_BASE="${4:-}"
ERRORS=0
WARNINGS=0

pass() { echo "[PASS]    $1"; }
warn() { echo "[WARNING] $1"; WARNINGS=$((WARNINGS+1)); }
fail() { echo "[FAIL]    $1"; ERRORS=$((ERRORS+1)); }
info() { echo "[INFO]    $1"; }

echo "╔══════════════════════════════════════════════════════════════╗"
echo "║  Keycloak LDAP Connection Diagnostic                         ║"
echo "║  Target: ${LDAP_HOST}:${LDAP_PORT}"
echo "║  Date:   $(date '+%Y-%m-%d %H:%M:%S')"
echo "╚══════════════════════════════════════════════════════════════╝"

# ==========================================================================
# Step 1: TCP Connectivity
# ==========================================================================
echo ""
echo "── Step 1: TCP Connectivity ────────────────────────────────────"
if timeout 5 bash -c "echo >/dev/tcp/${LDAP_HOST}/${LDAP_PORT}" 2>/dev/null; then
  pass "TCP connection to ${LDAP_HOST}:${LDAP_PORT} succeeded"
else
  fail "Cannot establish TCP connection to ${LDAP_HOST}:${LDAP_PORT}"
  fail "Check firewall rules, that the LDAP service is running, and that you have the right port (389=LDAP, 636=LDAPS, 3268/3269=AD Global Catalog)"
fi

case "$LDAP_PORT" in
  389) warn "Port 389 is plaintext LDAP or StartTLS. Test Connection passing here does NOT mean Test Authentication will pass — see Step 2." ;;
  636) info "Port 636 is LDAPS — TLS starts immediately on connect" ;;
  3268|3269) info "AD Global Catalog port — only a limited attribute set is returned, no password writes" ;;
esac

# ==========================================================================
# Step 2: TLS Handshake / Certificate Chain (LDAPS only)
# ==========================================================================
echo ""
echo "── Step 2: TLS Handshake ───────────────────────────────────────"
if [[ "$LDAP_PORT" == "636" || "$LDAP_PORT" == "3269" ]]; then
  CERT_INFO=$(openssl s_client -connect "${LDAP_HOST}:${LDAP_PORT}" -showcerts </dev/null 2>&1)
  if echo "$CERT_INFO" | grep -q "Verify return code: 0"; then
    pass "TLS handshake completed and certificate chain verified"
  elif echo "$CERT_INFO" | grep -q "CONNECTED"; then
    warn "TLS handshake completed but certificate chain did NOT verify — this is the #1 cause of SSLHandshakeException: PKIX path building failed"
    warn "Fix: import the LDAP server's CA cert. Keycloak 22+: copy the PEM to conf/truststores/ and restart."
  else
    fail "TLS handshake failed entirely — check the port supports TLS and no firewall/proxy is intercepting"
  fi

  EXP=$(echo "$CERT_INFO" | openssl x509 -noout -dates 2>/dev/null | grep notAfter | cut -d= -f2)
  if [[ -n "$EXP" ]]; then
    info "Certificate expires: ${EXP}"
  fi
else
  info "Skipped — port ${LDAP_PORT} is not LDAPS. If using StartTLS on 389, note Java/Keycloak does not pool StartTLS connections (severe perf hit under load)."
fi

# ==========================================================================
# Step 3: Bind Credentials
# ==========================================================================
echo ""
echo "── Step 3: Bind Credentials ────────────────────────────────────"
if ! command -v ldapsearch >/dev/null 2>&1; then
  warn "ldapsearch not found — install openldap-clients / ldap-utils to run this check"
else
  echo "Testing bind as: ${BIND_DN}"
  echo -n "Bind password: "
  read -rs BIND_PW
  echo ""
  PROTO="ldap"
  [[ "$LDAP_PORT" == "636" || "$LDAP_PORT" == "3269" ]] && PROTO="ldaps"
  BASE="${SEARCH_BASE:-$(echo "$BIND_DN" | grep -oE 'DC=[^,]+(,DC=[^,]+)*' | head -1)}"

  RESULT=$(LDAPTLS_REQCERT=allow ldapsearch -x -H "${PROTO}://${LDAP_HOST}:${LDAP_PORT}" \
    -D "$BIND_DN" -w "$BIND_PW" -b "${BASE:-dc=example,dc=com}" -s base "(objectClass=*)" 2>&1)

  if echo "$RESULT" | grep -q "^dn:"; then
    pass "Bind succeeded — credentials and DN format are correct"
  elif echo "$RESULT" | grep -q "error code 49\|Invalid Credentials"; then
    fail "Bind failed: error code 49 (Invalid Credentials)"
    ./decode-error-49.sh "$RESULT" 2>/dev/null || info "Run scripts/decode-error-49.sh with the full error text to decode the AD sub-code"
  elif echo "$RESULT" | grep -qi "referral"; then
    warn "PartialResultException / referral returned — likely a multi-domain AD forest. Use Global Catalog (3268/3269) or narrow the search base."
  else
    fail "Bind failed with unexpected error:"
    echo "$RESULT" | head -5
  fi
fi

# ==========================================================================
# Step 4: Debug Logging Commands
# ==========================================================================
echo ""
echo "── Step 4: Enable Debug Logging (if still unclear) ────────────"
cat <<'EOF'
  # Keycloak LDAP trace logging
  bin/kc.sh start --log-level="INFO,org.keycloak.storage.ldap:TRACE"

  # TLS/SSL handshake debug
  export JAVA_OPTS="-Djavax.net.debug=ssl:handshake"

  # Docker — pass both as env vars
  docker run \
    -e KC_LOG_LEVEL="INFO,org.keycloak.storage.ldap:TRACE" \
    -e JAVA_OPTS="-Djavax.net.debug=ssl:handshake" \
    quay.io/keycloak/keycloak:latest start
EOF

echo ""
echo "══════════════════════════════════════════════════════════════"
echo "Summary: ${ERRORS} error(s), ${WARNINGS} warning(s)"
[[ $ERRORS -eq 0 ]] && echo "Result: HEALTHY" || echo "Result: NEEDS ATTENTION"
echo "══════════════════════════════════════════════════════════════"

exit $((ERRORS > 0 ? 1 : 0))
