# Phase 2 & 3: SAP BTP Cloud Foundry Middleware & Operations Console

Reference: `SAP-SKILL-RAP-CF-INGEST`.

## 1. Project Structure

```text
<entity>-ingestion-service/
├── manifest.yml        # Cloud Foundry deployment descriptor
├── mta.yaml            # MTA descriptor for BTP CI/CD, Destination & Connectivity
├── package.json        # Node >= 18, express, multer, csv-parse
├── parser.js           # CSV/TSV normalization & ABAP boundary truncation
├── server.js           # Express server, CSRF/multi-cookie handshake, upsert
├── test/
│   └── parser.test.js  # Node built-in unit tests (`node --test`)
└── public/
    └── index.html      # Zero-scroll operations & monitoring console
```

### `package.json`

```json
{
  "name": "sap-file-ingestion-service",
  "version": "1.0.0",
  "scripts": {
    "start": "node server.js",
    "test": "node --test test/parser.test.js"
  },
  "dependencies": {
    "express": "^4.21.1",
    "multer": "^1.4.5-lts.1",
    "csv-parse": "^5.5.6"
  },
  "engines": {
    "node": ">=18.0.0"
  }
}
```

---

## 2. Generic CSV Normalization & Sanitization (`parser.js`)

Use `csv-parse/sync` with `latin1` buffer decoding (handles UTF-8/Latin-1/CP1252 gracefully), `relax_quotes: true`, `relax_column_count: true`, and strict `.substring(0, N)` truncation matching the ABAP/OData field lengths.

---

## 3. SAP Gateway Security Handshake (CSRF + Multi-Cookie)

**Critical Requirement**: `res.headers.get('set-cookie')` flattens multiple `Set-Cookie` headers and drops `SAP_SESSIONID_*`. Always use `res.headers.getSetCookie()` (Node 18+ global `fetch`), and pass `sap-client` both in query string and header:

```js
async function executeSapHandshake(s4Host, s4User, s4Pass, serviceName, sapClient) {
  const serviceBaseUrl = `${s4Host.replace(/\/$/, '')}/sap/opu/odata/sap/${serviceName}/`;
  const authHeader = 'Basic ' + Buffer.from(`${s4User}:${s4Pass}`).toString('base64');

  const handshakeRes = await fetch(`${serviceBaseUrl}?sap-client=${encodeURIComponent(sapClient)}`, {
    method: 'GET',
    headers: {
      'Authorization': authHeader,
      'x-csrf-token': 'fetch',
      'sap-client': sapClient,
      'Accept': 'application/json'
    }
  });

  const csrfToken = handshakeRes.headers.get('x-csrf-token');
  const rawCookies = handshakeRes.headers.getSetCookie
    ? handshakeRes.headers.getSetCookie()
    : [handshakeRes.headers.get('set-cookie')].filter(Boolean);
  const cookieHeader = rawCookies.map(c => c.split(';')[0]).join('; ');

  if (!csrfToken) {
    throw new Error(`Failed to retrieve x-csrf-token. HTTP ${handshakeRes.status}`);
  }

  return { csrfToken, cookieHeader, authHeader, serviceBaseUrl, sapClient };
}
```

---

## 4. Idempotent Ingestion Engine (`POST` -> `PUT`/`PATCH` Upsert)

- **Custom RAP services (`ZUI_<ENTITY>_O2`)**: On HTTP `400` containing `'already in use'`, fall back to **`PUT`** on `<EntitySet>('<encodedKey>')`.
- **Standard SAP APIs (`API_PRODUCT_SRV` / `A_Product`)**: On HTTP `400` containing `'already exists'` or `'already in use'`, fall back to **`PATCH`** on `<EntitySet>('<encodedKey>')` omitting creation-only key/type fields (`Product`, `ProductType`, `IndustrySector`).

Expose standard API endpoints in `server.js`:
- `POST /api/parse` (multipart `file` upload via `multer` memoryStorage -> returns normalized rows)
- `POST /api/post-record` (`{ payload }` -> executes handshake + idempotent upsert)
- `GET /api/sap-records` (queries `<EntitySet>?$top=50&$format=json` for live persistence verification)
- `GET /health` (returns `{ status: 'ok', service, entitySet, targetHost, client }`)

---

## 5. Cloud Foundry Descriptor (`manifest.yml`)

Do **not** commit real passwords in `manifest.yml`. Inject `S4HANA_PASSWORD` via `cf push --no-start` + `cf set-env`, CF User-Provided Service, or BTP Destination Service:

```yaml
---
applications:
  - name: <entity>-ingestion-service
    memory: 256M
    disk_quota: 512M
    stack: cflinuxfs5 # Verify active stacks via `cf stacks`
    buildpack: nodejs_buildpack
    command: node server.js
    random-route: true
    env:
      NODE_ENV: production
      NODE_TLS_REJECT_UNAUTHORIZED: "0" # Set to "1" in production with formal CA
      SAP_SERVICE_NAME: "<SERVICE_NAME>"
      SAP_ENTITY_SET: "<EntitySet>"
      SAP_KEY_FIELD: "<KeyField>"
      S4HANA_HOST: "https://<s4hana-host>:<port>"
      S4HANA_CLIENT: "<sap-client>"
      S4HANA_USER: "<sap-user>"
      # Set S4HANA_PASSWORD securely via `cf set-env` or BTP Destination Service
```

---

## 6. Operations Console UX Rules (`public/index.html`)

- **Fixed Table Layout**: `table-layout: fixed; width: 100%;` (zero horizontal scrolling).
- **Primary Action Placement**: Individual **Push** button in **Column 2** (immediately after the row checkbox).
- **Text Bounding**: `overflow: hidden; text-overflow: ellipsis; white-space: nowrap;` with explicit `title="..."` hover tooltips for long fields.
- **Tri-Mode Ingestion**: (1) Push Single Row, (2) Push Selected Checkboxes, (3) Post All Sequential.
- **Live Persistence Verification**: **"Query Live SAP DB"** button calling `GET /api/sap-records` to display green `201`/`200` confirmation and live S/4HANA rows.

---

## 7. Verification & Production Readiness

### Automated CLI Verification (cURL)

```bash
# A. Verify S/4HANA OData Service Read Access
curl -k -s "https://<s4hana-host>:<port>/sap/opu/odata/sap/<SERVICE>/<EntitySet>?\$top=3&\$format=json&sap-client=<sap-client>" \
  -H "Authorization: Basic $(echo -n '<user>:<password>' | base64)"

# B. Smoke Test Cloud Foundry Middleware Upsert
curl -s -X POST "https://<app-route>.cfapps.<region>.hana.ondemand.com/api/post-record" \
  -H "Content-Type: application/json" \
  -d '{ "payload": { "<KeyField>": "SAMPLE_001" } }'
```

### SAP GUI Verification (Target S/4HANA)
1. Log into SAP GUI for the target client.
2. Run `SE16N` on `Z<ENTITY>` (or `MM03` / `MARA` for `API_PRODUCT_SRV`) to inspect persisted rows.
3. Run `/IWFND/ERROR_LOG` if Gateway calls fail.

### Production Readiness Checklist
- **Security / Auth**: Dedicated `SU01` technical service user with minimal role (never `SAP_ALL`).
- **Connectivity**: Replace direct HTTPS with **SAP BTP Destination Service + Cloud Connector** (`@sap-cloud-sdk/connectivity`).
- **TLS / SSL**: Install enterprise Root CA certificates and set `NODE_TLS_REJECT_UNAUTHORIZED="1"`.
- **Idempotency**: Automated `POST` -> `PUT`/`PATCH` upsert verified against duplicate file uploads.
