# Reusable SAP BTP & S/4HANA Antigravity Skills

Portable, reusable Antigravity skills for SAP CAP, ABAP RAP, SAP BTP Cloud Foundry, and S/4HANA integration workflows.

## Included Skills

| Skill | Purpose | Entry Point |
| :--- | :--- | :--- |
| **`sap-btp-admin-trial-setup`** | Automated SAP BTP Trial subaccount, Cloud Foundry org/space, entitlements, services & roles | [SKILL.md](./.agents/skills/sap-btp-admin-trial-setup/SKILL.md) |
| **`sap-btp-cap-cicd`** | SAP CAP Node.js CI/CD, `mta.yaml`, Cloud Foundry routing, Fiori previews, HANA CDS views | [SKILL.md](./.agents/skills/sap-btp-cap-cicd/SKILL.md) |
| **`sap-btp-devops-rap`** | ABAP RAP invariants, Fiori Elements offline resilience, CF deployment, BTP CI/CD, macOS VS Code ADT MCP | [SKILL.md](./.agents/skills/sap-btp-devops-rap/SKILL.md) |
| **`sap-s4-rap-file-ingestion`** | Interactive CSV/TSV-to-S/4HANA ingestion (ABAP RAP or standard OData APIs + CF middleware + CI/CD) | [SKILL.md](./.agents/skills/sap-s4-rap-file-ingestion/SKILL.md) |

---

## Install on a New Device

### Option A — Workspace-Only (Automatic)
Clone this repository and open it in Antigravity. Skills under `.agents/skills/` are discovered automatically.

### Option B — Global Install (Available in All Workspaces)

**macOS / Linux:**
```bash
git clone <your-repo-url>
cd <repo-folder>
chmod +x install-skills.sh
./install-skills.sh
```

**Windows (PowerShell):**
```powershell
git clone <your-repo-url>
cd <repo-folder>
.\install-skills.ps1
```

---

## Optional Machine-Local System Profiles

To pre-configure S/4HANA & Cloud Foundry presets on a machine without committing hostnames or usernames to Git:
1. Copy [system-profiles.example.json](./.agents/skills/sap-s4-rap-file-ingestion/resources/system-profiles.example.json) to `~/.config/sap-skills/system-profiles.json` (or `%USERPROFILE%\.config\sap-skills\system-profiles.json` on Windows).
2. Fill in your host, client, user, and CF org/space. **Never store passwords** in `system-profiles.json`—inject secrets via `cf set-env`, BTP Destination Service, or CI/CD secrets.
