#!/usr/bin/env bash
# deploy.sh -- import + deploy MCP templates.
# Requires ADC token (gcloud auth application-default login).
#
# Usage:
#   ./deploy.sh              # deploys all three stages
#   ./deploy.sh 1            # just parsepayload
#   ./deploy.sh 1 3          # stages 1 and 3

set -uo pipefail

for var in APIGEE_ORG APIGEE_ENV GCP_PROJECT; do
  if [ -z "${!var:-}" ]; then
    echo "ERROR: set $var (e.g. export $var=geirs-spaces-demo)" >&2; exit 1
  fi
done

TOKEN=$(gcloud auth application-default print-access-token 2>/dev/null)
[ -z "$TOKEN" ] && { echo "ERROR: run 'gcloud auth application-default login'" >&2; exit 1; }

RUNTIME_SA="${RUNTIME_SA:-apigee-aft-runtime@${GCP_PROJECT}.iam.gserviceaccount.com}"
DEMO_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ ! -f /tmp/mcp-01-parsepayload-only.zip ]; then
  bash "${DEMO_DIR}/build.sh"
fi

for row in \
  "1|mcp-01-parsepayload-only|mcp-01-parsepayload-only.zip" \
  "2|mcp-02-payloadops-and-quota|mcp-02-payloadops-and-quota.zip" \
  "3|mcp-03-with-prm|mcp-03-with-prm.zip"; do

  IFS='|' read -r num name bundle <<<"$row"
  if [ $# -gt 0 ] && ! grep -qw "$num" <<<"$*"; then continue; fi

  echo "===== Stage ${num}: ${name} ====="
  revision=$(curl -sS -X POST -H "Authorization: Bearer $TOKEN" \
    -F "file=@/tmp/${bundle}" \
    "https://apigee.googleapis.com/v1/organizations/${APIGEE_ORG}/apis?name=${name}&action=import" \
    | python3 -c "import sys,json; print(json.load(sys.stdin).get('revision','?'))")
  echo "  revision: ${revision}"
  [ "$revision" = "?" ] && continue

  curl -sS -X POST -H "Authorization: Bearer $TOKEN" \
    "https://apigee.googleapis.com/v1/organizations/${APIGEE_ORG}/environments/${APIGEE_ENV}/apis/${name}/revisions/${revision}/deployments?serviceAccount=${RUNTIME_SA}&override=true" > /dev/null

  for i in $(seq 1 12); do
    sleep 5
    state=$(curl -sS -H "Authorization: Bearer $TOKEN" \
      "https://apigee.googleapis.com/v1/organizations/${APIGEE_ORG}/environments/${APIGEE_ENV}/apis/${name}/revisions/${revision}/deployments" \
      | python3 -c "import sys,json; print(json.load(sys.stdin).get('state','?'))")
    echo "  poll ${i}/12: state=${state}"
    [ "$state" = "READY" ] && break
  done
done
