#!/usr/bin/env python3
"""Deterministic CAP BTP CI/CD & MTA audit script (Unified Evidence Contract)."""

import argparse
import json
import shutil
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


def audit_project(target_path: Path) -> tuple[dict, int]:
    if not target_path.exists():
        return {"status": "ERROR", "message": f"Target path not found: {target_path}", "findings": []}, 2

    findings = []

    for tool, fid, desc in [
        ("mbt", "CAP-TOOL-001", "MTA Build Tool (mbt) not installed; MTA archive build cannot be verified locally."),
        ("cf", "CAP-TOOL-002", "Cloud Foundry CLI (cf) not installed; CF deploy/routes cannot be verified."),
        ("gitleaks", "CAP-TOOL-003", "Gitleaks secret scanner not installed; git secret history unverified."),
    ]:
        if shutil.which(tool) is None:
            findings.append(make_finding(
                fid,
                "UNVERIFIED",
                f"PATH:{tool}",
                f"TOOL_MISSING:{tool}",
                desc,
                f"Install `{tool}` on PATH to enable full automated verification.",
                f"command -v {tool}",
            ))

    mta_files = [p for p in target_path.rglob("mta.yaml") if "node_modules" not in p.parts and ".git" not in p.parts]
    if not mta_files:
        findings.append(make_finding(
            "CAP-MTA-000",
            "MEDIUM",
            str(target_path),
            "Static Scanner (mta.yaml)",
            "No mta.yaml found; SAP CI/CD MTA builds and cTMS promotion cannot run.",
            "Add an `mta.yaml` descriptor at the project root.",
            f"ls -la {target_path}/mta.yaml",
        ))
    else:
        for mta in mta_files:
            lines = mta.read_text(errors="ignore").splitlines()
            for idx, line in enumerate(lines, start=1):
                if "&&" in line and not line.strip().startswith("#"):
                    findings.append(make_finding(
                        "CAP-MTA-001",
                        "HIGH",
                        f"{mta}:{idx}",
                        "Static Scanner (mta.yaml)",
                        "Shell `&&` inside mta.yaml fails in SAP Piper GNU Make (`\\&\\&`).",
                        "Move multi-step build commands into a cross-platform Node.js script.",
                        f"grep -n '&&' {mta}",
                    ))
                if "cflinuxfs3" in line or "cflinuxfs4" in line:
                    findings.append(make_finding(
                        "CAP-MTA-002",
                        "HIGH",
                        f"{mta}:{idx}",
                        "Static Scanner (mta.yaml)",
                        "Deprecated Cloud Foundry stack may fail staging with NoCompatibleCell.",
                        "Update stack parameter to `cflinuxfs5`.",
                        f"grep -n 'stack:' {mta}",
                    ))

    for pkg in target_path.rglob("package.json"):
        if "node_modules" in pkg.parts or ".git" in pkg.parts:
            continue
        try:
            data = json.loads(pkg.read_text())
        except json.JSONDecodeError as exc:
            findings.append(make_finding(
                "CAP-PKG-001",
                "BLOCKER",
                f"{pkg}:1",
                "JSON Parser (package.json)",
                f"Invalid JSON in package.json: {exc}",
                "Fix JSON syntax errors in package.json.",
                f"python3 -m json.tool {pkg} > /dev/null",
            ))
            continue
        dev_deps = data.get("devDependencies", {})
        prod_preview = data.get("cds", {}).get("requires", {}).get("[production]", {}).get("fiori", {}).get("preview")
        if prod_preview and "@sap/cds-fiori" in dev_deps:
            findings.append(make_finding(
                "CAP-FIORI-001",
                "HIGH",
                str(pkg),
                "Static Scanner (package.json)",
                "`@sap/cds-fiori` is in devDependencies while production Fiori preview is enabled; CF buildpack omits it.",
                "Move `@sap/cds-fiori` from `devDependencies` to `dependencies`.",
                f"node -e \"const p=require('{pkg}');console.log(Boolean(p.dependencies?.['@sap/cds-fiori']))\"",
            ))

    has_findings = any(f["severity"] in {"BLOCKER", "HIGH", "MEDIUM", "LOW"} for f in findings)
    has_unverified = any(f["severity"] == "UNVERIFIED" for f in findings)
    status = "FINDINGS" if has_findings else ("UNVERIFIED" if has_unverified else "PASS")
    exit_code = 1 if (has_findings or has_unverified) else 0
    if has_unverified and not has_findings and all(f["detection_source"].startswith("TOOL_MISSING") for f in findings):
        exit_code = 2

    return {
        "skill": "sap-btp-cap-cicd",
        "target": str(target_path),
        "status": status,
        "summary": {sev: sum(1 for f in findings if f["severity"] == sev) for sev in ("BLOCKER", "HIGH", "MEDIUM", "LOW", "UNVERIFIED")},
        "findings": findings,
    }, exit_code


def main():
    parser = argparse.ArgumentParser(description="Audit an SAP CAP BTP project for MTA, CI/CD, and Fiori preview issues.")
    parser.add_argument("target", nargs="?", default=".", help="Path to CAP project root (default: .)")
    parser.add_argument("--format", choices=("json", "text"), default="json", help="Output format (default: json)")
    args = parser.parse_args()

    report, code = audit_project(Path(args.target).resolve())
    if args.format == "json":
        print(json.dumps(report, indent=2))
    else:
        print(f"[{report['status']}] {report.get('target', '')} -> {report.get('summary', {})}")
        for f in report.get("findings", []):
            print(f"- {f['severity']} {f['finding_id']} ({f['location']}): {f['impact']}")
    sys.exit(code)


if __name__ == "__main__":
    main()
