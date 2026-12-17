# ABAP RAP, UI5 & macOS VS Code ADT Invariants

## 1. ABAP RAP Modeling Invariants

- **CDS View Entities**: Use `define [root] view entity` (never legacy DDIC `define view`).
  - Interface (`ZI_*`): `composition [0..*] of ZI_CHILD as _Child`, `@Semantics.amount.currencyCode`, `@Semantics.systemDateTime.createdAt`, `@Semantics.systemDateTime.localInstanceLastChangedAt: true`.
  - Projection (`ZC_*`): `provider contract transactional_query`, `@Metadata.allowExtensions: true`, `_Child : redirected to composition child ZC_CHILD`, `@Consumption.valueHelpDefinition`.
- **Metadata Extensions (`.ddlx.asddlxs`)**: Place `@UI.*` annotations (`@UI.headerInfo`, `@UI.facet`, `@UI.lineItem`, `@UI.selectionField`) in separate `@Metadata.layer: #CORE` extensions.
- **Managed Draft BDEF**:
  - `ZI_*`: `managed implementation in class zcl_bp_i_* unique; strict ( 2 ); with draft;`, `lock master total etag LastChangedAt`, `etag master LocalLastChangedAt`, `field ( numbering : managed, readonly ) KeyUUID;`.
  - `ZC_*`: `projection; strict ( 2 ); use draft;`, explicitly expose `use create; use update; use delete; use action ...;`.
- **Test Data (`if_oo_adt_classrun`)**: Populate active/draft tables via F9 in ADT/VS Code instead of manual SE16/SE38.

---

## 2. Fiori Elements Offline Resilience & Local Dev Server

- **No Blank Pages**: Embed default mock data synchronously in client state rather than relying solely on relative `fetch('/localService/...')`; avoid blocking UI5 CDN tags in air-gapped environments.
- **Dynamic Port Loop (`server.py`)**: Catch `OSError: [Errno 48]` on port `8080` and fall back across `8085`, `8088`, `3000`, `5000`; map `/localService/` -> `webapp/localService/` and return `$metadata` as `Content-Type: application/xml`.

---

## 3. Cloud Foundry, Trial Hygiene & CI/CD

- **CF Packaging**: Use `staticfile_buildpack`, `stack: cflinuxfs5` (check `cf stacks`), and `webapp/Staticfile` (`root: .`, `directory: visible`, `pushstate: enabled`).
- **Hibernation & Route Quotas**:
  - `cf routes` / `cf delete-orphaned-routes -f`
  - `cf update-service <hana-instance> -c '{"data":{"serviceStopped":false}}'`
  - `cf start <app-name>`
- **CI/CD**: Use `.github/workflows/ci-cd.yml` (`abaplint`, JSON/XML lint, `cf push --strategy rolling`) or BTP Cockpit `Cloud Foundry Environment 3.0` matching `git ls-remote origin`.

---

## 4. macOS VS Code S/4HANA ADT MCP (`sapse.adt-vscode`)

- **Protocols**: DIAG (`3200 + <sysnr>`), RFC (`3300 + <sysnr>`), HTTP/HTTPS (`8000`/`44300 + <sysnr>`).
- **Destination Setup**: `ABAP: New Destination` -> `RFC` (3-char `<SID>`, `<s4h-host>`, `<sysnr>`, `<client>`, user/password) -> `ABAP: Add Destination as Folder to Workspace...` -> `ABAP: Log On to Destination...`.
- **Port `2236` (`adt-ls`) Collision Fix**:
  1. `ps aux | grep -i adt-ls`
  2. Close extra VS Code windows and `kill -9 <stale-pid>`
  3. `Developer: Reload Window` -> log onto destination -> verify `lsof -i :2236` and `abap_destination_list`.
- **Inspection**: Use `abap_object_read_file` and `abap_repository_search_object` for metadata; use `.abapsql` notebooks or `SE16N` for table rows.

---

## 5. Primary vs. Alternative Decision Matrix

| Task | Primary | Alternative | Rationale |
| :--- | :--- | :--- | :--- |
| **CDS Modeling** | CDS View Entity | Classical DDIC View | Mandatory in ABAP Cloud; faster activation |
| **RAP Draft** | Managed `with draft` | Unmanaged RAP | Automatic draft/locking |
| **UI Annotations** | `.ddlx.asddlxs` | Inline CDS | Multi-layer decoupling |
| **Frontend Hosting** | BTP CF (`staticfile_buildpack`) | S/4HANA BSP | Cloud scaling & CI/CD |
| **macOS IDE / Conn** | VS Code `sapse.adt-vscode` (RFC) | Eclipse ADT / HTTPS | Avoids Trial SSO & SMICM lookup |
