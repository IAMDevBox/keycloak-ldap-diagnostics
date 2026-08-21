#!/bin/bash
# =============================================================================
# Import an LDAP/LDAPS server's CA certificate into Keycloak's truststore.
#
# Fixes: javax.net.ssl.SSLHandshakeException: PKIX path building failed
# This is the most common Keycloak LDAP TLS error — "Test Connection"
# passes (TCP only) but "Test Authentication" fails (real TLS handshake).
#
# Usage: ./fix-import-ldap-cert.sh <ldap-host> <ldaps-port> [keycloak-conf-dir]
# Example (Keycloak 22+):
#   ./fix-import-ldap-cert.sh ad.example.com 636 /opt/keycloak/conf
#
# Example (older Keycloak / JKS truststore):
#   KEYCLOAK_MODE=jks ./fix-import-ldap-cert.sh ad.example.com 636
#
# Full tutorial: https://www.iamdevbox.com/posts/keycloak-ldap-connection-troubleshooting-complete-guide/
# =============================================================================

set -euo pipefail

LDAP_HOST="${1:?Usage: fix-import-ldap-cert.sh <ldap-host> <ldaps-port> [keycloak-conf-dir]}"
LDAP_PORT="${2:?Usage: fix-import-ldap-cert.sh <ldap-host> <ldaps-port>}"
CONF_DIR="${3:-/opt/keycloak/conf}"
MODE="${KEYCLOAK_MODE:-pem}"   # pem = Keycloak 22+ (Quarkus), jks = older Keycloak

CERT_FILE="/tmp/${LDAP_HOST//./-}-ca.pem"

echo "Extracting CA certificate from ${LDAP_HOST}:${LDAP_PORT}..."
openssl s_client -connect "${LDAP_HOST}:${LDAP_PORT}" -showcerts </dev/null 2>/dev/null \
  | openssl x509 -outform PEM > "$CERT_FILE"

if [[ ! -s "$CERT_FILE" ]]; then
  echo "ERROR: Failed to extract certificate. Check host/port and that the server is reachable." >&2
  exit 1
fi

echo "Certificate saved to ${CERT_FILE}"
openssl x509 -in "$CERT_FILE" -noout -subject -issuer -dates

if [[ "$MODE" == "pem" ]]; then
  echo ""
  echo "Mode: PEM (Keycloak 22+ / Quarkus)"
  TARGET="${CONF_DIR}/truststores/$(basename "$CERT_FILE")"
  mkdir -p "${CONF_DIR}/truststores"
  cp "$CERT_FILE" "$TARGET"
  echo "Copied to ${TARGET}"
  echo ""
  echo "Restart Keycloak to load it automatically:"
  echo "  bin/kc.sh start"
else
  echo ""
  echo "Mode: JKS (older Keycloak)"
  TRUSTSTORE="${CONF_DIR}/truststore.jks"
  ALIAS="ldap-ca-$(date +%s)"
  echo "Importing into ${TRUSTSTORE} as alias '${ALIAS}'..."
  keytool -importcert -trustcacerts \
    -alias "$ALIAS" \
    -file "$CERT_FILE" \
    -keystore "$TRUSTSTORE" \
    -storepass "${TRUSTSTORE_PASSWORD:-changeit}" \
    -noprompt
  echo ""
  echo "Start Keycloak with:"
  echo "  bin/kc.sh start \\"
  echo "    --spi-truststore-file-file=${TRUSTSTORE} \\"
  echo "    --spi-truststore-file-password=\$TRUSTSTORE_PASSWORD"
fi

echo ""
echo "Verify the fix by re-running diagnose.sh against the same host/port."
