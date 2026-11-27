---
name: sap-btp-devops-rap
description: >-
  Reusable enterprise runbook for building, testing, deploying, and maintaining
  ABAP RESTful Application Programming Model (RAP) applications, SAP Fiori
  Elements UI5 frontends, SAP BTP Cloud Foundry deployments, BTP CI/CD pipelines
  (Job Editor and Project Piper), and VS Code S/4HANA ADT MCP integrations on
  macOS. Use when developing ABAP CDS view entities, configuring Fiori metadata
  extensions, deploying to SAP BTP Cloud Foundry, managing BTP trial
  hibernation, setting up CI/CD jobs, or troubleshooting ADT connections and
  port collisions.
---

# SAP ABAP RAP, BTP Deployment & DevOps Runbook

Reusable operational workflows, architecture invariants, and troubleshooting procedures for ABAP RAP + Fiori Elements + SAP BTP Cloud Foundry + ADT MCP.

## Reusable Context Parameters

Resolve these inputs from the workspace, `~/.config/sap-skills/system-profiles.json`, or user prompt before executing environment commands:
- **ABAP / ADT Target**: `<sid>` (3-char SID), `<adt-destination-id>` (verify via `abap_destination_list`), `<sap-host>`, `<sysnr>`, `<sap-client>`
- **Cloud Foundry Target**: `<cf-api-url>`, `<cf-org>`, `<cf-space>`, `<app-name>`, active stack (`cf stacks`, e.g. `cflinuxfs5`)
- **Git / CI/CD**: `<repo-url>`, `<branch>` (`main` or `master` matching `git ls-remote origin`)

---

## 1. ABAP RESTful Application Programming Model (RAP) Invariants

### 1.1 Data Model Layering (CDS View Entities)
Always use modern **CDS View Entities** (`define [root] view entity`) rather than legacy DDIC-based views (`define view`). View entities eliminate unnecessary SQL DDIC view generation, provide stricter syntax verification, and are required in ABAP Cloud.

* **Interface Layer (`ZI_*`)**:
  * Root entity defines composition to child entities: `composition [0..*] of ZI_CHILD as _Child`.
  * Exposes associations to value help entities and standard currency/unit views (`I_Currency`).
  * Employs semantic annotations: `@Semantics.amount.currencyCode`, `@Semantics.systemDateTime.createdAt`, `@Semantics.systemDateTime.localInstanceLastChangedAt: true`.
* **Projection / Consumption Layer (`ZC_*`)**:
  * Root entity specifies `provider contract transactional_query`.
  * Enables metadata extension decoupling: `@Metadata.allowExtensions: true`.
  * Redirects compositions to child projection views: `_Child : redirected to composition child ZC_CHILD`.
  * Defines value help bindings: `@Consumption.valueHelpDefinition: [{ entity: { name: 'ZI_VH', element: 'Key' } }]`.

### 1.2 Metadata Extensions (`.ddlx.asddlxs`)
* Keep core CDS view entities free of UI annotations. Place all `@UI.*` annotations inside separate metadata extensions tagged with `@Metadata.layer: #CORE`.
* Key UI annotations:
  * **Header**: `@UI.headerInfo` (typeName, typeNamePlural, title, description).
  * **Facets**: `@UI.facet` using `#DATAPOINT_REFERENCE` for header KPIs, `#COLLECTION` for form sections, `#IDENTIFICATION_REFERENCE` for field groups, and `#LINEITEM_REFERENCE` for child compositions.
  * **Line Items**: `@UI.lineItem` with position, importance, criticality (status indicators), and action buttons (`type: #FOR_ACTION, dataAction: 'actionName'`).
  * **Filter Bar**: `@UI.selectionField` with sequential positions.

### 1.3 Behavior Definitions (Managed with Draft)
* Base BDEF (`ZI_*`):
  * Header: `managed implementation in class zcl_bp_i_* unique; strict ( 2 ); with draft;`.
  * Concurrency & ETag: `lock master total etag LastChangedAt` with `etag master LocalLastChangedAt`.
  * Key assignment: `field ( numbering : managed, readonly ) KeyUUID;`.
  * Semantic IDs: Declare as `readonly` in BDEF and generate inside `save_modified` in the saver class.
  * Operations: `create; update; delete; association _Child { create; with draft; }`.
  * Determinations & Validations:
    * Determinations: `determination setInitialStatus on modify { create; }`.
    * Validations: `validation validateDates on save { field BeginDate, EndDate; create; update; }`.
  * Custom Actions: `action ( features : instance ) acceptEntity result [1] $self;`.
* Projection BDEF (`ZC_*`):
  * Header: `projection; strict ( 2 ); use draft;`.
  * Expose operations explicitly: `use create; use update; use delete; use action Edit; use action Activate; use action acceptEntity;`.

