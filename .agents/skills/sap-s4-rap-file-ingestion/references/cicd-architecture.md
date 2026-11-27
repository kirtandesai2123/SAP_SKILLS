# CI/CD Architecture for S/4HANA ABAP RAP + BTP Cloud Foundry Ingestion

This integration spans up to **two coupled deployment tiers**:
1. **Tier 1 — SAP S/4HANA Backend (ABAP RAP)** *(required only when generating custom `Z*` objects; skipped when consuming standard APIs like `API_PRODUCT_SRV`)*
2. **Tier 2 — SAP BTP Cloud Foundry Middleware** (Node.js ingestion microservice)

When custom ABAP RAP objects are used, CI/CD should promote **Backend First** before deploying Cloud Foundry middleware updates and smoke tests.

---

## Architecture Overview

```text
[Git Repo: ABAP (gCTS/abapGit)] ---> [ATC + ABAP Unit (Piper)] ---> [gCTS Pull / cTMS Import: DEV -> QAS -> PRD]
                                                                                     |
                                                                                     v (OData Service Ready)
[Git Repo: CF Node.js Service]  ---> [npm ci + syntax + test]  ---> [cf push / mbt build + cf deploy] ---> [cURL Smoke Check]
```

---

## Tier 1: SAP S/4HANA ABAP RAP CI/CD (On-Premise / PCE)

- **Source Control**: **gCTS (Git-enabled Change and Transport System)** (native since S/4HANA 2020) or **abapGit**.
- **CI Orchestrator**: **Jenkins with SAP Project "Piper"** (or GitHub Actions calling Piper CLI container).
- **Quality Gates**: **ABAP Test Cockpit (ATC)** + **ABAP Unit (`gctsExecuteABAPUnitTests`)**.
- **Promotion**: **gCTS (`gctsDeploy`)** or **SAP Cloud Transport Management (cTMS)** (`transportRequestRelease`).

---

## Tier 2: SAP BTP Cloud Foundry Middleware CI/CD

| Pattern | Descriptor | Best When | SAP Tooling |
| :--- | :--- | :--- | :--- |
| **A. Native Node.js Pipeline** | `manifest.yml` | Standalone ingestion microservice using CF env / user-provided services | GitHub Actions or SAP CI/CD Service -> `cf push --strategy rolling --no-start` + `cf set-env` + `cf restage` |
| **B. MTA Pipeline (Recommended for Production)** | `mta.yaml` | Binding **BTP Destination Service**, **Connectivity Service (Cloud Connector)**, **XSUAA**, and promoting via **cTMS** | `mbt build` -> `.mtar` -> `cf deploy` / `cloudFoundryDeploy` / SAP CI/CD Service |

### Deployment & Secret Invariant (`cf push`)
When using `manifest.yml`, never store `S4HANA_PASSWORD` in `manifest.yml`. Running `cf push` without `--no-start` clears env variables omitted from `manifest.yml`; always run:
1. `cf push --strategy rolling --no-start`
2. `cf set-env <app-name> S4HANA_PASSWORD "${{ secrets.S4HANA_PASSWORD }}"`
3. `cf restage <app-name>` (or `cf start <app-name>`)

### Option 1: GitHub Actions
See [github-actions-cf-ingest.yml](../resources/github-actions-cf-ingest.yml).

### Option 2: SAP Continuous Integration and Delivery (BTP CI/CD Service)
1. Enable **Continuous Integration & Delivery** entitlement in SAP BTP Cockpit.
2. Configure **Credentials** (Git Basic Auth, `Webhook Secret`, CF Deployer Basic Auth, optional cTMS key).
3. Create a **Job** with **Cloud Foundry Environment** (`Node.js` for `manifest.yml` or `Multi-Target Application` for `mta.yaml`).

### Option 3: Jenkins + SAP Project "Piper" (`cloudFoundryDeploy`)
Configure `.pipeline/config.yml` with `mtaBuild` + `cloudFoundryDeploy` (`deployTool: cf_native` or `mtaDeployPlugin`).

---

## Security & Secret Handling in CI/CD

1. **Never commit `S4HANA_PASSWORD` or `CF_PASSWORD`** in `manifest.yml`, `mta.yaml`, `.pipeline/config.yml`, or Git.
2. Store `CF_API`, `CF_USERNAME`, `CF_PASSWORD`, `CF_ORG`, `CF_SPACE`, `S4HANA_HOST`, `S4HANA_USER`, and `S4HANA_PASSWORD` in **GitHub Actions Secrets**, **BTP CI/CD Credential Store**, or **BTP Destination Service**.
3. For production landscapes, bind **SAP BTP Destination Service** + **SAP Cloud Connector** (`ProxyType=OnPremise`) and set `NODE_TLS_REJECT_UNAUTHORIZED="1"`.
