# Keycloak LDAP Diagnostics

Scripts to diagnose and fix Keycloak LDAP/Active Directory connection failures — connection refused, bind errors, `SSLHandshakeException: PKIX path building failed`, and "0 imported, 0 updated" sync results.

## The Problem

Keycloak's LDAP admin console shows generic errors ("Connection refused", "Test authentication failed") without revealing the actual cause. The most misleading gotcha: **"Test Connection" only checks TCP connectivity — it does not perform the TLS handshake**, so it can pass while "Test Authentication" fails with `SSLHandshakeException`.

> **Full Tutorial**: [Keycloak LDAP Connection Troubleshooting: Complete Error Guide](https://www.iamdevbox.com/posts/keycloak-ldap-connection-troubleshooting-complete-guide/?utm_source=github&utm_medium=companion-repo&utm_campaign=keycloak-ldap-diagnostics) on IAMDevBox.com — covers every error code, Active Directory sub-codes, and directory-specific pitfalls (AD, OpenLDAP, FreeIPA) in detail.

## Quick Start

```bash
# 1. Clone
git clone https://github.com/IAMDevBox/keycloak-ldap-diagnostics.git
cd keycloak-ldap-diagnostics
chmod +x scripts/*.sh

# 2. Run the full diagnostic (TCP -> TLS -> bind)
./scripts/diagnose.sh ad.example.com 636 \
  "CN=keycloak-svc,CN=Users,DC=corp,DC=example,DC=com" \
  "DC=corp,DC=example,DC=com"

# 3. If SSLHandshakeException / PKIX path building failed:
./scripts/fix-import-ldap-cert.sh ad.example.com 636 /opt/keycloak/conf

# 4. If bind fails with "error code 49":
./scripts/decode-error-49.sh "$(cat keycloak-server.log)"
```

## Scripts

| Script | Description |
|--------|-------------|
| `scripts/diagnose.sh` | Runs the guide's 4-step debugging workflow: TCP connectivity, TLS/certificate chain, bind credential test, then prints the debug-logging commands to enable next |
| `scripts/decode-error-49.sh` | Extracts the Active Directory hex sub-code (`data 52e`, `data 525`, etc.) from a pasted error/log line and prints its meaning and fix |
| `scripts/fix-import-ldap-cert.sh` | Extracts the LDAP server's CA certificate and imports it into Keycloak's truststore — supports both PEM (Keycloak 22+/Quarkus) and JKS (older Keycloak) |
| `scripts/directory-config-reference.sh` | Prints the correct Keycloak LDAP User Federation field values for Active Directory, OpenLDAP, or FreeIPA — wrong values here are the #1 cause of silent 0-user sync results |

## Active Directory Error Code 49 Sub-Codes

| Sub-Code | Meaning | Fix |
|----------|---------|-----|
| `data 525` | User not found | Verify bind DN exists in AD |
| `data 52e` | Wrong password | Correct the bind credential |
| `data 530` | Logon not permitted at this time | Check AD time-of-day restrictions |
| `data 531` | Logon not permitted from this workstation | Check AD workstation restrictions |
| `data 532` | Password expired | Reset the service account password |
| `data 533` | Account disabled | Re-enable the account in AD |
| `data 701` | Account expired | Extend the account expiration date |
| `data 773` | User must reset password | Reset password, clear "must change" flag |

## Directory Type Comparison

```bash
./scripts/directory-config-reference.sh active-directory
./scripts/directory-config-reference.sh openldap
./scripts/directory-config-reference.sh freeipa
```

## Related Reading

- [Keycloak User Federation with LDAP and Active Directory](https://www.iamdevbox.com/posts/keycloak-user-federation-with-ldap-and-active-directory/) — initial setup guide
- [Keycloak Docker Compose Production Deployment Guide](https://www.iamdevbox.com/posts/keycloak-docker-compose-production-deployment-guide/)
- [ForgeRock DS Certificate Troubleshooting](https://github.com/IAMDevBox/forgerock-ds-cert-troubleshoot) — companion repo for the equivalent PKIX path error in ForgeRock DS

## License

MIT — see [LICENSE](LICENSE)
