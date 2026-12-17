---
name: sap-btp-devops-rap
description: >-
  Enterprise DevOps runbook for ABAP RAP modeling, Fiori Elements UI5 offline
  resilience, SAP BTP Cloud Foundry deployment, BTP CI/CD jobs, and macOS VS
  Code S/4HANA ADT MCP troubleshooting. Not for BTP Trial account bootstrap, CAP
  Node.js MTA modeling, or flat-file ingestion middleware scaffolding.
disable-slash-command: false
---

# SAP ABAP RAP, BTP Deployment & DevOps Runbook

## Reusable Context Parameters

Resolve from workspace, `~/.config/sap-skills/system-profiles.json`, or user prompt:
- **ABAP / ADT Target**: `<sid>` (3-char SID), `<adt-destination-id>` (`abap_destination_list`), `<sap-host>`, `<sysnr>`, `<sap-client>`
- **Cloud Foundry Target**: `<cf-api-url>`, `<cf-org>`, `<cf-space>`, `<app-name>`, active stack (`cf stacks`, e.g. `cflinuxfs5`)
- **Git / CI/CD**: `<repo-url>`, `<branch>` (matching `git ls-remote origin`)

## Deterministic Audit Script (Black-Box Rule)

Run `./scripts/audit_rap_devops.py --help` first rather than reading script source into context:
```bash
./scripts/audit_rap_devops.py <project-path>
```
Exit codes: `0` = pass, `1` = findings above threshold, `2` = missing tool (`TOOL_MISSING` -> `UNVERIFIED`) or execution error.

## Core Execution Workflow

1. **Pre-Flight Check**: Run `./scripts/audit_rap_devops.py <project-path>`.
2. **ABAP RAP & UI5 Modeling**: Follow [rap-adt-invariants.md](./references/rap-adt-invariants.md) for CDS View Entities, Metadata Extensions (`.ddlx.asddlxs`), Managed Draft BDEFs, `if_oo_adt_classrun`, and offline-safe UI5 mock state.
3. **Cloud Foundry & CI/CD**: Use `staticfile_buildpack` + `stack: cflinuxfs5`, `cf delete-orphaned-routes -f` when route-capped, `Cloud Foundry Environment 3.0` in BTP CI/CD, and exact branch matching (`git ls-remote origin`).
4. **macOS VS Code ADT MCP**: Connect via `RFC` (`3300 + <sysnr>`) to avoid BTP Trial SSO errors; fix port `2236` (`adt-ls`) collisions via [rap-adt-invariants.md](./references/rap-adt-invariants.md).
5. **Reporting**: Present audit findings grouped by `BLOCKER`, `HIGH`, `MEDIUM`, `LOW`, `UNVERIFIED` with all six Unified Evidence Contract fields.
