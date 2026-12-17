#!/usr/bin/env python3
"""Deterministic SAP BTP Trial readiness preflight & audit check (Unified Evidence Contract)."""

import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path


def make_finding(fid, severity, location, source, impact, remediation, verify_cmd):
    return {
        "finding_id": fid,
        "severity": severity,
        "location": location,
        "detection_source": source,
        "impact": impact,
        "remediation": remediation,
        "re_verification_command": verify_cmd,
    }


def check_cli(cmd):
    return shutil.which(cmd) is not None


def run_check(target_path: Path) -> tuple[dict, int]:
    findings = []

    if not target_path.exists():
        err = {"status": "ERROR", "message": f"Target path does not exist: {target_path}", "findings": []}
        return err, 2

    for tool, fid, desc in [
        ("btp", "BTP-TOOL-001", "SAP BTP CLI (btp) required for subaccount, subscription, and entitlement automation."),
        ("cf", "BTP-TOOL-002", "Cloud Foundry CLI (cf) required for org/space and service instance provisioning."),
    ]:
        if not check_cli(tool):
            findings.append(make_finding(
                fid,
                "UNVERIFIED",
                f"PATH:{tool}",
                f"TOOL_MISSING:{tool}",
                desc,
                f"Install `{tool}` CLI and ensure it is available on PATH.",
                f"command -v {tool}",
            ))

    if check_cli("btp"):
        res = subprocess.run(["btp", "--info"], capture_output=True, text=True)
        if res.returncode != 0 or "Not logged in" in res.stdout + res.stderr:
            findings.append(make_finding(
                "BTP-AUTH-001",
                "MEDIUM",
                "btp://cli.btp.cloud.sap",
                "btp --info",
                "No active btp CLI session; automated subaccount/subscription provisioning cannot execute.",
                "Authenticate via `btp login --url https://cli.btp.cloud.sap --sso` (or `--user` + transient password).",
                "btp --info",
            ))

    if check_cli("cf"):
        res = subprocess.run(["cf", "target"], capture_output=True, text=True)
        if res.returncode != 0:
            findings.append(make_finding(
                "CF-AUTH-001",
                "MEDIUM",
                "cf://target",
                "cf target",
                "No active Cloud Foundry CLI session or expired token.",
                "Authenticate via `cf login -a https://api.cf.<region>.hana.ondemand.com --sso`.",
                "cf target",
            ))

    for manifest in target_path.rglob("manifest.yml"):
        if "node_modules" in manifest.parts or ".git" in manifest.parts:
            continue
        for idx, line in enumerate(manifest.read_text(errors="ignore").splitlines(), start=1):
            if "cflinuxfs3" in line or "cflinuxfs4" in line:
                findings.append(make_finding(
                    "CF-STACK-001",
                    "HIGH",
                    f"{manifest}:{idx}",
                    "Static Scanner (manifest.yml)",
                    "Deprecated Cloud Foundry stack (`cflinuxfs3`/`cflinuxfs4`) may fail staging with NoCompatibleCell.",
                    "Set `stack: cflinuxfs5` (or verify active stacks via `cf stacks`).",
                    f"grep -n 'stack:' {manifest}",
                ))

    has_actionable = any(f["severity"] in {"BLOCKER", "HIGH", "MEDIUM", "LOW"} for f in findings)
    has_unverified = any(f["severity"] == "UNVERIFIED" for f in findings)
    status = "FINDINGS" if has_actionable else ("UNVERIFIED" if has_unverified else "PASS")
    exit_code = 1 if (has_actionable or has_unverified) else 0
    if any(f["detection_source"].startswith("TOOL_MISSING") for f in findings) and not has_actionable:
        exit_code = 2

    report = {
        "skill": "sap-btp-admin-trial-setup",
        "target": str(target_path),
        "status": status,
        "summary": {sev: sum(1 for f in findings if f["severity"] == sev) for sev in ("BLOCKER", "HIGH", "MEDIUM", "LOW", "UNVERIFIED")},
        "findings": findings,
    }
    return report, exit_code


def main():
    parser = argparse.ArgumentParser(description="Audit local environment and workspace readiness for SAP BTP Trial setup.")
    parser.add_argument("target", nargs="?", default=".", help="Workspace or project path to inspect (default: .)")
    parser.add_argument("--format", choices=("json", "text"), default="json", help="Output format (default: json)")
    args = parser.parse_args()

    report, code = run_check(Path(args.target).resolve())
    if args.format == "json":
        print(json.dumps(report, indent=2))
    else:
        print(f"[{report['status']}] {report.get('target', '')} -> {report.get('summary', {})}")
        for f in report.get("findings", []):
            print(f"- {f['severity']} {f['finding_id']} ({f['location']}): {f['impact']}")
    sys.exit(code)


if __name__ == "__main__":
    main()
