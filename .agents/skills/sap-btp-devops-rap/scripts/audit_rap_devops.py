#!/usr/bin/env python3
"""Deterministic ABAP RAP / UI5 / Cloud Foundry DevOps audit script (Unified Evidence Contract)."""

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


def audit_repo(target_path: Path) -> tuple[dict, int]:
    if not target_path.exists():
        return {"status": "ERROR", "message": f"Target path not found: {target_path}", "findings": []}, 2

    findings = []

    for tool, fid, desc in [
        ("cf", "RAP-TOOL-001", "Cloud Foundry CLI (cf) not installed; stack and deploy state unverified."),
        ("abaplint", "RAP-TOOL-002", "abaplint CLI not installed; ABAP static checks unverified."),
        ("gitleaks", "RAP-TOOL-003", "Gitleaks not installed; repository secret scan unverified."),
    ]:
        if shutil.which(tool) is None:
            findings.append(make_finding(
                fid,
                "UNVERIFIED",
                f"PATH:{tool}",
                f"TOOL_MISSING:{tool}",
                desc,
                f"Install `{tool}` to enable deterministic verification.",
                f"command -v {tool}",
            ))

    for manifest in target_path.rglob("manifest.yml"):
        if "node_modules" in manifest.parts or ".git" in manifest.parts:
            continue
        txt = manifest.read_text(errors="ignore")
        for idx, line in enumerate(txt.splitlines(), start=1):
            if "cflinuxfs3" in line or "cflinuxfs4" in line:
                findings.append(make_finding(
                    "RAP-CF-001",
                    "HIGH",
                    f"{manifest}:{idx}",
                    "Static Scanner (manifest.yml)",
                    "Deprecated CF stack (`cflinuxfs3`/`cflinuxfs4`) risks staging failure (`NoCompatibleCell`).",
                    "Set `stack: cflinuxfs5` in manifest.yml.",
                    f"grep -n 'stack:' {manifest}",
                ))
        if "staticfile_buildpack" in txt and not (manifest.parent / "webapp" / "Staticfile").exists() and not (manifest.parent / "Staticfile").exists():
            findings.append(make_finding(
                "RAP-UI5-001",
                "MEDIUM",
                str(manifest),
                "Static Scanner (Staticfile)",
                "`staticfile_buildpack` declared without a `Staticfile` config.",
                "Add `webapp/Staticfile` with `root: .`, `directory: visible`, `pushstate: enabled`.",
                f"ls -la {manifest.parent}/webapp/Staticfile",
            ))

    for jf in list(target_path.rglob("manifest.json")) + list(target_path.rglob("xs-app.json")):
        if "node_modules" in jf.parts or ".git" in jf.parts:
            continue
        try:
            json.loads(jf.read_text())
        except json.JSONDecodeError as exc:
            findings.append(make_finding(
                "RAP-JSON-001",
                "BLOCKER",
                f"{jf}:1",
                "JSON Parser",
                f"Invalid JSON descriptor breaks UI5/Approuter deployment: {exc}",
                "Fix JSON syntax error in descriptor.",
                f"python3 -m json.tool {jf} > /dev/null",
            ))

    has_findings = any(f["severity"] in {"BLOCKER", "HIGH", "MEDIUM", "LOW"} for f in findings)
    has_unverified = any(f["severity"] == "UNVERIFIED" for f in findings)
    status = "FINDINGS" if has_findings else ("UNVERIFIED" if has_unverified else "PASS")
    exit_code = 1 if (has_findings or has_unverified) else 0
    if has_unverified and not has_findings and all(f["detection_source"].startswith("TOOL_MISSING") for f in findings):
        exit_code = 2

    return {
        "skill": "sap-btp-devops-rap",
        "target": str(target_path),
        "status": status,
        "summary": {sev: sum(1 for f in findings if f["severity"] == sev) for sev in ("BLOCKER", "HIGH", "MEDIUM", "LOW", "UNVERIFIED")},
        "findings": findings,
    }, exit_code


def main():
    parser = argparse.ArgumentParser(description="Audit an ABAP RAP / Fiori / Cloud Foundry project.")
    parser.add_argument("target", nargs="?", default=".", help="Path to repository or app directory (default: .)")
    parser.add_argument("--format", choices=("json", "text"), default="json", help="Output format (default: json)")
    args = parser.parse_args()

    report, code = audit_repo(Path(args.target).resolve())
    if args.format == "json":
        print(json.dumps(report, indent=2))
    else:
        print(f"[{report['status']}] {report.get('target', '')} -> {report.get('summary', {})}")
        for f in report.get("findings", []):
            print(f"- {f['severity']} {f['finding_id']} ({f['location']}): {f['impact']}")
    sys.exit(code)


if __name__ == "__main__":
    main()
