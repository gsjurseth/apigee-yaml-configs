# rest-basics

Minimal REST proxy patterns demonstrating the everyday Apigee building
blocks: request forwarding, API key auth, CORS, and rate limiting.
Great starting point for a new proxy.

## Stages

| Stage | Adds | Base path |
|:------|:-----|:----------|
| 1 | Bare pass-through to `postman-echo.com` | `/v1/hello` |
| 2 | + `VerifyAPIKey` (401 on missing/invalid key) | `/v1/hello-authn` |
| 3 | + CORS (preflight + response headers) + Quota (60 req/min per IP) | `/v1/hello-full` |

## Files

**Feature files:**

| File | Purpose |
|:-----|:--------|
| `rest-base.yaml` | Base ProxyEndpoint at `{BASE_PATH}` |
| `target-httpbin.yaml` | Public request-echo target (defaults to `postman-echo.com` which is more reliable than `httpbin.org`) |
| `api-key-auth.yaml` | `VerifyAPIKey` on `x-api-key` header in PreFlow |
| `cors.yaml` | CORS preflight handler (RaiseFault with 204 on OPTIONS) + PostFlow that adds `Access-Control-Allow-Origin` header |
| `quota.yaml` | Rolling-window Quota with parameterized limit, interval, time unit, and identifier |

**Templates:**

| File | Compose |
|:-----|:--------|
| `01-hello-echo.yaml` | base + httpbin |
| `02-api-key-passthrough.yaml` | stage 1 + api-key-auth |
| `03-cors-and-quota.yaml` | stage 1 + cors + quota |

## Deploying

```bash
export APIGEE_ORG=geirs-spaces-demo
export APIGEE_ENV=foo
export GCP_PROJECT=geirs-spaces-demo
export APIGEE_HOSTNAME=35.201.66.122.nip.io

./build.sh          # -> /tmp/rest-0N-*.zip
./deploy.sh         # deploys all three
./deploy.sh 1 3     # deploys just stages 1 and 3
```

Stage 2 requires an existing Apigee developer + app + API product
linked to the proxy — see
[Apigee docs on developer apps](https://cloud.google.com/apigee/docs/api-platform/publish/creating-apps-surface-your-api).
Without one, all requests to `/v1/hello-authn` will 401 (which is
correct behavior).

## Try it

```bash
# Stage 1: request/response echo
curl -sS "https://${APIGEE_HOSTNAME}/v1/hello/get?foo=bar" | python3 -m json.tool

# Stage 2: API key check (expect 401 without a real key)
curl -sSi "https://${APIGEE_HOSTNAME}/v1/hello-authn/get"

# Stage 3: CORS preflight (should return 204 with CORS headers)
curl -sSi -X OPTIONS "https://${APIGEE_HOSTNAME}/v1/hello-full/get" \
  -H "Origin: https://example.com" \
  -H "Access-Control-Request-Method: POST"

# Stage 3: trigger rate limit (60/min default, 70 concurrent calls -> mostly 429s)
for i in $(seq 1 70); do
  curl -sSo /dev/null -w '%{http_code}\n' \
    "https://${APIGEE_HOSTNAME}/v1/hello-full/get" &
done | sort | uniq -c
```

## Customizing

**Swap the target:** override `ECHO_URL` in the template:

```yaml
parameters:
  - name: ECHO_URL
    default: https://your-real-backend.example.com
```

**Change quota limits:** override `QUOTA_LIMIT`, `QUOTA_INTERVAL`,
`QUOTA_TIME_UNIT` in the template. Use `QUOTA_IDENTIFIER=client_id`
if you've stacked in `api-key-auth.yaml` (per-consumer buckets
instead of per-IP).

**Restrict CORS origins:** override `ALLOWED_ORIGIN` to your specific
origin instead of `*`.

## Known limitations

- **`X-RateLimit-Remaining` header is omitted.** The Apigee variable
  name for remaining calls under the AFT namespace convention needs
  verification via a live Trace session. Only `X-RateLimit-Limit` is
  emitted. Add remaining once you've confirmed the variable name in
  your environment.
- **Some rate-limit tests may see 504s from `postman-echo`.**
  postman-echo throttles concurrent load — 504s are the target
  service protecting itself, not the proxy failing.
