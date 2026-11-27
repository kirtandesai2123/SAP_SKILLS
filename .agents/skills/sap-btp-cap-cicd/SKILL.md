---
name: sap-btp-cap-cicd
description: >-
  Reusable enterprise runbook for developing, packaging, and deploying SAP CAP
  Node.js applications on SAP BTP Cloud Foundry using SAP Continuous Integration
  and Delivery (CI/CD), MTA Build Tool (MBT), SAP HANA Cloud CDS views, Fiori
  Elements previews, and S/4HANA destinations. Use when configuring SAP BTP
  CI/CD pipelines, troubleshooting mta.yaml or Cloud Foundry routes, enabling
  Fiori Elements previews in production, or modeling CDS views with redirection
  targets.
---

# SAP CAP on SAP BTP: CI/CD, MTA & Deployment Runbook

## Reusable Project Inputs (Collect or Infer First)

Before modifying descriptors or pipelines, resolve these project parameters:
- **Project / MTA ID**: `<mta-id>` (from `mta.yaml`) and `<service-module>` / `<db-module>`
- **Target Cloud Foundry**: `<cf-api-url>`, `<cf-org>`, `<cf-space>`, and active stack (check `cf stacks`, prefer `cflinuxfs5`)
- **Git Coordinates**: `<repo-url>` and `<branch>` (`main` or `master` — must match `git ls-remote origin`)
- **Backend Destination** *(if integrating S/4HANA)*: `<btp-destination-name>` (`ProxyType=OnPremise` or `Internet`)

---

## 1. SAP Continuous Integration and Delivery (CI/CD) Setup

### Pipeline & Mode Selection
* **Template & Build Tool**: Select **Cloud Foundry environment** with Build Tool **`mta`** for CAP MTA projects.
* **Primary Mode (Recommended)**: Use **Job Editor** mode in the SAP CI/CD UI to avoid Piper schema mismatches in the `Init` stage.
* **Alternative Mode**: Use **Source Repository** mode with `.pipeline/config.yml` only when maintaining explicit custom Piper configurations (`general.buildTool: 'mta'`, `stages.Release.cloudFoundryDeploy.deployTool: 'mtaDeployPlugin'`).

### Credential Types (Strict Requirements)
Register credentials in SAP CI/CD **Credentials** before linking repositories or jobs:
* **Git Repository**: `Basic Authentication` (Git username + Personal Access Token).
* **Webhook Event Receiver**: **`Webhook Secret`** (strictly select `Webhook Secret`, **not** `Secret Text`; `Secret Text` will not appear in the repository Webhook Credential selector).
* **Cloud Foundry Deployer**: `Basic Authentication` (BTP user email + password/token).

### Automated Push Triggers (Webhooks)
* In SAP CI/CD **Repositories**, enable **Webhook Event Receiver**, bind the `Webhook Secret` credential, save, and copy the generated **Webhook URL**.
* In GitHub **Settings -> Webhooks -> Add webhook**, set:
  * **Payload URL**: SAP CI/CD Webhook URL.
  * **Content type**: `application/json`.
  * **Secret**: Exact passphrase from the `Webhook Secret` credential.
  * **Events**: Push events (`Just the push event`).
* Do **not** configure **Timed Triggers** for push automation; SAP CI/CD automatically matches incoming repository webhooks to jobs sharing the repository and branch configured in **General Information**.
* **Alternatives**: Use **Timed Triggers** (cron pattern) for scheduled nightly builds, or **Run** in the Jobs view for manual ad-hoc deployments.

---

## 2. MTA Build (`mta.yaml`) & Cloud Foundry Routing

