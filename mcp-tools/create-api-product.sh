#!/usr/bin/env bash
# create-api-product.sh -- creates an example API Product with a
# payloadOperationGroup so the MCP proxy can enforce per-tool
# authorization and quota (and filter tools/list responses).
#
# Also creates a demo developer + app so you have a working API key.
#
# Usage:
#   export APIGEE_ORG=geirs-spaces-demo
#   ./create-api-product.sh
#
# Prints the API key on success. Use it as x-api-key header on MCP calls.

set -uo pipefail

: "${APIGEE_ORG:?set APIGEE_ORG}"
PROXY_NAME="${PROXY_NAME:-mcp-02-payloadops-and-quota}"
PRODUCT_NAME="${PRODUCT_NAME:-mcp-weather-tools}"
DEVELOPER_EMAIL="${DEVELOPER_EMAIL:-mcp-demo@example.com}"
APP_NAME="${APP_NAME:-mcp-weather-app}"

TOKEN=$(gcloud auth application-default print-access-token 2>/dev/null)
[ -z "$TOKEN" ] && { echo "gcloud auth application-default login first" >&2; exit 1; }

# ---- 1. API Product with payloadOperationGroup -------------------------
echo "=== Creating API Product '${PRODUCT_NAME}' ==="
cat > /tmp/product.json <<JSON
{
  "name": "${PRODUCT_NAME}",
  "displayName": "MCP Weather Tools (demo)",
  "approvalType": "auto",
  "environments": ["${APIGEE_ENV:-foo}"],
  "payloadOperationGroup": {
    "operationConfigs": [
      {
        "apiSource": "${PROXY_NAME}",
        "operations": [
          { "operation": "tools/list" }
        ],
        "quota": { "limit": "300", "interval": "1", "timeUnit": "minute" }
      },
      {
        "apiSource": "${PROXY_NAME}",
        "operations": [
          { "operation": "tools/call/get_weather" }
        ],
        "quota": { "limit": "1000", "interval": "1", "timeUnit": "minute" }
      },
      {
        "apiSource": "${PROXY_NAME}",
        "operations": [
          { "operation": "tools/call/forecast_weather" }
        ],
        "quota": { "limit": "10", "interval": "1", "timeUnit": "minute" }
      },
      {
        "apiSource": "${PROXY_NAME}",
        "operations": [
          { "operation": "initialize" }
        ]
      },
      {
        "apiSource": "${PROXY_NAME}",
        "operations": [
          { "operation": "notifications/initialized" }
        ]
      }
    ]
  }
}
JSON

curl -sS -X POST -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  "https://apigee.googleapis.com/v1/organizations/${APIGEE_ORG}/apiproducts" \
  -d @/tmp/product.json \
  | python3 -c "
import sys, json
d = json.load(sys.stdin)
if d.get('error'): print(f'  ERROR: {d[\"error\"][\"message\"]}')
else: print(f'  created: {d.get(\"name\")}')"

# ---- 2. Developer -----------------------------------------------------
echo "=== Creating developer '${DEVELOPER_EMAIL}' ==="
cat > /tmp/dev.json <<JSON
{
  "email": "${DEVELOPER_EMAIL}",
  "firstName": "MCP",
  "lastName": "Demo",
  "userName": "mcp-demo"
}
JSON
curl -sS -X POST -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  "https://apigee.googleapis.com/v1/organizations/${APIGEE_ORG}/developers" \
  -d @/tmp/dev.json \
  | python3 -c "
import sys, json
d = json.load(sys.stdin)
if d.get('error'): print(f'  {d[\"error\"].get(\"message\",\"?\")[:100]}')
else: print(f'  created: {d.get(\"email\")}')"

# ---- 3. Developer app w/ product binding ---------------------------
echo "=== Creating app '${APP_NAME}' ==="
cat > /tmp/app.json <<JSON
{
  "name": "${APP_NAME}",
  "apiProducts": ["${PRODUCT_NAME}"]
}
JSON
APP_RESP=$(curl -sS -X POST -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  "https://apigee.googleapis.com/v1/organizations/${APIGEE_ORG}/developers/${DEVELOPER_EMAIL}/apps" \
  -d @/tmp/app.json)
API_KEY=$(echo "$APP_RESP" | python3 -c "
import sys, json
d = json.load(sys.stdin)
if d.get('error'): print(f'  ERROR: {d[\"error\"][\"message\"]}', file=sys.stderr)
else:
    creds = d.get('credentials', [])
    if creds: print(creds[0].get('consumerKey', ''))")

echo
if [ -n "$API_KEY" ]; then
  echo "SUCCESS. Try:"
  echo
  echo "  curl -sS \"https://\${APIGEE_HOSTNAME}/mcp-v2\" \\"
  echo "    -H \"Content-Type: application/json\" \\"
  echo "    -H \"x-api-key: ${API_KEY}\" \\"
  echo "    -d '{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}'"
  echo
  echo "API key: ${API_KEY}"
else
  echo "App creation failed. Response:"
  echo "$APP_RESP" | head -c 400
  echo
fi
