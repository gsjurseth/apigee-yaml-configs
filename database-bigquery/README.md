# database-bigquery

Turn Google BigQuery datasets and SQL queries into RESTful APIs on Apigee.

This tutorial demonstrates two complementary proxy patterns:
1. **Direct Query Proxy (`bigquery-v1`)**: Pass-through proxy to Google BigQuery's native SQL query REST endpoint.
2. **Transformed REST API (`bigquery-v2`)**: A RESTful facade that extracts dataset and table names from URL path parameters (`/v2/data/{datasetName}/{tableName}`), dynamically builds SQL queries supporting filtering and pagination, and converts BigQuery's complex nested `f`/`v` cell schema into clean standard JSON objects.

---

## Stages

| Stage | Template | API Name | Description | Base Path |
|:------|:---------|:---------|:------------|:----------|
| **1** | `01-bigquery-query.yaml` | `bigquery-v1` | Direct pass-through query proxy to BigQuery REST API | `/v1/data` |
| **2** | `02-bigquery-transform.yaml` | `bigquery-v2` | RESTful path routing (`/{dataset}/{table}`), KVM lookup, query parameter handling (`filter`, `orderBy`, `pageSize`, `pageToken`), and JSON transformation | `/v2/data` |

---

## Files

**Feature files:**

| File | Purpose |
|:-----|:--------|
| `bigquery-data-base.yaml` | Base Feature defining target connection to `https://bigquery.googleapis.com/bigquery/v2/projects/{organization.name}/queries` |
| `bigquery-data-path-response.yaml` | Feature implementing URL path variable extraction (`ExtractVariables`), KVM configuration lookup (`KeyValueMapOperations`), JavaScript pre-target query generation (`bigquery_pretarget.js`), post-target response transformation (`bigquery_posttarget.js`), and schema conversion functions (`bigquery_functions.js`) |

**Templates:**

| File | Compose |
|:-----|:--------|
| `01-bigquery-query.yaml` | `bigquery-base` |
| `02-bigquery-transform.yaml` | `bigquery-base` + `bigquery-data-path-response` |

---

## Prerequisites

1. Set your environment variables:
   ```bash
   export APIGEE_ORG=ai-portals-solution
   export APIGEE_ENV=dev
   export APIGEE_HOSTNAME=8.232.129.124.nip.io
   ```

2. Ensure your Apigee runtime service account or caller has the required IAM roles:
   * **BigQuery Data Viewer** (`roles/bigquery.dataViewer`) on the target datasets.
   * **BigQuery Job User** (`roles/bigquery.jobUser`) on the Google Cloud project.

3. Authenticate to Google Cloud to generate an access token for local test calls:
   ```bash
   gcloud auth application-default login
   ```

---

## Deploying

### Using helper scripts

Use `build.sh` to import the templates via `gcloud` and `deploy.sh` to deploy them to your environment:

```bash
./build.sh          # imports bigquery-v1 and bigquery-v2 using gcloud
./deploy.sh         # deploys bigquery-v1 and bigquery-v2 using gcloud
./deploy.sh 1       # deploys stage 1 only
./deploy.sh 2       # deploys stage 2 only
```

---

## Reference Commands (`gcloud`)

For reference, the individual `gcloud` commands executed behind the scenes are simple and transparent:

### Stage 1: Direct Query Proxy (`bigquery-v1`)

```bash
# 1. Import template to create API proxy
gcloud beta apigee apis import "bigquery-v1" \
  --from-template="01-bigquery-query.yaml" \
  --organization="$APIGEE_ORG"

# 2. Deploy proxy to environment
gcloud apigee apis deploy \
  --api=bigquery-v1 \
  --environment="$APIGEE_ENV" \
  --organization="$APIGEE_ORG" \
  --override
```

### Stage 2: Transformed REST API (`bigquery-v2`)

