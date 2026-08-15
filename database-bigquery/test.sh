#!/usr/bin/env bash
# test.sh -- test deployed BigQuery proxies on Apigee.

set -euo pipefail

for var in APIGEE_HOSTNAME; do
  if [ -z "${!var:-}" ]; then
    echo "ERROR: set $var (e.g. export APIGEE_HOSTNAME=8.232.129.124.nip.io)" >&2
    exit 1
  fi
done

DEMO_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DEMO_DIR"

TOKEN=$(gcloud auth application-default print-access-token 2>/dev/null || true)
if [ -z "$TOKEN" ]; then
  echo "ERROR: Could not get Google application default access token. Run 'gcloud auth application-default login'." >&2
  exit 1
fi

# Stage 1: BigQuery Query Proxy (/v1/data)
if [ $# -eq 0 ] || grep -qw "1" <<<"$*"; then
  echo "===== Testing Stage 1: Direct BigQuery API Proxy (/v1/data) ====="
  curl -sS -X POST "https://${APIGEE_HOSTNAME}/v1/data" \
    -H "Authorization: Bearer ${TOKEN}" \
    -H 'Content-Type: application/json; charset=utf-8' \
    --data-binary @- << 'EOF' | python3 -m json.tool || true
{
  "query": "SELECT * FROM bigquery-public-data.cymbal_investments.trade_capture_report LIMIT 10",
  "useLegacySql": false,
  "maxResults": 10
}
EOF
  echo ""
fi

# Stage 2: BigQuery Transformed & Path-mapped Proxy (/v2/data)
if [ $# -eq 0 ] || grep -qw "2" <<<"$*"; then
  echo "===== Testing Stage 2: Transformed BigQuery API Proxy (/v2/data) ====="
  curl -sS "https://${APIGEE_HOSTNAME}/v2/data/cymbal_investments/trade_capture_report" \
    -H "Authorization: Bearer ${TOKEN}" | python3 -m json.tool || true
  echo ""
fi
