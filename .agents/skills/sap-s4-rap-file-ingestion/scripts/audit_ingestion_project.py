#!/usr/bin/env python3
"""Deterministic audit for SAP S/4HANA & Cloud Foundry file ingestion projects."""

import argparse
import json
import re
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


def audit_ingestion(target_path: Path) -> tuple[dict, int]:
    if not target_path.exists():
        return {"status": "ERROR", "message": f"Target path not found: {target_path}", "findings": []}, 2

    findings = []

    for tool, fid, desc in [
        ("node", "ING-TOOL-001", "Node.js not installed; server.js syntax and unit tests unverified."),
        ("cf", "ING-TOOL-002", "Cloud Foundry CLI not installed; CF deployment state unverified."),
        ("gitleaks", "ING-TOOL-003", "Gitleaks not installed; secret history scan unverified."),
    ]:
        if shutil.which(tool) is None:
            findings.append(make_finding(
                fid,
                "UNVERIFIED",
                f"PATH:{tool}",
                f"TOOL_MISSING:{tool}",
                desc,
                f"Install `{tool}` to run full automated verification.",
                f"command -v {tool}",
            ))

    for manifest in target_path.rglob("manifest.yml"):
        if "node_modules" in manifest.parts or ".git" in manifest.parts:
            continue
        lines = manifest.read_text(errors="ignore").splitlines()
        for idx, line in enumerate(lines, start=1):
            if "cflinuxfs3" in line or "cflinuxfs4" in line:
                findings.append(make_finding(
                    "ING-CF-001",
                    "HIGH",
                    f"{manifest}:{idx}",
                    "Static Scanner (manifest.yml)",
                    "Deprecated Cloud Foundry stack may fail staging (`NoCompatibleCell`).",
                    "Set `stack: cflinuxfs5`.",
                    f"grep -n 'stack:' {manifest}",
                ))
            if re.search(r"S4HANA_PASSWORD\s*:\s*['\"]?[^<#\s'\"]+", line):
                findings.append(make_finding(
                    "ING-SEC-001",
                    "BLOCKER",
                    f"{manifest}:{idx}",
                    "Static Scanner (manifest.yml)",
                    "Hardcoded S4HANA_PASSWORD in manifest.yml risks credential exposure in Git.",
                    "Remove password from manifest.yml and inject via `cf push --no-start` + `cf set-env`.",
                    f"grep -n 'S4HANA_PASSWORD' {manifest}",
                ))

    for srv in target_path.rglob("server.js"):
        if "node_modules" in srv.parts or ".git" in srv.parts:
            continue
        txt = srv.read_text(errors="ignore")
        if "get('set-cookie')" in txt and "getSetCookie" not in txt:
            findings.append(make_finding(
                "ING-SAP-001",
                "HIGH",
                str(srv),
                "Static Scanner (server.js)",
                "Using `headers.get('set-cookie')` drops `SAP_SESSIONID_*` cookies during SAP Gateway CSRF handshakes.",
                "Use `handshakeRes.headers.getSetCookie()` to preserve all session cookies.",
                f"grep -n 'getSetCookie' {srv}",
            ))

    has_findings = any(f["severity"] in {"BLOCKER", "HIGH", "MEDIUM", "LOW"} for f in findings)
    has_unverified = any(f["severity"] == "UNVERIFIED" for f in findings)
    status = "FINDINGS" if has_findings else ("UNVERIFIED" if has_unverified else "PASS")
    exit_code = 1 if (has_findings or has_unverified) else 0
    if has_unverified and not has_findings and all(f["detection_source"].startswith("TOOL_MISSING") for f in findings):
        exit_code = 2

    return {
        "skill": "sap-s4-rap-file-ingestion",
        "target": str(target_path),
        "status": status,
        "summary": {sev: sum(1 for f in findings if f["severity"] == sev) for sev in ("BLOCKER", "HIGH", "MEDIUM", "LOW", "UNVERIFIED")},
        "findings": findings,
    }, exit_code


def main():
    parser = argparse.ArgumentParser(description="Audit an SAP S/4HANA file ingestion project.")
    parser.add_argument("target", nargs="?", default=".", help="Path to ingestion project directory (default: .)")
    parser.add_argument("--format", choices=("json", "text"), default="json", help="Output format (default: json)")
    args = parser.parse_args()

    report, code = audit_ingestion(Path(args.target).resolve())
    if args.format == "json":
        print(json.dumps(report, indent=2))
    else:
        print(f"[{report['status']}] {report.get('target', '')} -> {report.get('summary', {})}")
        for f in report.get("findings", []):
            print(f"- {f['severity']} {f['finding_id']} ({f['location']}): {f['impact']}")
    sys.exit(code)


if __name__ == "__main__":
    main()