### Cross-Platform `before-all` Hooks
* **Never** chain shell commands with `&&` inside `mta.yaml` `before-all` commands (e.g., `mkdir -p ... && cp ...`). Inside SAP Piper Docker containers (`mbtci-*`), GNU Make escapes `&&` as `\&\&`, causing `mkdir` to treat arguments as literal paths and fail with `File exists`.
* **Solution**: Invoke a Node.js script (e.g., `node copy-ui.js`) using `fs.mkdirSync(..., { recursive: true })` and `fs.cpSync(...)`.

### Route Mapping & Custom Hostnames
* Cloud Foundry MTA deployer defaults module hostnames to `${org}-${space}-${app-name}`.
* **Primary (Permanent)**: Declare explicit `routes` under `modules[].parameters.routes` in `mta.yaml` (include both custom `<name>.${default-domain}` and `${default-url}`).
* **Alternative (Immediate / CLI)**: Run `cf map-route <app-name> <cf-domain> --hostname <custom-host>`.

---

## 3. SAP Fiori Elements Previews in Production

By default, `@sap/cds-fiori` disables `/$fiori-preview` when `NODE_ENV=production`. To expose Fiori Elements previews in sandbox/demo/backoffice cloud deployments:
1. Move `@sap/cds-fiori` from `devDependencies` into **`dependencies`** in `package.json` so Cloud Foundry buildpacks install it.
2. Enable preview explicitly in `package.json` under `cds.requires.[production]`:
   ```json
   "fiori": { "preview": true }
   ```
3. **URL Path Rule**: Link previews from the application root:
   * Correct: `/$fiori-preview/<ServiceName>/<EntityName>#preview-app`
   * Incorrect: `/odata/v4/<service>/$fiori-preview/...` (causes `404 Invalid resource path`).
* **Alternative**: Generate a standalone SAPUI5 Fiori Elements app (`@sap/generator-fiori`), build with `ui5 build`, and deploy to the SAP HTML5 Application Repository.

---

## 4. CDS Views & Redirection Targets

* Define operational and analytical SQL views (`view ... as select from ...`) in `db/schema.cds` so `cds build --production` compiles them into native SAP HANA `.hdbview` artifacts.
* Avoid projecting backlink compositions (e.g., `Items`) into flat operational views unless explicitly needed with non-`$self` `ON` conditions.
* When a service exposes both an editable entity and an auxiliary view projecting from the same DB entity (e.g., `Orders` and `ActiveOrders`):
  * Annotate the primary editable entity with `@cds.redirection.target`.
  * Annotate auxiliary read-only views with `@cds.redirection.target: false`.

---

## 5. S/4HANA Integration & Trial Workarounds

* Standard pattern: Download EDMX from SAP Business Accelerator Hub -> `cds import <api>.edmx` -> connect via `cds.connect.to('<service>')` -> configure BTP Destination and bind `destination` service in `mta.yaml`.
* **S/4HANA Public Edition Trial Restriction**: If inbound Communication Arrangements are locked on a trial tenant, point the BTP Destination to the SAP Business Accelerator Hub Sandbox (`https://sandbox.api.sap.com/s4hanacloud/...` with `apiKey` property), or populate local CSV mocks in `srv/external/data/`.

---

## 6. Verification & Operations Checklist

* **Pre-commit Build Verification**: Run `./node_modules/.bin/cds build --production` (or `npx cds build --production`) and verify zero compiler errors/warnings and expected `.hdbview` / `gen/srv` outputs.
* **Route & Preview Verification**: Verify live HTTP status via `curl -I https://<host>/$fiori-preview/<Service>/<Entity>` (expect `200` on backend or `401`/redirect on Approuter).
* **BTP Trial Overnight Hibernation Recovery**:
  ```bash
  cf update-service <hana-instance> -c '{"data":{"serviceStopped":false}}'
  cf restart <srv-app>
  ```
* **Full Reference Manual**: See [SAP_CAP_BTP_Enterprise_Implementation_Guide.pdf](./references/SAP_CAP_BTP_Enterprise_Implementation_Guide.pdf) for detailed step-by-step procedures and troubleshooting tables.
