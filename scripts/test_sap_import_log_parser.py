import tempfile
import unittest
import zipfile
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from sap_import_log_parser import parse


def make_xlsx(path: Path) -> None:
    files = {
        "xl/workbook.xml": '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Errors" sheetId="1" r:id="rId1"/></sheets></workbook>',
        "xl/_rels/workbook.xml.rels": '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Target="worksheets/sheet1.xml" Type="x"/></Relationships>',
        "xl/worksheets/sheet1.xml": '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row><c r="A1" t="inlineStr"><is><t>OrderItem</t></is></c><c r="C1" t="inlineStr"><is><t>Period</t></is></c><c r="E1" t="inlineStr"><is><t>Error Message</t></is></c></row><row><c r="A2" t="inlineStr"><is><t>SYNTHETIC-ITEM-1</t></is></c><c r="C2"><v>2</v></c><c r="E2" t="inlineStr"><is><t>Synthetic validation error</t></is></c></row></sheetData></worksheet>',
    }
    with zipfile.ZipFile(path, "w") as archive:
        for name, body in files.items():
            archive.writestr(name, body)


class ParserTest(unittest.TestCase):
    def test_txt_header_and_rows(self):
        with tempfile.TemporaryDirectory() as directory:
            txt = Path(directory) / "synthetic.txt"
            txt.write_text("Upload LogID: 90001\nCompanyDB: RCB_LIVE_DB\nImportType: TEST\nFileName: SYNTHETIC.csv\nStatus: Success with error\nRow#7,Ref.Row[3]OrderId:SYNTHETIC-ITEM-1,Period:2,Synthetic error,\n", encoding="utf-8")
            result = parse(txt)
            self.assertEqual(result["header"]["log_id"], "90001")
            self.assertEqual(result["errors"][0]["period"], 2)
            self.assertEqual(result["missing_required_header"], [])

    def test_xlsx_wins_for_structured_errors(self):
        with tempfile.TemporaryDirectory() as directory:
            txt = Path(directory) / "90002.txt"
            xlsx = Path(directory) / "90002.xlsx"
            txt.write_text("Upload LogID: 90002\nCompany DB: RCL_LIVE_DB\nImport Type: TEST\nFile Name: SYNTHETIC.csv\nStatus: Success with error\n", encoding="utf-8")
            make_xlsx(xlsx)
            result = parse(txt, xlsx)
            self.assertEqual(result["errors"][0]["source"], "XLSX")
            self.assertEqual(result["errors"][0]["order_item"], "SYNTHETIC-ITEM-1")
            self.assertEqual(result["errors"][0]["period"], 2)
            self.assertEqual(result["errors"][0]["message"], "Synthetic validation error")

    def test_loader_merge_keys_are_idempotent(self):
        source = (Path(__file__).resolve().parent / "sap_import_log_loader.py").read_text(encoding="utf-8")
        self.assertIn("ON T.log_id=CAST(S.log_id AS STRING)\n", source)
        self.assertIn("ON T.log_id=CAST(S.log_id AS STRING) AND T.detail_seq=S.detail_seq", source)
        self.assertIn('run("bq", "update", "--expiration", "3600"', source)
        self.assertIn('log_prefix = txt.stem.split("_", 1)[0]', source)


if __name__ == "__main__":
    unittest.main()
