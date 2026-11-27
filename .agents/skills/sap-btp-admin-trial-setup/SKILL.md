---
name: sap-btp-admin-trial-setup
description: >-
  Reusable prompt-based SAP BTP administration skill that interactively asks for
  BTP credentials (email and password or SSO), region, and activation scope,
  then automates setting up an SAP BTP Trial subaccount, Cloud Foundry
  org/space, available SaaS subscriptions, core service instances, and role
  assignments via the btp CLI and cf CLI. Activate when the user asks to set up,
  initialize, repair, or activate services/subscriptions in an SAP BTP Trial
  cockpit account.
---

# SAP BTP Admin: Prompt-Based Trial Cockpit Setup

Automates SAP BTP Trial provisioning using the `btp` CLI and `cf` CLI. **Always start with the interactive intake below—never guess credentials, region, or scope.**

## Mandatory Prompt-Based Intake (Ask in Order)

When this skill is activated, **do not run provisioning commands first**. Ask the user step by step:

### Step 1: Ask for Email, Authentication & Account Status
Ask the user for:
1. **SAP BTP User Email** (e.g. `user@example.com`).
2. **Authentication Choice & Password**:
   - Ask for their **SAP BTP Password** (used only transiently in-memory for `btp login` / `cf login` and **never** written to disk, scripts, or Git), **OR** confirm if they prefer **SSO (`--sso`)** browser login (recommended if 2FA is enabled).
   - Optional: **Global Account Subdomain** (if they have multiple global accounts).
3. **Initial Trial Registration Check**:
   - Confirm whether they have already clicked **"Start Your Trial"** and completed one-time phone/terms verification at `https://account.hanatrial.ondemand.com`. *(If not, instruct them to complete that browser step first—never attempt to bypass registration/phone/CAPTCHA gates.)*

### Step 2: Ask for Region, Subaccount & Cloud Foundry Target
Confirm or ask for:
- **Trial Region**: e.g. `us10` (US East), `eu10` (Frankfurt), `ap21` (Singapore).
- **Subaccount**: Use existing `trial` subaccount *(default)* or create a new subaccount (`--display-name`, `--subdomain`).
- **Cloud Foundry Org & Space**: `<cf-org-name>` (auto-detected if CF environment already exists) and working space (default `dev`).

### Step 3: Ask for Activation Scope (All Available vs. Selective)
Ask the user whether to:
1. **Activate ALL Available Trial Subscriptions & Core Instances (`--activate-all`)**:
   - Discovers every available SaaS application in `btp --format json list accounts/subscription` and subscribes to all unsubscribed apps.
   - Provisions Cloud Foundry runtime + core CF service instances (`destination` `lite`, `connectivity` `lite`, `html5-apps-repo` `app-host`, `xsuaa` `application`, `hana` `hdi-shared` where entitled) and assigns matching admin/developer role collections to the user's email.
   - Flags any Trial services requiring Cockpit Boosters or interactive DB parameters (e.g. `abap-trial` / `Web Access for ABAP` via **"Prepare an Account for ABAP Trial"** Booster, or `hana-cloud` `hana-free` admin password/IP allowlist).
2. **Selective Setup**:
   - Pick only specific workloads (e.g. CF Base, CAP + HANA, SAP CI/CD, BAS / Build Work Zone, or ABAP Trial).

---

## Execution Workflow (After Intake Is Confirmed)

### 1. Authenticate `btp` CLI
- With email + password:
  ```bash
  btp login --url https://cli.btp.cloud.sap --user "<EMAIL>" --password "<PASSWORD>"
  ```
  *(If 2FA is enabled on SAP Universal ID, append the TOTP token to the password or use `btp login --url https://cli.btp.cloud.sap --sso`.)*

### 2. Run Automated Setup Helper (or Execute Phases Individually)
Run [setup_btp_trial.sh](./scripts/setup_btp_trial.sh) (supports `--dry-run` and `--activate-all`):
```bash
# Example with password piped/read interactively or SSO already authenticated:
./scripts/setup_btp_trial.sh --region "<REGION>" --cf-space "<CF_SPACE>" --user "<EMAIL>" --activate-all
```
Or execute each phase explicitly:
1. **Resolve / Create Subaccount**:
   `btp --format json list accounts/subaccount` (or `btp create accounts/subaccount --display-name "<NAME>" --region "<REGION>" --subdomain "<SUBDOMAIN>" --wait 10m`).
2. **Check Entitlements & Assign Missing Plans**:
   `btp --format json list accounts/entitlement --subaccount "<SUBACCOUNT_ID>"`
   `btp assign accounts/entitlement --to-subaccount "<SUBACCOUNT_ID>" --for-service "<SERVICE>" --plan "<PLAN>" --enable` *(or `--amount 1` for numeric plans)*.
3. **Provision Cloud Foundry Org & Space**:
   `btp create accounts/environment-instance --subaccount "<SUBACCOUNT_ID>" --display-name "<CF_ORG>" --environment cloudfoundry --service cloudfoundry --plan standard --parameters '{"instance_name":"<CF_ORG>"}' --wait 10m`
   Then authenticate `cf login -a "<CF_API>" -u "<EMAIL>" -p "<PASSWORD>" -o "<CF_ORG>" -s "<CF_SPACE>"` (or `--sso`), creating `<CF_SPACE>` if missing.
4. **Activate All Available Subscriptions**:
   Inspect `btp --format json list accounts/subscription --subaccount "<SUBACCOUNT_ID>"` and run:
   `btp subscribe accounts/subaccount --subaccount "<SUBACCOUNT_ID>" --to-app "<APP_NAME>" --plan "<PLAN>"` for each available app not yet subscribed.
5. **Create Core CF Service Instances**:
   `cf create-service destination lite "<prefix>-destination"`
   `cf create-service connectivity lite "<prefix>-connectivity"`
   `cf create-service html5-apps-repo app-host "<prefix>-html5-host"`
   *(And `cf create-service xsuaa application` / `hana hdi-shared` when needed; see [trial-boosters-and-services.md](./references/trial-boosters-and-services.md) for Trial limits and Booster-only services like `abap-trial`.)*
6. **Assign Role Collections**:
   `btp assign security/role-collection "Subaccount Administrator" --subaccount "<SUBACCOUNT_ID>" --to-user "<EMAIL>"`
   `btp assign security/role-collection "Destination Administrator" --subaccount "<SUBACCOUNT_ID>" --to-user "<EMAIL>"`
   *(Plus `Business_Application_Studio_Developer`, `CICD Service Administrator`, `Launchpad_Admin` if those subscriptions were activated.)*

### 3. Post-Setup Verification
Verify and summarize live status:
```bash
btp --format json get accounts/subaccount "<SUBACCOUNT_ID>"
btp list accounts/subscription --subaccount "<SUBACCOUNT_ID>"
cf stacks
cf services
```
