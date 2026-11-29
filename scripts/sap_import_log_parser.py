#!/usr/bin/env python3
"""Parse SAP import-result TXT/XLSX attachments into a stable JSON document."""

from __future__ import annotations

import argparse
import json
import re
import zipfile
from pathlib import Path
from xml.etree import ElementTree as ET

NS = {"m": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}
ROW_RE = re.compile(
    r"^Row#(?P<row>\d+),(?:Ref\.Row\[(?P<ref>\d+)\])?OrderId:(?P<order>[^,]+),(?P<message>.*)$",
    re.IGNORECASE,
)
LABELS = {
    "log_id": ("logid", "log id", "upload logid"),
    "company_db": ("companydb", "company db", "database"),
    "import_type": ("importtype", "import type"),
    "file_name": ("filename", "file name"),
    "status": ("status", "result"),
    "je_reference": ("je ref", "je reference", "jetransid", "transid"),
    "reconciliation_reference": ("reconciliation ref", "reconciliation reference"),
}


def _label_values(text: str) -> dict[str, str]:
    values: dict[str, str] = {}
    for line in text.splitlines():
        match = re.match(r"^\s*([^:=]+?)\s*[:=]\s*(.*?)\s*$", line)
        if not match:
            continue
        label = re.sub(r"\s+", " ", match.group(1).strip().lower())
        for key, aliases in LABELS.items():
            if label in aliases and match.group(2):
                values[key] = match.group(2).strip()
    upload = re.search(r"Upload\s+LogID\s*:\s*(\d+)", text, re.IGNORECASE)
    if upload:
        values["log_id"] = upload.group(1)
    return values


def parse_txt(text: str) -> tuple[dict[str, str], list[dict[str, object]]]:
    header = _label_values(text)
    errors: list[dict[str, object]] = []
    for line in text.splitlines():
        match = ROW_RE.match(line.strip())
        if not match:
            continue
        message = match.group("message").strip().rstrip(",")
        order_item = match.group("order").strip()
        period_match = re.search(r"(?:Period|งวด)\s*[:=]?\s*(\d+)", message, re.IGNORECASE)
        errors.append({
            "row_number": int(match.group("row")),
            "row_ref": match.group("ref"),
            "order_item": order_item,
            "period": int(period_match.group(1)) if period_match else None,
            "message": message,
            "source": "TXT",
        })
    return header, errors


def _xlsx_rows(path: Path) -> list[list[str]]:
    with zipfile.ZipFile(path) as archive:
        shared: list[str] = []
        if "xl/sharedStrings.xml" in archive.namelist():
            root = ET.fromstring(archive.read("xl/sharedStrings.xml"))
            shared = ["".join(t.text or "" for t in si.findall(".//m:t", NS))
                      for si in root.findall("m:si", NS)]
        workbook = ET.fromstring(archive.read("xl/workbook.xml"))
        rels = ET.fromstring(archive.read("xl/_rels/workbook.xml.rels"))
        rel_targets = {r.attrib["Id"]: r.attrib["Target"] for r in rels}
        rel_ns = "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id"
        sheet = workbook.find("m:sheets/m:sheet", NS)
        if sheet is None:
            return []
        target = rel_targets[sheet.attrib[rel_ns]].lstrip("/")
        if not target.startswith("xl/"):
            target = "xl/" + target
        root = ET.fromstring(archive.read(target))
        rows: list[list[str]] = []
        for row in root.findall(".//m:sheetData/m:row", NS):
            cells: list[str] = []
            for cell in row.findall("m:c", NS):
                reference = cell.attrib.get("r", "")
                letters = re.match(r"([A-Z]+)", reference.upper())
                if letters:
                    column = 0
                    for letter in letters.group(1):
                        column = column * 26 + ord(letter) - ord("A") + 1
                    column -= 1
                else:
                    column = len(cells)
                while len(cells) <= column:
                    cells.append("")
                value = cell.findtext("m:v", default="", namespaces=NS)
                if cell.attrib.get("t") == "s" and value:
                    value = shared[int(value)]
                elif cell.attrib.get("t") == "inlineStr":
                    value = "".join(t.text or "" for t in cell.findall(".//m:t", NS))
                cells[column] = value.strip()
            rows.append(cells)
        return rows


def parse_xlsx(path: Path) -> list[dict[str, object]]:
    rows = _xlsx_rows(path)
    if not rows:
        return []
    names = [re.sub(r"[^a-z0-9]", "", value.lower()) for value in rows[0]]
    aliases = {
        "order_item": {"orderitem", "orderid"}, "period": {"period"},
        "message": {"message", "errormessage", "error"}, "row_ref": {"row", "rowref"},
    }
    columns = {key: next((i for i, name in enumerate(names) if name in accepted), None)
               for key, accepted in aliases.items()}
    result: list[dict[str, object]] = []
    for number, row in enumerate(rows[1:], 2):
        def get(key: str) -> str:
            index = columns[key]
            return row[index].strip() if index is not None and index < len(row) else ""
        if not get("order_item") and not get("message"):
            continue
        period = get("period")
        result.append({"row_number": number, "row_ref": get("row_ref") or None,
                       "order_item": get("order_item") or None,
                       "period": int(period) if period.isdigit() else None,
                       "message": get("message"), "source": "XLSX"})
    return result


def parse(txt_path: Path, xlsx_path: Path | None = None) -> dict[str, object]:
    text = txt_path.read_text(encoding="utf-8-sig")
    header, txt_errors = parse_txt(text)
    xlsx_errors = parse_xlsx(xlsx_path) if xlsx_path else []
    errors = xlsx_errors or txt_errors
    if not header.get("log_id"):
        match = re.search(r"(?:^|\D)(\d{4,})(?:\D|$)", txt_path.stem)
        if match:
            header["log_id"] = match.group(1)
    required = ("log_id", "company_db", "import_type", "file_name", "status")
    missing = [key for key in required if not header.get(key)]
    return {"header": header, "errors": errors, "missing_required_header": missing}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("txt", type=Path)
    parser.add_argument("--xlsx", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    document = parse(args.txt, args.xlsx)
    encoded = json.dumps(document, ensure_ascii=False, indent=2)
    if args.output:
        args.output.write_text(encoded + "\n", encoding="utf-8")
    else:
        print(encoded)
    if document["missing_required_header"]:
        raise SystemExit(2)


if __name__ == "__main__":
    main()