### 1.4 Test Data Generation (`if_oo_adt_classrun`)
Implement `if_oo_adt_classrun` in a dedicated generator class (e.g. `ZCL_<APP>_GEN_DATA`) to populate active and draft tables directly by pressing **F9** in ADT or VS Code without needing `SE16` / `SE38`.

---

## 2. SAP Fiori Elements UI5 Architecture & Offline Resilience

### 2.1 Preventing the "Blank Page" Defect
When building local previews or standalone Fiori apps that run without an active backend connection:
1. **Never rely solely on asynchronous `fetch()` for mock data**:
   * If a relative path (e.g. `/localService/mockdata/...`) fails, an uncaught JSON parsing error halts script execution before the DOM mounts.
   * **Rule**: Embed default mock datasets directly into an in-memory client script state, and render the initial UI synchronously.
2. **CDN Latency & Cross-Origin Blocks**:
   * Heavy SAPUI5 CDN script tags can freeze or fail under restrictive networks or air-gapped environments.
   * **Rule**: Implement a self-contained Fiori Horizon HTML/CSS UI with responsive tables, filter bars, status criticality badges, and action handlers that works instantly even when offline or opened via `file://`.

### 2.2 Local Development Server (`server.py`) Invariants
* Implement dynamic port collision handling:
  * Default to port `8080`. Catch `OSError: [Errno 48] Address already in use` and iterate through fallbacks (`8085`, `8088`, `3000`, `5000`).
* Re-map `/localService/` requests to `webapp/localService/`.
* Return `$metadata` requests with `Content-Type: application/xml`.

---

## 3. SAP BTP Cloud Foundry Deployment & Operations

### 3.1 Packaging Invariants
* **`manifest.yml`**:
  ```yaml
  ---
  applications:
  - name: <app-name>
    memory: 128M
    disk_quota: 256M
    stack: cflinuxfs5 # verify active stacks via `cf stacks`
    buildpack: staticfile_buildpack
    path: webapp
    random-route: true
  ```
* **`webapp/Staticfile`**:
  ```text
  root: .
  directory: visible
  pushstate: enabled
  ```

### 3.2 Authentication via Single Sign-On (SSO)
When deploying from the CLI using SAP Universal ID / trial accounts:
1. Run: `cf login -a https://api.cf.<region>.hana.ondemand.com -u <email> -o <org> -s <space> --sso`
2. Open `https://login.cf.<region>.hana.ondemand.com/passcode` in a browser, copy the temporary passcode, and submit it.

### 3.3 Daily Hibernation & Quota Checks
SAP BTP Trial instances hibernate overnight and enforce strict route/memory quotas:
* **Check app status and route**: `cf app <app-name>`
* **Free unused routes before pushing**: `cf routes` / `cf delete-orphaned-routes -f`
* **Reactivate / Start a stopped application**: `cf start <app-name>` (or `cf restart <app-name>`)
* **Wake up a hibernated SAP HANA Cloud instance**:
  `cf update-service <hana-instance> -c '{"data":{"serviceStopped":false}}'`

---

## 4. CI/CD Pipeline Automation (GitHub Actions & SAP BTP CI/CD)

### 4.1 GitHub Actions Workflow
* File: `.github/workflows/ci-cd.yml`.
* **Stage 1 (Lint & Quality)**:
  * Validate JSON descriptors (`manifest.json`, `xs-app.json`).
  * Validate XML schemas.
  * Run `npx @abaplint/cli abaplint.json` on `src/` (for ABAP repositories).
* **Stage 2 (Continuous Deployment)**:
  * Install Cloud Foundry CLI v8.
  * Authenticate using repository secrets: `CF_API`, `CF_ORG`, `CF_SPACE`, `CF_USERNAME`, `CF_PASSWORD`.
  * Deploy: `cf push <app-name> -f manifest.yml --strategy rolling`.

### 4.2 SAP Continuous Integration and Delivery (BTP Cockpit) Invariants
* **Pipeline Template Selection**:
  * **Correct**: Select **`Cloud Foundry Environment 3.0`** (or **`Cloud Foundry Environment`**) for apps running on Cloud Foundry.
  * **Avoid**: Do not select `SAP Fiori for ABAP Platform 1.0` unless you are deploying BSP applications directly into an on-premise ABAP repository requiring transport requests.
* **Release Stage Decision**:
  * **Release Checked (ON)**: Full CI/CD. Automatically executes `cf push` to the target space on every commit.
  * **Release Unchecked (OFF)**: Pure CI. Validates code and executes tests without touching the live application.
* **Git Branch Synchronization Invariant**:
  * Ensure the branch configured in BTP CI/CD matches the exact branch on the remote GitHub repository (`git ls-remote origin`). Mismatches result in `ERROR: Couldn't find any revision to build`.

---

## 5. Visual Studio Code S/4HANA ADT Integration on macOS

### 5.1 Protocol Differentiation
* **SAP GUI for Java**: Uses proprietary binary **DIAG** protocol (port `3200 + <instance>`).
* **Antigravity / VS Code**: Uses **RFC** (port `3300 + <instance>`) or **ADT HTTP/HTTPS** (ports `8000 + <instance>` / `44300 + <instance>`).

