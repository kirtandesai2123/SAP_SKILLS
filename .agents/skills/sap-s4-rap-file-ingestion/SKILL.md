---
name: sap-s4-rap-file-ingestion
description: >-
  Reusable interactive skill (Blueprint SAP-SKILL-RAP-CF-INGEST) for building
  and deploying flat-file (CSV/TSV/Excel) ingestion pipelines into SAP S/4HANA
  via ABAP RAP or standard OData services and an SAP BTP Cloud Foundry Node.js
  microservice, including integrated CI/CD and Cloud Connector support.
  Activate when the user wants to ingest a flat file into SAP S/4HANA,
  generate an ABAP RAP ingestion service, scaffold the BTP Cloud Foundry
  ingestion middleware, or configure CI/CD for an S/4HANA-to-BTP integration.
---

# SAP S/4HANA RAP & BTP Cloud Foundry File Ingestion Skill

Implements Blueprint `SAP-SKILL-RAP-CF-INGEST` (File-to-OData Idempotent Upsert) as a portable, reusable workflow across any SAP S/4HANA system and SAP BTP Cloud Foundry subaccount.

## Mandatory Interactive Intake (Ask in Order)

When this skill is activated, **do not generate files or assume parameters first**. Collect these three inputs in order, confirming each before moving to implementation:

### Step 1: Ask for the Input File
Ask the user for the path to the source flat file (CSV, TSV, or delimited extract) — or a sample header/record if no file exists on disk yet.
- Run [inspect_input_file.py](./scripts/inspect_input_file.py) on the file (or inspect pasted headers/rows) to check encoding, delimiter, headers, max column lengths, and suggested ABAP/JS field types.
- Propose a 1:1 schema mapping (`<ENTITY>`, primary key, and column-to-ABAP/OData-type mapping) and confirm with the user.

### Step 2: Ask for the Data Service (Creation Service)
Ask the user which OData creation/upsert service should receive the records:
1. **Option 1 — Generate New ABAP RAP Creation Service (Blueprint Default)**:
   - Confirm `<ENTITY>` (singular, e.g. `CATALOG`, `VEHICLE`), `<EntitySet>`, and OData binding version (`OData V2 - Web API` -> `ZUI_<ENTITY>_O2` default, or `OData V4 - Web API`).
   - Endpoint pattern: `/sap/opu/odata/sap/ZUI_<ENTITY>_O2/<EntitySet>`.
   - If `abap-adt` MCP is active (`abap_destination_list`), offer to create/check/activate the ABAP objects directly in the target system.
2. **Option 2 — Use an Existing / Standard S/4HANA OData Service**:
   - Examples: Standard SAP Material API `API_PRODUCT_SRV` (`A_Product`, key `Product`, OData V2, `POST` -> `PATCH` omitting creation-only `Product`, `ProductType`, `IndustrySector` on `PATCH`) or an existing custom `ZUI_*` service.
   - Confirm service name, `<EntitySet>`, key property name(s), and OData version (`V2` or `V4`).

### Step 3: Ask for the Target S/4HANA System
Ask the user which target S/4HANA system to configure:
- Check for saved local user profiles at `~/.config/sap-skills/system-profiles.json` (and active ADT connections via `abap_destination_list` if available). Reference [system-profiles.example.json](./resources/system-profiles.example.json) for the profile schema.
- Present any discovered saved profiles as selectable presets alongside **Custom S/4HANA System**.
- Collect or confirm:
  - **S/4HANA Host & Port**, **SAP Client**, and **Technical Integration User** (`SU01` minimal-role user, never `SAP_ALL`).
  - **Connectivity mode**: Direct HTTPS (dev/sandbox) vs. **SAP BTP Destination Service + Cloud Connector** (production standard).
  - **Cloud Foundry Target**: `<cf-api>`, `<cf-org>`, `<cf-space>`, and active CF stack (`cf stacks`, e.g. `cflinuxfs5`).
  - **Security rule**: Never hardcode `S4HANA_PASSWORD` or `CF_PASSWORD` in committed files (`manifest.yml`, `mta.yaml`, `system-profiles.json`, or workflows). Inject via `cf push --no-start` + `cf set-env`, BTP Destination Service, or CI/CD secrets.

