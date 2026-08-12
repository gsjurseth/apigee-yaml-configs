#!/usr/bin/env bash
# build.sh -- compile the auth templates locally.

set -euo pipefail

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
[[ -z "${GCLOUD_LIB}" ]] && { echo "ERROR: no AFT compiler found." >&2; exit 1; }

DEMO_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT_DIR="${OUT_DIR:-/tmp}"

python3 - <<PYEOF
import sys, os, yaml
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
    ('01-federated-google.yaml', 'auth-01-federated-google.zip'),
    ('02-federated-entra.yaml',  'auth-02-federated-entra.zip'),
    ('03-federated-okta.yaml',   'auth-03-federated-okta.zip'),
    ('04-federated-auth0.yaml',  'auth-04-federated-auth0.zip'),
    ('05-oidc-google.yaml',      'auth-05-oidc-google.zip'),
    ('06-oidc-facebook.yaml',    'auth-06-oidc-facebook.zip'),
    ('07-oidc-linkedin.yaml',    'auth-07-oidc-linkedin.zip'),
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
