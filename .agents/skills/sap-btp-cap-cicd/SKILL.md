---
name: sap-btp-cap-cicd
description: >-
  Enterprise runbook for SAP CAP Node.js apps on BTP Cloud Foundry: SAP CI/CD
  jobs, mta.yaml builds (MBT), CF routes, Fiori Elements previews, and HANA
  CDS redirection targets. Not for BTP Trial account bootstrap, ABAP RAP
  objects, or on-premise S/4HANA BSP uploads.
disable-slash-command: false
---

# SAP CAP on SAP BTP: CI/CD, MTA & Deployment Runbook

## Reusable Project Inputs (Collect First)

Resolve before modifying descriptors or pipelines:
- **Project / MTA ID**: `<mta-id>` (`mta.yaml`), `<service-module>`, `<db-module>`
- **Cloud Foundry Target**: `<cf-api-url>`, `<cf-org>`, `<cf-space>`, active stack (`cf stacks`, prefer `cflinuxfs5`)
- **Git Coordinates**: `<repo-url>`, `<branch>` (must match `git ls-remote origin`)
- **Backend Destination**: `<btp-destination-name>` (`OnPremise` or `Internet`)

## Deterministic Audit Script (Black-Box Rule)

Run `./scripts/audit_cap_cicd.py --help` first rather than reading script source into context:
```bash
./scripts/audit_cap_cicd.py <project-path>
```
Exit codes: `0` = pass, `1` = findings above threshold, `2` = missing tool (`TOOL_MISSING` -> `UNVERIFIED`) or execution error.

## Core Runbook Steps

1. **Pre-Flight Audit**: Run `./scripts/audit_cap_cicd.py <project-path>` and verify `cds build --production` if `@sap/cds` is installed.
2. **SAP CI/CD Setup**:
   - Use **Cloud Foundry environment** + Build Tool **`mta`**, preferring **Job Editor** mode.
   - Register **Webhook Event Receiver** with **`Webhook Secret`** (never `Secret Text`).
   - Do not add Timed Triggers for push builds; ensure branch matches `git ls-remote origin`.
3. **MTA & CF Routing**:
   - Never chain `&&` inside `mta.yaml` `before-all` shell commands (GNU Make in `mbtci-*` escapes `&&`); invoke a Node.js helper script instead.
   - Declare explicit `routes` under `modules[].parameters.routes`.
4. **Fiori Previews & CDS Redirections**:
   - Move `@sap/cds-fiori` to `dependencies`, set `cds.requires.[production].fiori.preview: true`, and link `/$fiori-preview/<Service>/<Entity>#preview-app`.
   - Set `@cds.redirection.target` on primary editable entities and `false` on auxiliary views.
5. **Deep Reference & Evidence Contract**:
   - Read [SAP_CAP_BTP_Enterprise_Implementation_Guide.pdf](./references/SAP_CAP_BTP_Enterprise_Implementation_Guide.pdf) only when deep CAP/CI-CD troubleshooting is needed.
   - Report findings grouped by `BLOCKER`, `HIGH`, `MEDIUM`, `LOW`, `UNVERIFIED` with all six Unified Evidence Contract fields.