### 5.2 Connecting via VS Code (`sapse.adt-vscode`)
Eclipse is not required on macOS. The official `sapse.adt-vscode` extension acts as the native ADT bridge:
1. `Cmd + Shift + P` -> **`ABAP: New Destination`**.
2. Select **`RFC`** connectivity (for on-premise/PCE systems; avoids BTP Cloud ABAP Trial `Web Access for ABAP` browser subscription errors):
   * **System ID (SID)**: Strictly **3 alphanumeric characters** (e.g. `<SID>`).
   * **Application Server**: `<s4h-app-server-host>`.
   * **System Number**: `<sysnr>` (e.g. `00`, `22`).
   * **Client**: `<sap-client>` (from SAP GUI title bar, e.g. `100`, `800`).
   * **User / Password**: S/4HANA logon credentials.
3. `Cmd + Shift + P` -> **`ABAP: Add Destination as Folder to Workspace...`**.
4. To log on: `Cmd + Shift + P` -> **`ABAP: Log On to Destination...`**.

### 5.3 Troubleshooting Port 2236 & Language Server (`adt-ls`) Collisions
Antigravity connects to VS Code's ADT Language Server over Model Context Protocol (MCP) on port **`2236`** (`http://127.0.0.1:2236/mcp`).
* **Symptom**: `abap_destination_list` returns `[]`, `[PROJECT_NOT_FOUND]`, or `connection refused`.
* **Cause**: Multiple VS Code windows or stale background sessions leave an orphaned `adt-ls` process squatting on port `2236` instead of the window logged into your target SID.
* **Fix**:
  1. Inspect processes: `ps aux | grep -i adt-ls`.
  2. Close extra VS Code windows and kill stale PIDs: `kill -9 <stale-pid>`.
  3. Reload the single remaining VS Code window (`Cmd + Shift + P` -> `Developer: Reload Window`) and log on to your destination.
  4. Verify listener: `lsof -i :2236` and `abap_destination_list`.

### 5.4 Live Table & Object Inspection
* **Table Metadata**: Query DDIC structures via `abap_object_read_file` (after resolving the destination with `abap_destination_list`).
* **Table Rows (Data Preview)**: Execute queries using VS Code's **ABAP SQL Notebooks** (`.abapsql` files) or SAP GUI transaction `SE16N`.
* **Repository Search**: Use `abap_repository_search_object` with `destination`, `pattern`, and `objectTypes`.

---

## 6. Primary vs. Alternative Path Decision Matrix

| Task | Primary Approach | Alternative Approach | Rationale |
| :--- | :--- | :--- | :--- |
| **CDS Entity Modeling** | CDS View Entity (`define view entity`) | Classical DDIC View (`define view`) | View entities eliminate SQL DDIC view creation, activate faster, and are mandatory in modern ABAP Cloud. |
| **RAP Draft Engine** | Managed with Draft (`with draft;`) | Unmanaged RAP Implementation | Managed draft handles draft tables and session locking automatically; unmanaged requires manual legacy BAPI coding. |
| **UI Annotations** | Metadata Extension (`.ddlx.asddlxs`) | In-line CDS Annotations | Decouples UI presentation from core data definitions; permits multi-layer overrides. |
| **Frontend Deployment** | SAP BTP Cloud Foundry (`staticfile_buildpack`) | SAP Fiori on ABAP Platform (BSP) | Cloud Foundry provides serverless scaling and modern CI/CD; ABAP Platform targets classical transport-based deployment. |
| **Frontend Preview** | Self-Contained In-Memory Mock UI | Live OData Service Proxy | Eliminates CDN and network failure modes, ensuring zero "blank page" rendering defects. |
| **Dev Server Ports** | Dynamic Port Discovery Loop (`server.py`) | Hardcoded Port (`8080`) | Dynamic scanning automatically recovers from `OSError: Address already in use`. |
| **BTP CI/CD Mode** | Job Editor (Visual Cockpit UI) | Project Piper YAML (`.pipeline/config.yml`) | Job Editor prevents YAML schema mismatches during initial pipeline creation. |
| **BTP Pipeline Type** | `Cloud Foundry Environment 3.0` | `SAP Fiori for ABAP Platform 1.0` | Cloud Foundry deploys web assets to BTP spaces; ABAP Platform requires on-premise transport requests. |
| **macOS S/4HANA IDE** | Visual Studio Code (`sapse.adt-vscode`) | Eclipse with ADT | VS Code integrates directly with Antigravity ADT MCP and eliminates Eclipse overhead. |
| **ADT Connectivity** | RFC Connection (`3300 + <sysnr>`) | HTTP/HTTPS Connection (`8000 + <sysnr>`) | RFC avoids `SMICM` port lookups and BTP Trial Web Access SSO errors. |
