---
name: sap-btp-admin-trial-setup
description: >-
  Reusable SAP BTP administration skill to automate setting up and verifying an
  SAP BTP Trial account and subaccount via the btp CLI and Cloud Foundry (cf)
  CLI (subaccount provisioning, Cloud Foundry org/space creation, trial
  entitlements, SaaS subscriptions, core service instances, and role
  assignments). Activate when the user asks to set up, initialize, repair, or
  automate an SAP BTP Trial cockpit account, subaccount, Cloud Foundry runtime,
  or trial services.
---

# SAP BTP Admin: Trial Cockpit Setup Automation

Automates SAP BTP Trial subaccount, Cloud Foundry environment, entitlement, SaaS subscription, service instance, and role setup using the official `btp` CLI and `cf` CLI (with browser-assisted fallback only for initial SAP Trial registration/Boosters).

## Mandatory Pre-Flight & Intake

Before running provisioning commands, collect or confirm:

1. **Account Status**:
   - **Initial Trial Sign-Up Prerequisite**: If the user has never activated a BTP Trial global account at `https://account.hanatrial.ondemand.com`, they must complete the browser sign-up / phone verification and accept Trial Terms once (never bypass CAPTCHA/phone verification).
   - Once the Trial Global Account exists, `btp` CLI automates everything below.
2. **Target Parameters**:
   - **Region** (e.g. `us10`, `eu10`, `ap21` — verify via `btp list accounts/available-region`)
   - **Subaccount Name / Mode**: Use existing `trial` subaccount *(default on BTP Trial)* or create a new subaccount (`<display-name>`, `<subdomain>`)
   - **Cloud Foundry Org & Space**: `<cf-org-name>` and `<cf-space>` (e.g. `dev`)
   - **Admin / Developer User Email**: `<btp-user-email>`
   - **Workload Add-ons**:
     - **Core CF Integration** *(default)*: Cloud Foundry runtime, `destination` (`lite`), `connectivity` (`lite`), `xsuaa` (`application`)
     - **Database / CAP**: `hana-cloud` (`hana-free`) + `hana` (`hdi-shared`)
     - **Tools / CI/CD**: SAP Business Application Studio (`sapappstudio`), SAP Continuous Integration and Delivery (`cicd-app`), SAP Build Work Zone (`build-workzone-standard`)
     - **ABAP Trial (`TRL`)**: Trigger via **BTP Cockpit → Trial Home → Boosters → "Prepare an Account for ABAP Trial"** (required because `Web Access for ABAP` is provisioned by the booster on Trial).

---

## Automated Provisioning Steps (`btp` + `cf`)

You can run [setup_btp_trial.sh](./scripts/setup_btp_trial.sh) (supports `--dry-run`) or execute the phases directly:

### Step 1: Authenticate & Target Global Account
```bash
btp login --url https://cli.btp.cloud.sap --sso
btp --format json list accounts/subaccount
```
Check `btp --info` to confirm the active Global Account subdomain.

### Step 2: Locate or Create the Trial Subaccount
- If `trial` subaccount already exists, capture its `guid` (`<SUBACCOUNT_ID>`).
- Otherwise create one (if global account allows additional subaccounts):
  ```bash
  btp create accounts/subaccount \
    --display-name "<DISPLAY_NAME>" \
    --region "<REGION>" \
    --subdomain "<SUBDOMAIN>" \
    --wait 10m
  ```
- Target the subaccount: `btp target --subaccount "<SUBACCOUNT_ID>"`

### Step 3: Verify & Assign Trial Entitlements
Inspect current entitlements:
```bash
btp --format json list accounts/entitlement --subaccount "<SUBACCOUNT_ID>"
```
Assign any missing service/application plans (see [trial-boosters-and-services.md](./references/trial-boosters-and-services.md) for plan names and `--enable` vs `--amount`):
```bash
btp assign accounts/entitlement --to-subaccount "<SUBACCOUNT_ID>" --for-service "<SERVICE>" --plan "<PLAN>" --enable
# Or for numeric quota plans:
btp assign accounts/entitlement --to-subaccount "<SUBACCOUNT_ID>" --for-service "<SERVICE>" --plan "<PLAN>" --amount 1
```

### Step 4: Provision Cloud Foundry Org & Space
1. Check existing environment instances:
   ```bash
   btp --format json list accounts/environment-instance --subaccount "<SUBACCOUNT_ID>"
   ```
2. If no `cloudfoundry` instance exists, create it:
   ```bash
   btp create accounts/environment-instance \
     --subaccount "<SUBACCOUNT_ID>" \
     --display-name "<CF_DISPLAY_NAME>" \
     --environment cloudfoundry \
     --service cloudfoundry \
     --plan standard \
     --parameters '{"instance_name":"<CF_ORG_NAME>"}' \
     --wait 10m
   ```
3. Log into CF using the returned `API Endpoint` and create the working space:
   ```bash
   cf login -a "<CF_API_URL>" --sso
   cf create-space "<CF_SPACE>" -o "<CF_ORG_NAME>"
   cf target -o "<CF_ORG_NAME>" -s "<CF_SPACE>"
   ```

### Step 5: Create Core CF Services & Subscribe to SaaS Apps
Create core CF instances in the target space:
```bash
cf create-service destination lite "<prefix>-destination"
cf create-service connectivity lite "<prefix>-connectivity"
```
Subscribe to enabled SaaS tools (verify exact app/plan names via `btp list accounts/subscription --subaccount "<SUBACCOUNT_ID>"`):
```bash
btp subscribe accounts/subaccount --subaccount "<SUBACCOUNT_ID>" --to-app "<APP_NAME>" --plan "<PLAN>"
```

### Step 6: Assign User Role Collections
```bash
btp assign security/role-collection "Subaccount Administrator" --subaccount "<SUBACCOUNT_ID>" --to-user "<BTP_EMAIL>"
btp assign security/role-collection "Destination Administrator" --subaccount "<SUBACCOUNT_ID>" --to-user "<BTP_EMAIL>"
```
Assign tool-specific collections as needed (e.g. `Business_Application_Studio_Developer`, `CICD Service Administrator`).

### Step 7: Post-Setup Verification & Trial Hygiene
Run verification checks:
```bash
btp --format json get accounts/subaccount "<SUBACCOUNT_ID>"
cf stacks
cf spaces
cf services
```
For ongoing trial operations (hibernation wake-up, orphaned route cleanup, and `cflinuxfs5` stack checks), see [trial-boosters-and-services.md](./references/trial-boosters-and-services.md).
