---
name: sap-btp-admin-trial-setup
description: >-
  Prompt-based SAP BTP Trial admin skill: interactively collects BTP
  credentials (email/password or SSO), region, and activation scope to set up
  a Trial subaccount, Cloud Foundry org/space, SaaS subscriptions, core service
  instances, and role assignments via btp and cf CLIs. Not for CAP MTA builds,
  ABAP RAP code modeling, or on-premise S/4HANA BSP hosting.
disable-slash-command: false
---

# SAP BTP Admin: Prompt-Based Trial Cockpit Setup

Automates SAP BTP Trial provisioning via `btp` and `cf` CLIs.

## Mandatory Prompt-Based Intake (Ask in Order)

Collect these inputs before executing provisioning commands:

1. **Email, Auth & Registration Status**:
   - Ask for the **SAP BTP User Email** and auth choice (**SSO `--sso` recommended** for 2FA, or transient runtime password).
   - Confirm one-time Trial registration/phone verification at `https://account.hanatrial.ondemand.com` is complete.
2. **Region, Subaccount & Cloud Foundry Target**:
   - Trial region (`us10`, `eu10`, `ap21`), existing `trial` vs. new subaccount, and CF org/space (`dev`).
3. **Activation Scope**:
   - **All Available (`--activate-all`)**: Subscribe to all unsubscribed Trial SaaS apps and create core CF instances (`destination`, `connectivity`, `html5-apps-repo`), or **Selective** workload preset.

## Deterministic Scripts (Black-Box Rule)

Run bundled scripts with `--help` first instead of reading script source code into context:
- Preflight & readiness audit: `./scripts/audit_trial_readiness.py <target-path-or-subaccount>`
- Trial provisioning helper: `./scripts/setup_btp_trial.sh <workspace-path> [options]`

Both emit structured JSON + summary and exit `0` (pass), `1` (findings/action needed), or `2` (missing tool/error). Missing tools (`btp`, `cf`) are reported as `TOOL_MISSING` (`UNVERIFIED`), never `PASS`.

## Workflow

1. Run `./scripts/audit_trial_readiness.py --help` then audit the workspace/environment.
2. Authenticate `btp login --url https://cli.btp.cloud.sap` (`--sso` or `--user`/`--password`).
3. Run `./scripts/setup_btp_trial.sh <workspace-path> --user "<EMAIL>" --region "<REGION>" --cf-space "<CF_SPACE>" [--activate-all]`.
4. For Trial limits, Booster-only services (`abap-trial` / `Web Access for ABAP`), and hibernation recovery, read [trial-boosters-and-services.md](./references/trial-boosters-and-services.md).
5. Report audit/verification findings using the Unified Evidence Contract (`BLOCKER`, `HIGH`, `MEDIUM`, `LOW`, `UNVERIFIED` with Finding ID, Path/URL, Detection Source, Impact, Remediation, Re-Verification Command).
