#!/bin/bash
# =============================================================================
# Decode Active Directory "LDAP: error code 49" sub-codes
#
# Error code 49 is the generic bind failure. AD appends a hex sub-code
# (e.g. "data 52e") to the error that reveals the real cause. This script
# extracts the sub-code from a pasted error message or log line and prints
# the meaning + fix.
#
# Usage:
#   ./decode-error-49.sh "<full error text or log line>"
#   echo "<error text>" | ./decode-error-49.sh
#
# Full tutorial: https://www.iamdevbox.com/posts/keycloak-ldap-connection-troubleshooting-complete-guide/
# =============================================================================

set -uo pipefail

INPUT="${1:-$(cat)}"

SUBCODE=$(echo "$INPUT" | grep -oE 'data [0-9a-f]{2,4}' | head -1 | awk '{print $2}')

if [[ -z "$SUBCODE" ]]; then
  echo "No AD sub-code (e.g. 'data 52e') found in the input."
  echo "Paste the full Keycloak server log line containing 'AcceptSecurityContext error, data XXX'."
  exit 1
fi

echo "Sub-code found: data ${SUBCODE}"
echo ""

case "$SUBCODE" in
  525) echo "Meaning: User not found"
       echo "Fix:     Verify the bind DN exists in AD. Check for typos in CN/OU/DC path." ;;
  52e) echo "Meaning: Wrong password"
       echo "Fix:     Correct the bind credential. Re-test with ldapsearch before saving in Keycloak — repeated failed Test Authentication clicks count as login attempts and can lock the account." ;;
  530) echo "Meaning: Logon not permitted at this time"
       echo "Fix:     Check AD logon-hours restrictions on the bind account." ;;
  531) echo "Meaning: Logon not permitted from this workstation"
       echo "Fix:     Check AD workstation restrictions (logonWorkstations attribute) on the bind account." ;;
  532) echo "Meaning: Password expired"
       echo "Fix:     Reset the service account password in AD, then update it in Keycloak's LDAP provider settings." ;;
  533) echo "Meaning: Account disabled"
       echo "Fix:     Re-enable the bind account in Active Directory." ;;
  701) echo "Meaning: Account expired"
       echo "Fix:     Extend the account expiration date in AD (Account tab -> Account expires)." ;;
  773) echo "Meaning: User must reset password"
       echo "Fix:     Log in as the service account and reset the password, or clear the 'User must change password at next logon' flag." ;;
  773*) echo "Meaning: User must reset password (variant sub-code)"
       echo "Fix:     Same as 773 — clear the must-change-password flag." ;;
  *) echo "Unrecognized sub-code: ${SUBCODE}"
     echo "Check Microsoft's LDAP bind error reference for the full sub-code table." ;;
esac
