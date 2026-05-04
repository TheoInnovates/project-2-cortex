#!/bin/bash
set -e

KCADM="/opt/keycloak/bin/kcadm.sh"
KC_URL="http://keycloak:8080"

echo "[init] Logging in as bootstrap admin (${KC_BOOTSTRAP_ADMIN_USERNAME})..."
"$KCADM" config credentials \
  --server "$KC_URL" \
  --realm master \
  --user "$KC_BOOTSTRAP_ADMIN_USERNAME" \
  --password "$KC_BOOTSTRAP_ADMIN_PASSWORD"

# Check for permanent admin using exact username match
EXISTING=$("$KCADM" get users --target-realm master \
  --query "username=${KC_PERM_ADMIN_USERNAME}&exact=true" \
  --fields id 2>/dev/null | grep -c '"id"' || true)

if [ "$EXISTING" -eq 0 ]; then
  echo "[init] Creating permanent admin: ${KC_PERM_ADMIN_USERNAME}..."
  "$KCADM" create users \
    --target-realm master \
    -s "username=${KC_PERM_ADMIN_USERNAME}" \
    -s email=theodoreforrester1@comcast.net \
    -s firstName=Theodore \
    -s lastName=Forrester \
    -s enabled=true \
    -s emailVerified=true

  "$KCADM" set-password \
    --target-realm master \
    --username "$KC_PERM_ADMIN_USERNAME" \
    --new-password "$KC_PERM_ADMIN_PASSWORD"

  "$KCADM" add-roles \
    --target-realm master \
    --uusername "$KC_PERM_ADMIN_USERNAME" \
    --rolename admin

  echo "[init] Permanent admin '${KC_PERM_ADMIN_USERNAME}' created."
else
  echo "[init] Permanent admin '${KC_PERM_ADMIN_USERNAME}' already exists, skipping."
fi

# Delete bootstrap admin — exact=true does not work for bootstrap users, use prefix query
# Safe because nothing else starts with KC_BOOTSTRAP_ADMIN_USERNAME
BOOTSTRAP_ID=$("$KCADM" get users --target-realm master \
  --query "username=${KC_BOOTSTRAP_ADMIN_USERNAME}" \
  --fields id 2>/dev/null \
  | tr -d ' \n[]{}' \
  | grep -o '"id":"[^"]*"' \
  | cut -d'"' -f4 || true)

if [ -n "$BOOTSTRAP_ID" ]; then
  echo "[init] Deleting bootstrap admin '${KC_BOOTSTRAP_ADMIN_USERNAME}' (id: ${BOOTSTRAP_ID})..."
  "$KCADM" delete "users/${BOOTSTRAP_ID}" --target-realm master
  echo "[init] Bootstrap admin deleted."
else
  echo "[init] Bootstrap admin not found, already removed."
fi

echo "[init] Done."
