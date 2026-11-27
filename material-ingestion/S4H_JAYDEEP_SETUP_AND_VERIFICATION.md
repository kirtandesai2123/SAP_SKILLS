# `API_PRODUCT_SRV` Setup & Verification on `s4h jaydeep` (Client `800`)

Since you selected the standard SAP Material Master API (`API_PRODUCT_SRV`), no custom `Z` database table or RAP CDS/Behavior objects are required in S/4HANA.

---

## 1. S/4HANA Gateway & Master Data Prerequisites (`s4h jaydeep`)

1. **Activate OData Service**:
   - Transaction `/IWFND/MAINT_SERVICE` -> ensure `API_PRODUCT_SRV` (Technical Service Name `API_PRODUCT_SRV`) is registered and active with ICF node active.
2. **Authorizations (`SU01`)**:
   - Assign a dedicated technical user `INTEGRATION_USER` with minimal authorization object `M_MATE_MAR` / `M_MATE_MAN` and OData service authorization for `API_PRODUCT_SRV` (never `SAP_ALL`).
3. **Core ERP Customizing Checks (Standard API Validation)**:
   Because `API_PRODUCT_SRV` enforces core ERP checks:
   - **External Number Range**: Material types `FERT`, `HALB`, `ROH`, `HAWA`, `VERP` must allow external alphanumeric keys like `MAT-100001` (or adjust `MATNR` to your system's external range).
   - **Material Groups (`MATKL`)**: `L001`–`L005` must exist in table `T023`.
   - **Product Hierarchies (`PRDHA`)**: `0010000100`–`0040000100` must exist in table `T179`.
   - **Divisions (`SPART`)**: `00`, `01` must exist in table `TSPA`.
   - **Units (`MEINS`, `GEWEI`)**: `EA`, `PC`, `KG` must be valid commercial/ISO units in `T006`.

---

## 2. Automated CLI Verification (cURL)

### A. Verify `API_PRODUCT_SRV` Read Access
```bash
curl -k -s "https://<s4h-jaydeep-host>:<port>/sap/opu/odata/sap/API_PRODUCT_SRV/A_Product?\$top=3&\$format=json&sap-client=800" \
  -H "Authorization: Basic $(echo -n 'INTEGRATION_USER:<password>' | base64)"
```

### B. Smoke Test Cloud Foundry Middleware Upsert
```bash
curl -s -X POST "https://<app-route>.cfapps.<region>.hana.ondemand.com/api/post-record" \
  -H "Content-Type: application/json" \
  -d '{
    "payload": {
      "Product": "MAT-100001",
      "ProductType": "FERT",
      "IndustrySector": "M",
      "BaseUnit": "EA",
      "ProductGroup": "L001",
      "ProductOldID": "OLD-1001",
      "GrossWeight": "12.500",
      "NetWeight": "11.200",
      "WeightUnit": "KG",
      "Division": "00",
      "ProductHierarchy": "0010000100"
    }
  }'
```

---

## 3. SAP GUI Verification
1. Log into **`s4h jaydeep`** client `800`.
2. Run **`MM03`** (Display Material) for `MAT-100001` or **`SE16N`** on table **`MARA`** to inspect `MTART`, `MBRSH`, `MEINS`, `MATKL`, `BISMT`, `BRGEW`, `NTGEW`, `GEWEI`, `SPART`, and `PRDHA`.
3. Inspect **`/IWFND/ERROR_LOG`** if any `POST` or `PATCH` fails ERP validation.

---

## 4. Production Readiness Checklist
- **Connectivity**: Bind **SAP BTP Destination Service** (`S4H_JAYDEEP_ODATA`) + **Cloud Connector** (`@sap-cloud-sdk/connectivity`) instead of direct HTTPS.
- **TLS / SSL**: Install enterprise Root CA certificates and set `NODE_TLS_REJECT_UNAUTHORIZED="1"`.
- **Secrets**: Inject `S4HANA_PASSWORD` via `cf set-env` or BTP Destination Service, never in `manifest.yml`.
