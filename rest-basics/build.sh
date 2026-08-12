#!/usr/bin/env bash
# build.sh -- compile the REST basics templates locally.
# Local compile is equivalent to what `gcloud beta apigee apis import
# --from-template` does server-side.
#
# Usage:
#   ./build.sh
#   OUT_DIR=/tmp/rest ./build.sh

set -euo pipefail

# Locate the gcloud AFT compiler.
GCLOUD_LIB=""
for candidate in \
    /usr/lib/google-cloud-sdk/lib \
    /google/data/ro/teams/apigee/gcloud-sdk/lib \
    "$(gcloud info --format='value(installation.sdk_root)' 2>/dev/null)/lib"; do
  if [[ -d "${candidate}/googlecloudsdk/command_lib/apigee/aft" ]]; then
    GCLOUD_LIB="${candidate}"
    break
  fi
done
if [[ -z "${GCLOUD_LIB}" ]]; then
  echo "ERROR: could not find gcloud AFT compiler library." >&2
  exit 1
fi

DEMO_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="${OUT_DIR:-/tmp}"

python3 - <<PYEOF
import sys, os, yaml, zipfile, io
sys.path.insert(0, '${GCLOUD_LIB}')
from googlecloudsdk.command_lib.apigee.aft import models, compiler, converter

DEMO_DIR = '${DEMO_DIR}'
OUT_DIR = '${OUT_DIR}'

def compile_template(template_path):
    with open(template_path) as f:
        template = models.from_dict(models.Template, yaml.safe_load(f))
    tmpl_dir = os.path.dirname(template_path) or '.'
    features = [
        models.from_dict(models.Feature, yaml.safe_load(open(os.path.join(tmpl_dir, ff))))
        for ff in template.features
    ]
    proxy = compiler.ApigeeCompiler().compile(template, features, {})
    return converter.proxy_to_bundle(proxy)

templates = [
    ('01-hello-echo.yaml',         'rest-01-hello-echo.zip'),
    ('02-api-key-passthrough.yaml','rest-02-api-key-passthrough.zip'),
    ('03-cors-and-quota.yaml',     'rest-03-cors-and-quota.zip'),
]
for tmpl_name, out_name in templates:
    tmpl_path = os.path.join(DEMO_DIR, tmpl_name)
    out_path = os.path.join(OUT_DIR, out_name)
    try:
        bundle = compile_template(tmpl_path)
        with open(out_path, 'wb') as f:
            f.write(bundle)
        print(f'  {tmpl_name:35}  ->  {out_path}  ({len(bundle)} bytes)')
    except Exception as e:
        print(f'  {tmpl_name:35}  FAILED: {e}')
PYEOF
