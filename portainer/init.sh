#!/bin/bash
set -e

PORTAINER_URL="http://portainer:9000"
AGENT_URL="tcp://${WORKER_IP}:9001"
ENV_NAME="spark-06ad"

echo "[portainer-init] Waiting for Portainer to be ready..."
until curl -sf "${PORTAINER_URL}/api/status" -o /dev/null; do
    sleep 3
done
echo "[portainer-init] Portainer is up."

STATUS=$(curl -sf -o /dev/null -w "%{http_code}" "${PORTAINER_URL}/api/users/admin/check" || true)

if [ "$STATUS" = "404" ]; then
    echo "[portainer-init] Initializing Portainer admin user..."
    curl -sf -X POST "${PORTAINER_URL}/api/users/admin/init" \
        -H "Content-Type: application/json" \
        -d "{\"Username\":\"${PORTAINER_ADMIN_USER}\",\"Password\":\"${PORTAINER_ADMIN_PASSWORD}\"}" \
        -o /dev/null
    echo "[portainer-init] Admin initialized."
else
    echo "[portainer-init] Admin already initialized (status: ${STATUS})."
fi

echo "[portainer-init] Authenticating..."
TOKEN=$(curl -sf -X POST "${PORTAINER_URL}/api/auth" \
    -H "Content-Type: application/json" \
    -d "{\"Username\":\"${PORTAINER_ADMIN_USER}\",\"Password\":\"${PORTAINER_ADMIN_PASSWORD}\"}" \
    | grep -o '"jwt":"[^"]*"' | cut -d'"' -f4)

if [ -z "$TOKEN" ]; then
    echo "[portainer-init] ERROR: Failed to authenticate."
    exit 1
fi
echo "[portainer-init] Authenticated."

EXISTING=$(curl -sf "${PORTAINER_URL}/api/endpoints" \
    -H "Authorization: Bearer ${TOKEN}" \
    | grep -o "\"Name\":\"${ENV_NAME}\"" || true)

if [ -n "$EXISTING" ]; then
    echo "[portainer-init] Environment '${ENV_NAME}' already exists. Nothing to do."
    exit 0
fi

echo "[portainer-init] Adding ${ENV_NAME} as Agent environment (${AGENT_URL})..."
curl -sf -X POST "${PORTAINER_URL}/api/endpoints" \
    -H "Authorization: Bearer ${TOKEN}" \
    -H "Content-Type: application/json" \
    -d "{
        \"Name\": \"${ENV_NAME}\",
        \"EndpointCreationType\": 2,
        \"URL\": \"${AGENT_URL}\",
        \"TLS\": false
    }" \
    -o /dev/null

echo "[portainer-init] Environment '${ENV_NAME}' added successfully."
