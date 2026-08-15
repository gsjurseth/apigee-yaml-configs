#!/usr/bin/env bash
# build.sh -- import/build BigQuery templates to Apigee using gcloud.

set -euo pipefail

for var in APIGEE_ORG; do
  if [ -z "${!var:-}" ]; then
    echo "ERROR: set $var (e.g. export APIGEE_ORG=ai-portals-solution)" >&2
    exit 1
  fi
done

DEMO_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DEMO_DIR"

for row in \
  "1|bigquery-v1|01-bigquery-query.yaml" \
  "2|bigquery-v2|02-bigquery-transform.yaml"; do

  IFS='|' read -r num api template <<<"$row"

  # Skip if stage filtered
  if [ $# -gt 0 ] && ! grep -qw "$num" <<<"$*"; then
    continue
  fi

  echo "===== Importing Stage ${num}: ${api} (${template}) ====="
  gcloud beta apigee apis import "$api" \
    --from-template="$template" \
    --organization="$APIGEE_ORG"
done
