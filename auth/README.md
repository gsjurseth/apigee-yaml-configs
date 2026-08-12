# auth

Two complementary auth patterns implemented as reusable AFT features:

1. **Federated JWT verification** (`federated-jwt.yaml`) — validate
   access tokens issued by any OIDC-compliant IdP (Entra, Okta,
   Auth0, Google, Cognito, Ping, ...) using JWKS discovery.
2. **OIDC authorization code flow** (`oidc-login.yaml`) — a mediator
   proxy that runs the browser login handshake (`/login` → IdP →
   `/callback` → session cookie → `/me`) for any OIDC IdP.

Both features are entirely parameter-driven. Swap IdPs by overriding
`ISSUER`, `JWKS_URI`, `AUDIENCE` (federated) or `AUTH_ENDPOINT`,
`TOKEN_ENDPOINT`, `CLIENT_ID`, `SCOPES` (OIDC). No code changes.

## Feature files

| File | Purpose |
|:-----|:--------|
| `auth-base.yaml` | Base ProxyEndpoint pointing at `postman-echo` so demo requests echo back what claims were promoted to headers |
| `federated-jwt.yaml` | Extracts Bearer token, verifies signature against `{JWKS_URI}`, enforces `iss` + `aud`, promotes `sub`/`iss`/`scope`/`email` to `X-Auth-*` headers |
| `oidc-login.yaml` | Adds `/login`, `/callback`, `/me` endpoints implementing OIDC auth code flow. KVM-backed client secret. |

## Templates — Federated JWT (validates existing tokens)

| Template | IdP | Notes |
|:---------|:----|:------|
| `01-federated-google.yaml` | Google Identity | Works with `gcloud auth print-identity-token` |
| `02-federated-entra.yaml` | Microsoft Entra (Azure AD) v2 | Replace `{TENANT_ID}` placeholder |
| `03-federated-okta.yaml` | Okta | Replace `your-tenant.okta.com` |
| `04-federated-auth0.yaml` | Auth0 | Issuer has trailing slash — match exactly |

## Templates — OIDC login (interactive auth code flow)

| Template | IdP | Notes |
|:---------|:----|:------|
| `05-oidc-google.yaml` | Google | Register OAuth client, set redirect URI, store secret in KVM |
| `06-oidc-facebook.yaml` | Facebook (Graph API v18) | Not OIDC-compliant — returns access token only, no ID token |
| `07-oidc-linkedin.yaml` | LinkedIn (Sign In with OIDC) | Requires "Sign In with LinkedIn using OpenID Connect" product enabled |

## Deploying

```bash
export APIGEE_ORG=geirs-spaces-demo
export APIGEE_ENV=foo
export GCP_PROJECT=geirs-spaces-demo
export APIGEE_HOSTNAME=35.201.66.122.nip.io

./build.sh
./deploy.sh              # all 7
./deploy.sh 01           # just federated Google
./deploy.sh 05 06 07     # just the OIDC templates
```

## Federated JWT — try it

```bash
# Google ID token (any account works but AUD must match the token)
TOKEN=$(gcloud auth print-identity-token)
curl -sS -H "Authorization: Bearer $TOKEN" \
  "https://${APIGEE_HOSTNAME}/v1/auth-google/get" | python3 -m json.tool
```

Expected response shows the echoed headers Apigee promoted:
```json
{
  "headers": {
    "x-auth-subject": "101918...",
    "x-auth-email":   "you@your-domain.com",
    "x-auth-issuer":  "https://accounts.google.com",
    "x-auth-scope":   ""
  }
}
```

The template's default `AUDIENCE` is a placeholder — override it to
your OAuth client ID when deploying:

```bash
# override AUDIENCE at deploy time by editing the template's
# parameters block, or use gcloud's --parameter flag.
```

## OIDC login — setup

Interactive OIDC needs three things:

1. **Register an OAuth application at the IdP** with redirect URI
   set to `https://<APIGEE_HOSTNAME>/v1/oidc-{idp}/callback`.
2. **Store the client secret** in an Apigee KVM named
   `oidc-credentials` under key `client-secret`:
   ```bash
   apigeecli kvms entries create -m oidc-credentials \
     -k client-secret -v <secret> \
     -e $APIGEE_ENV -o $APIGEE_ORG
   ```
3. **Override `CLIENT_ID`** in the template with your client ID.

Then in a browser: `https://<APIGEE_HOSTNAME>/v1/oidc-google/login`.
You'll be redirected to Google, sign in, come back to `/callback`,
which sets an `oidc_session` cookie and redirects to `/me`.

## Adding a new IdP

Federated JWT: copy `01-federated-google.yaml`, change the four
parameters (`BASE_PATH`, `ISSUER`, `JWKS_URI`, `AUDIENCE`), redeploy.

OIDC login: copy `05-oidc-google.yaml`, change the six parameters
(`BASE_PATH`, `CLIENT_ID`, `AUTH_ENDPOINT`, `TOKEN_ENDPOINT`,
`SCOPES`, plus KVM settings), redeploy.

## Known limitations

- **OIDC login is a reference implementation, not production-ready.**
  Missing: state CSRF check, PKCE, nonce validation, encrypted
  session storage, refresh-token rotation, secure cookie flags. The
  intent is to demonstrate the AFT + policy shape.
- **Bearer token extraction uses `ExtractVariables` regex** because
  Apigee has no built-in Bearer parser (unlike `Basic`). The regex
  match writes to `private.token`; the JWT policy reads from there.
- **Facebook is not OIDC-compliant.** No ID token is issued. `/me`
  in `06-oidc-facebook.yaml` returns only the raw access token —
  you'd need a follow-up call to `graph.facebook.com/me` to fetch
  user claims.
