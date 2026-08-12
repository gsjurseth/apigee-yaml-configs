#!/usr/bin/env bash
# deploy.sh -- import + deploy the REST basics templates.
# Requires ADC token (gcloud auth application-default login).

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

# Build if bundles don't exist
if [ ! -f /tmp/rest-01-hello-echo.zip ]; then
  bash "${DEMO_DIR}/build.sh"
fi

for row in \
  "1|rest-01-hello-echo|rest-01-hello-echo.zip" \
  "2|rest-02-api-key-passthrough|rest-02-api-key-passthrough.zip" \
  "3|rest-03-cors-and-quota|rest-03-cors-and-quota.zip"; do

  IFS='|' read -r num name bundle <<<"$row"

  # Skip if arg-filtered
  if [ $# -gt 0 ] && ! grep -qw "$num" <<<"$*"; then continue; fi

  echo "===== Stage ${num}: ${name} ====="
  import_resp=$(curl -sS -X POST -H "Authorization: Bearer $TOKEN" \
    -F "file=@/tmp/${bundle}" \
    "https://apigee.googleapis.com/v1/organizations/${APIGEE_ORG}/apis?name=${name}&action=import")
  revision=$(echo "$import_resp" | python3 -c "import sys,json; print(json.load(sys.stdin).get('revision','?'))")
  echo "  imported revision: ${revision}"
  if [ "$revision" = "?" ]; then
    echo "$import_resp" | head -c 400; echo
    continue
  fi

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
