#!/usr/bin/env bash
# deploy.sh -- import + deploy auth templates.
# Requires ADC token (gcloud auth application-default login).
#
# Usage:
#   ./deploy.sh              # all 7 templates
#   ./deploy.sh 01           # just federated Google
#   ./deploy.sh 01 05        # federated Google + OIDC Google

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

if [ ! -f /tmp/auth-01-federated-google.zip ]; then
  bash "${DEMO_DIR}/build.sh"
fi

for row in \
  "01|auth-01-federated-google|auth-01-federated-google.zip" \
  "02|auth-02-federated-entra|auth-02-federated-entra.zip" \
  "03|auth-03-federated-okta|auth-03-federated-okta.zip" \
  "04|auth-04-federated-auth0|auth-04-federated-auth0.zip" \
  "05|auth-05-oidc-google|auth-05-oidc-google.zip" \
  "06|auth-06-oidc-facebook|auth-06-oidc-facebook.zip" \
  "07|auth-07-oidc-linkedin|auth-07-oidc-linkedin.zip"; do

  IFS='|' read -r num name bundle <<<"$row"
  if [ $# -gt 0 ] && ! grep -qw "$num" <<<"$*"; then continue; fi

  echo "===== ${num}: ${name} ====="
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
