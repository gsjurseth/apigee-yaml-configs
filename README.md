# apigee-yaml-configs

A curated collection of Apigee Feature Template (AFT) examples that
compose reusable YAML feature files into complete API proxies. Each
subdirectory is a self-contained example set with its own `build.sh`,
`deploy.sh`, and README.

All examples use the format accepted by `gcloud beta apigee apis import
--from-template` (Apigee's YAML-based proxy authoring surface). Every
example in this repo compiles cleanly and, where possible, has been
tested end-to-end against a live Apigee X environment.

## What's an Apigee Feature Template?

An AFT is a YAML file that composes small, reusable "feature" files
into a complete API proxy. The idea:

```yaml
# my-proxy.yaml
gateway: apigee
schemaVersion: 1.0.0
name: my-proxy
features:
  - base.yaml           # <- your ProxyEndpoint definition
  - auth.yaml           # <- adds VerifyAPIKey to PreFlow
  - cors.yaml           # <- adds CORS preflight + response headers
  - quota.yaml          # <- adds rate limiting
  - target-backend.yaml # <- your TargetEndpoint
```

Then:

```bash
gcloud beta apigee apis import my-proxy \
  --from-template=my-proxy.yaml \
  --organization=$APIGEE_ORG
```

...gets you a deployable Apigee proxy bundle. Adding a new capability
(logging, threat protection, another target) is one line in `features:`.

Templates can override feature parameters via a `parameters:` block,
making the same feature reusable across dev/stage/prod with different
values.

## Repository layout

```
apigee-yaml-configs/
├── README.md                    <-- you are here
├── llm-routing/                 <-- Multi-provider AI Gateway (OpenAI + Vertex)
│   ├── README.md
│   ├── llm-*.yaml               <-- feature files
│   ├── target-*.yaml
│   ├── 0N-*.yaml                <-- progressive templates (4 stages)
│   ├── build.sh
│   ├── deploy-stages-1-3.sh
│   └── routing-diagnostic.sh
├── rest-basics/                 <-- Minimal REST proxy patterns
│   ├── README.md
│   ├── rest-base.yaml
│   ├── target-httpbin.yaml
│   ├── api-key-auth.yaml
│   ├── cors.yaml
│   ├── quota.yaml
│   ├── 0N-*.yaml                <-- 3 progressive templates
│   ├── build.sh
│   └── deploy.sh
├── auth/                        <-- Federated JWT + OIDC social login
│   ├── README.md
│   ├── auth-base.yaml
│   ├── federated-jwt.yaml       <-- pluggable JWT verifier
│   ├── oidc-login.yaml          <-- authorization code flow mediator
│   ├── 01-federated-google.yaml
│   ├── 02-federated-entra.yaml
│   ├── 03-federated-okta.yaml
│   ├── 04-federated-auth0.yaml
│   ├── 05-oidc-google.yaml
│   ├── 06-oidc-facebook.yaml
│   ├── 07-oidc-linkedin.yaml
│   ├── build.sh
│   └── deploy.sh
└── mcp-tools/                   <-- MCP servers with PayloadOperations
    ├── README.md
    ├── mcp-base.yaml
    ├── mcp-parsepayload.yaml    <-- ParsePayload policy
    ├── mcp-payloadops-auth.yaml <-- auth + per-tool authorization
    ├── mcp-prm.yaml             <-- RFC 9728 discovery endpoint
    ├── 01-mcp-parsepayload-only.yaml
    ├── 02-mcp-payloadops-and-quota.yaml
    ├── 03-mcp-with-prm.yaml
    ├── build.sh
    ├── deploy.sh
    └── create-api-product.sh    <-- creates product w/ payloadOperationGroup
```

## Prerequisites

- **Apigee X organization + environment** — the examples were tested
  against `geirs-spaces-demo/foo` but should work on any Apigee X org.
- **gcloud CLI** with Application Default Credentials (see auth pitfall
  below).
- **Python 3** for the local template compilation in each `build.sh`.
- A runtime service account (default:
  `apigee-aft-runtime@${GCP_PROJECT}.iam.gserviceaccount.com`) that
  Apigee will impersonate for target calls.

## Common workflow

```bash
export APIGEE_ORG=your-apigee-org
export APIGEE_ENV=your-env-name
export GCP_PROJECT=your-gcp-project
export APIGEE_HOSTNAME=your-runtime-hostname   # for live tests

cd llm-routing/     # or rest-basics/, auth/, mcp-tools/
./build.sh          # compiles YAML -> bundle zips in /tmp
./deploy.sh         # imports + deploys to Apigee (idempotent)
```

## Auth pitfall (important for corp workstations)

`gcloud auth print-access-token` returns a Google-internal token that
Apigee's public API rejects with `ACCESS_TOKEN_TYPE_UNSUPPORTED`. Use
`gcloud auth application-default print-access-token` instead — it
returns a proper OAuth 2.0 token that Apigee accepts.

Additionally, `gcloud beta apigee apis import` and related commands
sometimes fail even with `use_application_default_credentials = true`
set in gcloud config. All `deploy.sh` scripts in this repo bypass
gcloud and hit the REST API directly with the ADC token, so they work
reliably.

## Compatibility

- Apigee X: verified
- Apigee Hybrid: expected to work (same policy shapes); untested here
- Apigee Edge: NOT supported (uses AFT features Edge doesn't have,
  and Edge is being deprecated)

## Contributing new examples

1. Create a new subdirectory under the root.
2. Add feature files (`*.yaml` with `type: feature`) and templates
   (`*.yaml` without `type:`, referencing features under `features:`).
3. Write a `build.sh` that compiles the templates to bundles.
4. Write a `deploy.sh` that imports + deploys them.
5. Write a `README.md` explaining the pattern, prerequisites, and
   example curl commands.
6. Test on a real Apigee environment before committing.

## License

Apache 2.0. See `LICENSE` (add one before making the repo public).