---

## Execution Workflow (After All 3 Inputs Are Confirmed)

1. **Phase 1 — SAP S/4HANA ABAP RAP Backend** *(Option 1 only; skip for existing/standard services)*:
   - Read [abap-rap-blueprint.md](./references/abap-rap-blueprint.md).
   - Generate the 5 ADT artifacts (`Z<ENTITY>` table, `ZI_<ENTITY>` CDS root view, `ZI_<ENTITY>` managed behavior definition, `ZUI_<ENTITY>` service definition, and `ZUI_<ENTITY>_O2` service binding guide) mapped 1:1 to the input file columns plus standard SAP audit fields.

2. **Phase 2 & 3 — SAP BTP Cloud Foundry Middleware & Zero-Scroll Operations Console**:
   - Read [cf-middleware-blueprint.md](./references/cf-middleware-blueprint.md).
   - Scaffold `package.json`, `manifest.yml` (using active stack e.g. `cflinuxfs5`), `mta.yaml` (from [mta-ingest-template.yaml](./resources/mta-ingest-template.yaml)), `parser.js`, `server.js`, `public/index.html`, and unit tests (`node --test`):
     - Multi-encoding CSV parsing (`latin1`/UTF-8) with strict truncation matching target field lengths.
     - CSRF + multi-cookie SAP Gateway handshake (`res.headers.getSetCookie()` — mandatory so `SAP_SESSIONID_*` is preserved) + `sap-client` header/query param.
     - Idempotent upsert (`POST` -> `PUT` for custom RAP `ZUI_*`, or `POST` -> `PATCH` omitting immutable fields for standard `API_PRODUCT_SRV`).
     - Zero-Scroll Operations Console (`table-layout: fixed`, Push button in Column 2, ellipsis + `title` tooltips, Tri-Mode Ingestion, `Query Live SAP DB`).
   - Run `npm install` (generating `package-lock.json` for CI caching) and verify `node --check server.js && npm test`.

3. **Phase 4 — Verification, Cloud Connector & Production Readiness**:
   - If using OnPremise/BTP Destination via Cloud Connector, verify Cloud Connector is running on localhost (`https://localhost:8443`) and maps the S/4HANA HTTPS OData path (`/sap/opu/odata`).
   - Provide `curl` verification commands targeting the configured S/4HANA system, SAP GUI checks (`SE16N` / `MM03` / `/IWFND/ERROR_LOG`), and Production Readiness Checklist (`NODE_TLS_REJECT_UNAUTHORIZED=1`, BTP Destination + Cloud Connector).

4. **Phase 5 — Integrated CI/CD Pipeline Setup**:
   - Read [cicd-architecture.md](./references/cicd-architecture.md).
   - Generate and wire into the project:
     - `.github/workflows/<entity>-ingestion-cicd.yml` (adapted from [github-actions-cf-ingest.yml](./resources/github-actions-cf-ingest.yml)) with `node --check`, `npm test`, `cf push --strategy rolling --no-start`, `cf set-env`, `cf restage`, and OData smoke check.
     - `mta.yaml` for **SAP Continuous Integration and Delivery (BTP CI/CD Service)** + **cTMS** (`mbt build` -> `.mtar`).
     - `.pipeline/config.yml` for **SAP Project "Piper"** (adding `gctsExecuteABAPUnitTests` / `gctsDeploy` for Option 1 custom RAP ABAP objects).
   - Ensure `.gitignore` excludes `node_modules/`, `.env`, and `mta_archives/`, and initialize Git (`git init -b main`) if needed.
