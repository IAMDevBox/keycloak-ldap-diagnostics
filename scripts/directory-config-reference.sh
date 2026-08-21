#!/bin/bash
# =============================================================================
# Print the correct Keycloak LDAP User Federation settings for a given
# directory type. Wrong values here (especially Username LDAP Attribute and
# UUID Attribute) are the most common cause of "0 imported, 0 updated" sync
# results with no error message.
#
# Usage: ./directory-config-reference.sh <active-directory|openldap|freeipa>
#
# Full tutorial: https://www.iamdevbox.com/posts/keycloak-ldap-connection-troubleshooting-complete-guide/
# =============================================================================

set -uo pipefail

DIR_TYPE="${1:-}"

print_ad() {
  cat <<'EOF'
Active Directory — Keycloak LDAP User Federation settings
  Vendor:                  Active Directory
  Username LDAP Attribute: sAMAccountName
  UUID LDAP Attribute:     objectGUID
  User Object Classes:     person, organizationalPerson, user
  Users DN:                CN=Users,DC=corp,DC=com
  Group Object Classes:    group
  Pagination:              ON (required — AD default size limit is 1000)
  Password changes:        LDAPS (port 636) required, else error code 53 WILL_NOT_PERFORM

AD-specific pitfalls:
  - Test Authentication counts as a login attempt -> can trigger account lockout
  - Bind DN accepts full DN OR UPN format (user@domain.com)
  - Multi-domain forest -> use Global Catalog port 3268/3269 to avoid referral errors
EOF
}

print_openldap() {
  cat <<'EOF'
OpenLDAP — Keycloak LDAP User Federation settings
  Vendor:                  Other
  Username LDAP Attribute: uid
  UUID LDAP Attribute:     entryUUID
  User Object Classes:     inetOrgPerson, organizationalPerson
  Users DN:                ou=people,dc=example,dc=com
  Group Object Classes:    groupOfNames
  Pagination:              Optional (disable if you see SizeLimitExceededException)
  Password changes:        Depends on server config; LDAPS recommended

OpenLDAP-specific pitfalls:
  - entryUUID may require the entryUUID overlay on older versions
  - Passwords stored in plaintext unless the ppolicy overlay is configured
EOF
}

print_freeipa() {
  cat <<'EOF'
FreeIPA — Keycloak LDAP User Federation settings
  Vendor:                  Red Hat Directory Server
  Username LDAP Attribute: uid
  UUID LDAP Attribute:     ipaUniqueID
  User Object Classes:     inetOrgPerson, organizationalPerson, person
  Users DN:                cn=users,cn=accounts,dc=example,dc=com
  Group Object Classes:    groupofnames
  Pagination:              Optional
  Password changes:        LDAPS recommended

FreeIPA-specific pitfalls:
  - ipaUniqueID must be set manually — Keycloak does not auto-detect it
  - Note the extra cn=accounts level in the Users DN
EOF
}

case "$DIR_TYPE" in
  active-directory|ad) print_ad ;;
  openldap) print_openldap ;;
  freeipa) print_freeipa ;;
  *)
    echo "Usage: $0 <active-directory|openldap|freeipa>"
    echo ""
    echo "Prints the correct Keycloak LDAP User Federation field values for the given directory type."
    exit 1
    ;;
esac
