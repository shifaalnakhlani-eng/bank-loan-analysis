"""Build the filterable Excel report without external Python dependencies."""
from datetime import date
from decimal import Decimal
from html import escape
from zipfile import ZIP_DEFLATED, ZipFile

from verify import LABELS, ROOT, read

MAIN = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
DOCREL = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
RELS = "http://schemas.openxmlformats.org/package/2006/relationships"
TYPES = "http://schemas.openxmlformats.org/package/2006/content-types"
HEADER = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
INTEGER = {"loan_id", "loans", "good", "bad", "open", "term_months"}
MONEY = {"funded", "repaid"}
NOTES = [
    ("Source", "LendingClub 2007–2011 public archive, Kaggle version 1."),
    ("Loans", "One row per funded loan. Use header filters to select records."),
    ("Outcomes", "Good = Fully Paid, Bad = Charged Off, Open = Current at the source snapshot."),
    ("Repayments", "Cumulative receipts grouped by origination month. Values are denominated in USD."),
    ("Rates", "Interest and DTI use percent units. Month-over-month rate changes use percentage points."),
    ("MoM", "Changes compare against the prior calendar month. A missing or zero baseline yields a blank relative change."),
]


def xml(tag, body, attrs=""):
    return f'{HEADER}<{tag} xmlns="{MAIN}" {attrs}>{body}</{tag}>'


def cell(ref, field, value, header=False):
    if header:
        return f'<c r="{ref}" s="1" t="inlineStr"><is><t>{escape(value)}</t></is></c>'
    if not value:
        return ""
    if field == "issue_month":
        serial = (date.fromisoformat(value) - date(1899, 12, 30)).days
        return f'<c r="{ref}" s="5"><v>{serial}</v></c>'
    if field in INTEGER or field in MONEY or field.endswith(("_pct", "_pp")):
        style = 2 if field in MONEY else 3 if field.endswith("_pct") else 4 if field.endswith("_pp") else 0
        return f'<c r="{ref}" s="{style}"><v>{Decimal(value)}</v></c>'
    return f'<c r="{ref}" t="inlineStr"><is><t>{escape(value)}</t></is></c>'


def worksheet(rows):
    fields = list(rows[0])
    columns = [chr(65 + index) for index in range(len(fields))]
    bounds = f"A1:{columns[-1]}{len(rows) + 1}"
    views = '<sheetViews><sheetView showGridLines="0" workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>'
    widths = "".join(f'<col min="{i}" max="{i}" width="{105 if field == "Definition" else max(15, len(field) + 4)}" customWidth="1"/>'
                     for i, field in enumerate(fields, 1))
    body = ['<row r="1">', *(cell(f"{col}1", field, field.replace("_", " ").title(), True)
                              for col, field in zip(columns, fields)), '</row>']
    for index, row in enumerate(rows, 2):
        body.append(f'<row r="{index}">')
        body.extend(cell(f"{col}{index}", field, row[field]) for col, field in zip(columns, fields))
        body.append('</row>')
    return xml("worksheet", f'<dimension ref="{bounds}"/>{views}<cols>{widths}</cols>'
               f'<sheetData>{"".join(body)}</sheetData><autoFilter ref="{bounds}"/>')


STYLES = """
<numFmts count="4"><numFmt numFmtId="164" formatCode="&quot;$&quot;#,##0.00"/>
<numFmt numFmtId="165" formatCode="0.00&quot;%&quot;"/>
<numFmt numFmtId="166" formatCode="0.00&quot; pp&quot;"/><numFmt numFmtId="167" formatCode="mmm yyyy"/></numFmts>
<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>
<font><b/><color rgb="FFFFFFFF"/><sz val="11"/><name val="Calibri"/></font></fonts>
<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FF102B43"/><bgColor indexed="64"/></patternFill></fill></fills>
<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>
<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="6"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>
<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>
<xf numFmtId="166" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/><xf numFmtId="167" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/></cellXfs>
<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
"""


def relationship(identifier, kind, target):
    return f'<Relationship Id="{identifier}" Type="{DOCREL}/{kind}" Target="{target}"/>'


def build():
    loans = read("lendingclub_loans")
    for row in loans:
        row["outcome"] = LABELS[row["loan_status"]]
    sheets = {"Guide": [dict(Topic=topic, Definition=note) for topic, note in NOTES],
              "Summary": read("summary"), "Outcomes": read("outcomes"), "Monthly": read("monthly"),
              "Purpose": read("purpose"), "Loans": loans}
    names = "".join(f'<sheet name="{name}" sheetId="{i}" r:id="rId{i}"/>' for i, name in enumerate(sheets, 1))
    rels = "".join(relationship(f"rId{i}", "worksheet", f"worksheets/sheet{i}.xml")
                   for i in range(1, len(sheets) + 1))
    rels += relationship("rIdStyles", "styles", "styles.xml")
    types = ('<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
             '<Default Extension="xml" ContentType="application/xml"/>')
    prefix = "application/vnd.openxmlformats-officedocument.spreadsheetml."
    types += f'<Override PartName="/xl/workbook.xml" ContentType="{prefix}sheet.main+xml"/>'
    types += f'<Override PartName="/xl/styles.xml" ContentType="{prefix}styles+xml"/>'
    types += "".join(f'<Override PartName="/xl/worksheets/sheet{i}.xml" ContentType="{prefix}worksheet+xml"/>'
                     for i in range(1, len(sheets) + 1))
    path = ROOT / "data/lendingclub_analysis.xlsx"
    with ZipFile(path, "w", ZIP_DEFLATED, compresslevel=6) as book:
        book.writestr("[Content_Types].xml", f'{HEADER}<Types xmlns="{TYPES}">{types}</Types>')
        book.writestr("_rels/.rels", f'{HEADER}<Relationships xmlns="{RELS}">'
                      f'{relationship("rId1", "officeDocument", "xl/workbook.xml")}</Relationships>')
        book.writestr("xl/workbook.xml", xml("workbook", f"<bookViews><workbookView/></bookViews><sheets>{names}</sheets>", f'xmlns:r="{DOCREL}"'))
        book.writestr("xl/_rels/workbook.xml.rels", f'{HEADER}<Relationships xmlns="{RELS}">{rels}</Relationships>')
        book.writestr("xl/styles.xml", xml("styleSheet", STYLES))
        for index, rows in enumerate(sheets.values(), 1):
            book.writestr(f"xl/worksheets/sheet{index}.xml", worksheet(rows))
    print(f"Built {path.name} with {len(sheets)} sheets and {len(loans):,} loan records.")


if __name__ == "__main__":
    build()
