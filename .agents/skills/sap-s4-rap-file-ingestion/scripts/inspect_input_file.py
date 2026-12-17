#!/usr/bin/env python3
"""Inspect a CSV/TSV/delimited input file and emit JSON schema + short summary."""

import argparse
import csv
import json
import re
import sys
from pathlib import Path


def to_snake(name: str, fallback_index: int = 1) -> str:
    s = re.sub(r"[^a-zA-Z0-9]+", "_", name.strip()).strip("_").lower()
    if not s:
        return "row_key" if fallback_index == 1 else f"col_{fallback_index}"
    if s[0].isdigit():
        s = f"col_{s}"
    return s[:30]


def to_pascal(name: str, fallback_index: int = 1) -> str:
    parts = re.split(r"[^a-zA-Z0-9]+", name.strip())
    pascal = "".join(p[:1].upper() + p[1:] for p in parts if p)
    return pascal or ("RowKey" if fallback_index == 1 else f"Col{fallback_index}")


def infer_abap_type(values: list[str]) -> tuple[str, int | None]:
    non_empty = [v.strip() for v in values if v is not None and v.strip() != ""]
    if not non_empty:
        return "abap.char(100)", 100

    max_len = max(len(v) for v in non_empty)
    if any("\n" in v or "\r" in v for v in non_empty) or max_len > 255:
        return "abap.string(0)", None

    if any(re.fullmatch(r"0\d+", v) for v in non_empty):
        for bucket in (10, 20, 30, 50, 100, 255):
            if max_len <= bucket:
                return f"abap.char({bucket})", bucket
        return "abap.string(0)", None

    numeric = True
    has_decimal = False
    max_decimals = 0
    for v in non_empty:
        cleaned = v.replace(",", "")
        if not re.fullmatch(r"-?\d+(\.\d+)?", cleaned):
            numeric = False
            break
        if "." in cleaned:
            has_decimal = True
            max_decimals = max(max_decimals, len(cleaned.split(".")[1]))

    if numeric and has_decimal:
        scale = max(2, min(max_decimals, 5))
        return f"abap.dec(13,{scale})", None

    for bucket in (20, 30, 50, 100, 255):
        if max_len <= bucket:
            return f"abap.char({bucket})", bucket
    return "abap.string(0)", None


def inspect_file(path_str: str) -> tuple[dict, int]:
    path = Path(path_str).expanduser().resolve()
    if not path.is_file():
        return {"status": "ERROR", "message": f"Input file not found: {path}"}, 2

    raw = path.read_bytes()
    encoding = "utf-8-sig"
    try:
        text = raw.decode(encoding)
    except UnicodeDecodeError:
        encoding = "latin-1"
        text = raw.decode(encoding)

    sample = text[:8192]
    try:
        dialect = csv.Sniffer().sniff(sample, delimiters=",;\t|")
    except csv.Error:
        dialect = csv.excel

    reader = csv.DictReader(text.splitlines(), dialect=dialect)
    headers = reader.fieldnames or []
    rows = []
    for i, row in enumerate(reader):
        rows.append(row)
        if i >= 200:
            break

    if not headers or not rows:
        return {"status": "FINDINGS", "file": str(path), "message": "CSV has missing headers or zero data rows."}, 1

    columns = []
    for idx, h in enumerate(headers):
        vals = [r.get(h, "") for r in rows]
        abap_type, trunc_len = infer_abap_type(vals)
        columns.append({
            "sourceHeader": h,
            "abapField": to_snake(h, idx + 1),
            "cdsField": to_pascal(h, idx + 1),
            "abapType": abap_type,
            "truncateLength": trunc_len,
            "suggestedKey": idx == 0,
            "sampleValue": next((v for v in vals if v), ""),
        })

    stem = re.sub(r"[^a-zA-Z0-9]+", "_", path.stem).strip("_").upper() or "INGEST"
    return {
        "status": "PASS",
        "file": str(path),
        "encoding": encoding,
        "delimiter": repr(dialect.delimiter),
        "sampledRows": len(rows),
        "suggestedEntity": stem[:15],
        "columns": columns,
        "summary": f"Inspected {len(rows)} row(s), {len(columns)} column(s), suggested entity {stem[:15]}.",
    }, 0


def main():
    parser = argparse.ArgumentParser(description="Inspect a CSV/TSV file and propose 1:1 ABAP RAP / OData mappings.")
    parser.add_argument("target", help="Path to CSV/TSV input file")
    parser.add_argument("--format", choices=("json", "text"), default="json", help="Output format (default: json)")
    args = parser.parse_args()

    result, code = inspect_file(args.target)
    if args.format == "json":
        print(json.dumps(result, indent=2))
    else:
        print(f"[{result.get('status')}] {result.get('summary', result.get('message', ''))}")
    sys.exit(code)


if __name__ == "__main__":
    main()
