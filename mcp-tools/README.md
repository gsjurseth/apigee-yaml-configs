# mcp-tools

MCP (Model Context Protocol) server examples using Apigee's
`ParsePayload` policy and PayloadOperations feature for per-tool
authorization, quota, and `tools/list` filtering.

Every request to an MCP server hits the same URL and carries the
operation in a JSON-RPC body. Traditional URL-path-based Apigee
policies can't govern that — `ParsePayload` (GA'd 2026) extracts the
operation into a flow variable so the standard `VerifyAPIKey` and
`Quota` policies can enforce per-tool rules.

## Stages

| Stage | Adds | Base path |
|:------|:-----|:----------|
| 1 | `ParsePayload` only, echoes extracted operation in response headers | `/v1/mcp-demo` |
| 2 | + `VerifyAPIKey` with `payloadOperationGroup` + per-tool Quota | `/mcp-v2` |
| 3 | + RFC 9728 Protected Resource Metadata (PRM) discovery endpoint | `/mcp-v3` |

## Feature files

| File | Purpose |
|:-----|:--------|
| `mcp-base.yaml` | Base ProxyEndpoint pointing at an MCP tool backend (defaults to `postman-echo` for demos) |
| `mcp-parsepayload.yaml` | `ParsePayload` in PreFlow + PostFlow echo of extracted operation/method/tool-name as `X-MCP-*` headers |
| `mcp-payloadops-auth.yaml` | `VerifyAPIKey` (matches operation against product) + `Quota` (`UseQuotaConfigInAPIProduct`). Skips both for the PRM well-known path so discovery works without a token. |
| `mcp-prm.yaml` | Serves `{BASE_PATH}/.well-known/oauth-protected-resource` as RFC 9728 JSON |

## Templates

| Template | Compose |
|:---------|:--------|
| `01-mcp-parsepayload-only.yaml` | base + parsepayload |
| `02-mcp-payloadops-and-quota.yaml` | + auth + product-based ops + quota |
| `03-mcp-with-prm.yaml` | + PRM discovery endpoint |

## Deploying

```bash
export APIGEE_ORG=geirs-spaces-demo
export APIGEE_ENV=foo
export GCP_PROJECT=geirs-spaces-demo
export APIGEE_HOSTNAME=35.201.66.122.nip.io

./build.sh
./deploy.sh              # all 3
./deploy.sh 1            # just parsepayload demo
```

For stages 2+ you also need an API Product with `payloadOperationGroup`:

```bash
./create-api-product.sh   # creates product + developer + app
                          # prints an API key to use
```

## Try it — Stage 1 (ParsePayload extraction)

```bash
curl -sSD - -o /dev/null -X POST "https://${APIGEE_HOSTNAME}/v1/mcp-demo" \
  -H "Content-Type: application/json" \
  -d '{"jsonrpc":"2.0","id":"r1","method":"tools/call",
       "params":{"name":"get_weather","arguments":{"loc":"SF"}}}' \
  | grep -iE "^HTTP|^x-mcp"
```

Expected:
```
HTTP/2 200
x-mcp-operation: tools/call/get_weather
x-mcp-method: tools/call
x-mcp-tool-name: get_weather
```

## Try it — Stage 2 (per-tool authorization)

The `create-api-product.sh` helper creates a product allowing
`tools/list`, `tools/call/get_weather`, `tools/call/forecast_weather`,
and `initialize`. Requests for other tools get 401.

```bash
KEY=<from create-api-product.sh>
URL=https://${APIGEE_HOSTNAME}/mcp-v2

# ALLOWED (product includes tools/call/get_weather)
curl -sS -w '\n%{http_code}\n' -X POST "$URL" \
  -H "Content-Type: application/json" -H "x-api-key: $KEY" \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/call",
       "params":{"name":"get_weather","arguments":{}}}'
# -> HTTP 200

# BLOCKED (product does NOT include tools/call/admin_reset)
curl -sS -w '\n%{http_code}\n' -X POST "$URL" \
  -H "Content-Type: application/json" -H "x-api-key: $KEY" \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/call",
       "params":{"name":"admin_reset"}}'
# -> HTTP 401 InvalidApiKeyForGivenResource
```

## Try it — Stage 3 (PRM discovery, no auth required)

```bash
curl -sS "https://${APIGEE_HOSTNAME}/mcp-v3/.well-known/oauth-protected-resource" \
  | python3 -m json.tool
```

Returns:
```json
{
    "resource": "https://your-apigee-host.example.com/mcp-v3",
    "authorization_servers": ["https://accounts.google.com"],
    "scopes_supported": ["openid", "mcp:tools"],
    "bearer_methods_supported": ["header"],
    "resource_documentation": "https://modelcontextprotocol.io/specification/basic/authorization"
}
```

MCP clients (VS Code, Claude Desktop, mcp-inspector) hit this endpoint
when they receive a 401 with a `WWW-Authenticate: Bearer resource_metadata="..."` header, per the MCP authorization spec.

## API Product shape (`payloadOperationGroup`)

The magic that makes stage 2/3 work — the API Product schema. See
`create-api-product.sh` for a working example. Each `operationConfig`
holds:

- `apiSource`: exact proxy name (e.g. `mcp-02-payloadops-and-quota`)
- `operations`: **exactly one** `{"operation": "<op-string>"}` per
  config (Apigee validates this — split multi-op configs into
  separate entries)
- `quota` (optional): `{"limit": "...", "interval": "...", "timeUnit": "..."}`
  — becomes the per-tool rate limit when `<UseQuotaConfigInAPIProduct
  stepName="..."/>` references the auth policy

## Configuring for a different IdP (PRM)

Override the PRM parameters in `03-mcp-with-prm.yaml`:

```yaml
parameters:
  - name: AUTHORIZATION_SERVER_URL
    default: https://your-tenant.auth0.com/    # or Entra, Okta, etc.
  - name: RESOURCE_URI
    default: https://your-apigee-host.example.com/mcp-v3
```

## Known limitations

- **`tools/list` filtering (`McpToolsFilterExecution`) isn't
  demonstrable with `postman-echo` as the backend.** postman-echo
  echoes the request back; it doesn't return an MCP `tools/list`
  response shape for the filter to trim. Point `MCP_BACKEND_URL` at a
  real MCP server (Python FastMCP, Node MCP SDK, or Apigee MCP
  hosted) to see the filter in action.
- **The default base path avoids `/mcp`** because Apigee has a
  built-in MCP handler at that path which intercepts JSON-RPC
  requests before your proxy runs. This repo uses `/v1/mcp-demo`,
  `/mcp-v2`, and `/mcp-v3` to sidestep the built-in handler.
- **Backend URL parameter** currently defaults to `postman-echo` for
  easy demos. In production you'd point at your tool implementation
  (Python FastMCP server, Node MCP SDK, Apigee-hosted OpenAPI shim,
  etc.).