```bash
# 1. Import template to create API proxy
gcloud beta apigee apis import "bigquery-v2" \
  --from-template="02-bigquery-transform.yaml" \
  --organization="$APIGEE_ORG"

# 2. Deploy proxy to environment
gcloud apigee apis deploy \
  --api=bigquery-v2 \
  --environment="$APIGEE_ENV" \
  --organization="$APIGEE_ORG" \
  --override
```

---

## Try it

Run the included test script to test all deployed stages:

```bash
./test.sh           # test both stages
./test.sh 1         # test stage 1 only
./test.sh 2         # test stage 2 only
```

Or execute the `curl` commands directly:

### Stage 1: Query BigQuery via POST (/v1/data)

Send a POST request containing a raw BigQuery query payload:

```bash
curl -X POST "https://$APIGEE_HOSTNAME/v1/data" \
  -H "Authorization: Bearer $(gcloud auth application-default print-access-token)" \
  -H 'Content-Type: application/json; charset=utf-8' \
  --data-binary @- << 'EOF'
{
  "query": "SELECT * FROM bigquery-public-data.cymbal_investments.trade_capture_report LIMIT 10", 
  "useLegacySql": false, 
  "maxResults": 10
}
EOF
```

**Response Format:**
The response uses BigQuery's native, complex JSON output structure:
```json
{
  "kind": "bigquery#queryResponse",
  "schema": {
    "fields": [
      {"name": "trade_id", "type": "STRING", "mode": "NULLABLE"},
      ...
    ]
  },
  "rows": [
    {
      "f": [
        {"v": "1001"},
        {"v": "BUY"},
        ...
      ]
    }
  ]
}
```

### Stage 2: Clean RESTful GET request (/v2/data)

Query tables directly using URL paths:

```bash
curl -sS "https://$APIGEE_HOSTNAME/v2/data/cymbal_investments/trade_capture_report" \
  -H "Authorization: Bearer $(gcloud auth application-default print-access-token)" | python3 -m json.tool
```

**With Query Parameters:**
Supports filtering, sorting, and pagination:

```bash
curl -sS "https://$APIGEE_HOSTNAME/v2/data/cymbal_investments/trade_capture_report?pageSize=5&filter=trade_id%20%3E%20%271000%27&orderBy=trade_id%20DESC" \
  -H "Authorization: Bearer $(gcloud auth application-default print-access-token)" | python3 -m json.tool
```

**Transformed Response Format:**
The `bigquery-data-path-response.yaml` feature automatically converts the BigQuery `f`/`v` schema into standard JSON key-value pairs:
```json
{
  "trade_capture_report": [
    {
      "trade_id": "1001",
      "side": "BUY",
      "price": "150.25",
      "quantity": "100"
    }
  ],
  "next_page_token": 2
}
```

---

## How it works & Customizing

1. **Path Variable Extraction (`EV-ExtractName`)**: Extracts `{datasetName}` and `{tableName}` from the URI path `/{datasetName}/{tableName}`.
2. **KVM Config Mapping (`KVM-GetVariables`)**: Checks an environment KeyValueMap (`Data-Config`) for custom SQL or dataset overrides associated with `{datasetName}`.
3. **Dynamic SQL Construction (`bigquery_pretarget.js`)**: Converts URL query parameters (`filter`, `orderBy`, `pageSize`, `pageToken`) into SQL clauses (`WHERE`, `ORDER BY`, `LIMIT`, `OFFSET`).
   - If no project prefix is provided in `{datasetName}`, default fallback prepends `bigquery-public-data.`.
4. **JSON Schema Transformation (`bigquery_posttarget.js`)**: Iterates through `schema.fields` and cell arrays (`rows[].f[].v`) to rebuild normal JSON objects and arrays.

---

## Known limitations

- **Query Limits**: Stage 2 defaults `pageSize` to 10 and max results to 1000 if omitted.
- **Access Tokens**: Requests require a valid OAuth 2.0 Bearer token with appropriate BigQuery permissions.
