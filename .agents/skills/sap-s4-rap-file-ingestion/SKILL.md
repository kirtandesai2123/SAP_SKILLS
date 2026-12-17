---
name: sap-s4-rap-file-ingestion
description: >-
  Interactive Blueprint SAP-SKILL-RAP-CF-INGEST skill for ingesting CSV/TSV
  flat files into SAP S/4HANA via ABAP RAP or standard OData APIs (such as
  API_PRODUCT_SRV) and an SAP BTP Cloud Foundry Node.js microservice with CI/CD.
  Not for BTP Trial account bootstrap, CAP MTA modeling, or ABAP BSP hosting.
disable-slash-command: false
---

# SAP S/4HANA RAP & BTP Cloud Foundry File Ingestion

Implements Blueprint `SAP-SKILL-RAP-CF-INGEST` (File-to-OData Idempotent Upsert).

## Mandatory Interactive Intake (Ask in Order)

Collect these three inputs before generating artifacts:

1. **Input File**: Ask for the source CSV/TSV path (or sample header/rows). Run `./scripts/inspect_input_file.py <file-path>` to derive the 1:1 schema mapping and confirm `<ENTITY>` and primary key.
2. **Data Service (Creation Service)**:
   - **Option 1 (New ABAP RAP Service)**: `Z<ENTITY>`, `ZI_<ENTITY>`, `ZUI_<ENTITY>`, `ZUI_<ENTITY>_O2` (`OData V2 - Web API` or `V4`).
   - **Option 2 (Existing / Standard API)**: e.g. `API_PRODUCT_SRV` (`A_Product`, key `Product`, `POST` -> `PATCH` omitting `Product`, `ProductType`, `IndustrySector` on `PATCH`).
3. **Target S/4HANA System**: Check `~/.config/sap-skills/system-profiles.json` (schema in [system-profiles.example.json](./resources/system-profiles.example.json)) and `abap_destination_list` if active; otherwise prompt for host/port, SAP client, technical `SU01` user, connectivity mode (Direct HTTPS vs. BTP Destination + Cloud Connector), and CF target (`cf stacks` -> `cflinuxfs5`).

## Deterministic Scripts (Black-Box Rule)

Run bundled scripts with `--help` first instead of reading script source code into context:
- Schema inspector: `./scripts/inspect_input_file.py <csv-or-tsv-path>`
- Project & security audit: `./scripts/audit_ingestion_project.py <project-path>`

Exit codes: `0` = pass, `1` = findings above threshold, `2` = missing tool (`TOOL_MISSING` -> `UNVERIFIED`) or execution error.

## Execution Workflow

1. **Phase 1 — ABAP RAP Backend** *(Option 1 only)*: Read [abap-rap-blueprint.md](./references/abap-rap-blueprint.md) and generate the 5 ADT objects.
2. **Phase 2 & 3 — CF Middleware & Console**: Read [cf-middleware-blueprint.md](./references/cf-middleware-blueprint.md) and scaffold `package.json`, `manifest.yml` (`stack: cflinuxfs5`), `mta.yaml` ([mta-ingest-template.yaml](./resources/mta-ingest-template.yaml)), `parser.js`, `server.js` (`res.headers.getSetCookie()` + idempotent `POST` -> `PUT`/`PATCH`), `public/index.html` (Zero-Scroll Table), and unit tests (`node --test`).
3. **Phase 4 — Audit & Verification**: Run `./scripts/audit_ingestion_project.py <project-path>` and verify via `curl`, `SE16N`/`MM03`, and `/IWFND/ERROR_LOG`. Report audit findings using the Unified Evidence Contract (`BLOCKER`, `HIGH`, `MEDIUM`, `LOW`, `UNVERIFIED` with all six mandatory fields).
4. **Phase 5 — CI/CD**: Read [cicd-architecture.md](./references/cicd-architecture.md) and adapt [github-actions-cf-ingest.yml](./resources/github-actions-cf-ingest.yml) (`cf push --strategy rolling --no-start` + `cf set-env` + `cf restage`).
