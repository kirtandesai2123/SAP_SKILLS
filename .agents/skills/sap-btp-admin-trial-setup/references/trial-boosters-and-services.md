# SAP BTP Trial Services, Boosters & Operations Reference

## 1. Common Trial Service Plans & Entitlement Types

Always verify exact available services and plans in your tenant first via:
```bash
btp --format json list accounts/entitlement --subaccount "<SUBACCOUNT_ID>"
btp --format json list accounts/subscription --subaccount "<SUBACCOUNT_ID>"
cf marketplace
```

| Capability | Offering / App Name | Typical Trial Plan | Provisioning Method |
| :--- | :--- | :--- | :--- |
| **Cloud Foundry Runtime** | `cloudfoundry` | `standard` | `btp create accounts/environment-instance` |
| **Destination Service** | `destination` | `lite` | `cf create-service destination lite <name>` |
| **Connectivity (Cloud Connector)** | `connectivity` | `lite` | `cf create-service connectivity lite <name>` |
| **XSUAA Auth** | `xsuaa` | `application` | `cf create-service xsuaa application <name> -c xs-security.json` |
| **SAP HANA Cloud** | `hana-cloud` | `hana-free` | `cf create-service` or BTP Cockpit HANA Cloud Central |
| **SAP HANA HDI Container** | `hana` | `hdi-shared` | `cf create-service hana hdi-shared <name>` |
| **SAP Business Application Studio** | `sapappstudio` | `trial` | `btp subscribe accounts/subaccount` |
| **SAP CI/CD Service** | `cicd-app` | `trial` | `btp subscribe accounts/subaccount` |
| **SAP Build Work Zone** | `build-workzone-standard` | `standard` | `btp subscribe accounts/subaccount` |

---

## 2. Boosters vs. CLI Automation

Some BTP Trial workloads configure multi-service bindings and hidden SaaS dependencies (`Web Access for ABAP`, trust/role mappings) that are restricted from manual plan assignment on Trial:
- **ABAP Trial (`TRL`)**: Run **BTP Cockpit → Trial Home → Boosters → "Prepare an Account for ABAP Trial"**.
- **CAP / Build / Integration Boosters**: Can be triggered from Cockpit Boosters or replicated with `btp` + `cf` CLI steps in `SKILL.md`.

---

## 3. Trial Maintenance Commands

- **Check active CF stack** (avoid deprecated `cflinuxfs4` if staging cells return `NoCompatibleCell`):
  ```bash
  cf stacks
  ```
- **Free up the 10-route Trial org quota**:
  ```bash
  cf routes
  cf delete-orphaned-routes -f
  ```
- **Wake up stopped apps or hibernated HANA Cloud**:
  ```bash
  cf update-service <hana-cloud-instance> -c '{"data":{"serviceStopped":false}}'
  cf start <app-name>
  ```
