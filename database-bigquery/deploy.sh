#!/usr/bin/env bash
# deploy.sh -- deploy BigQuery API proxies to Apigee using gcloud.

set -euo pipefail

for var in APIGEE_ORG APIGEE_ENV; do
  if [ -z "${!var:-}" ]; then
    echo "ERROR: set $var (e.g. export $var=my-value)" >&2
    exit 1
  fi
done

DEMO_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DEMO_DIR"

for row in \
  "1|bigquery-v1" \
  "2|bigquery-v2"; do

  IFS='|' read -r num api <<<"$row"

  # Skip if stage filtered
  if [ $# -gt 0 ] && ! grep -qw "$num" <<<"$*"; then
    continue
  fi

  echo "===== Deploying Stage ${num}: ${api} ====="
  gcloud apigee apis deploy \
    --api="$api" \
    --environment="$APIGEE_ENV" \
    --organization="$APIGEE_ORG" \
    --override
done
