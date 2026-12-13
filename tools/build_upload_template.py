# Builds templates/SARP_YED_Applicant_Upload_Template.xlsx: the Excel format for uploading applicants
# collected outside the system (Upload collected data). Column names match the offline capture form's Excel export.
import json, os
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.worksheet.datavalidation import DataValidation
from openpyxl.comments import Comment
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE)
loc = json.load(open(os.path.join(ROOT, "capture-form", "location_master.json")))
A = "Arial"; hdr = Font(name=A, bold=True, color="FFFFFF"); req_fill = PatternFill("solid", fgColor="1F5E2B"); opt_fill = PatternFill("solid", fgColor="5B7F62")
base = Font(name=A, size=10); ex_font = Font(name=A, size=10, italic=True, color="666666"); thin = Side(style="thin", color="D0D7D1")
DISTRICTS = ["Vavuniya", "Mannar", "Puttalam", "Anuradhapura", "Kurunegala", "Matale"]
CATS = ["Vegetable cultivation", "Fruit cultivation", "Mushroom production", "Protected agriculture", "Plant nursery", "Organic agriculture", "Irrigation technology", "Livestock", "Aquaculture", "Post-harvest management", "Food processing", "Value addition", "Marketing"]
# (header, required, width, kind, note)
COLS = [
 ("Capture ref", False, 12, "text", "Optional. Your own reference (form number); used to link resource rows if there is no NIC."),
 ("Registration date", True, 14, "date", "The date the applicant registered, e.g. 2026-11-18."),
 ("Registration location (DS division)", True, 22, "ds", "Where the registration took place (a DS division name from the Locations sheet)."),
 ("District", True, 14, "district", "One of the six programme districts."),
 ("DS division", True, 22, "ds", "Exactly as on the Locations sheet."),
 ("GND name", True, 24, "text", "Exactly as on the Locations sheet for that DS division."),
 ("SARP code", False, 11, "text", "Optional. If given, it must be the code of that GND on the Locations sheet."),
 ("GND number", False, 11, "text", "Optional for now."),
 ("Agrarian Service Centre", False, 18, "text", ""),
 ("Full name (as on NIC)", True, 26, "text", ""),
 ("NIC number", True, 15, "text", "12 digits, or 9 digits + V/X. Keep this column as Text so leading digits are not lost."),
 ("Date of birth", True, 13, "date", "Must match the NIC."),
 ("Gender", True, 10, "list:Female,Male,Other,Prefer not to say", ""),
 ("Preferred language", True, 12, "list:Tamil,Sinhala,English", ""),
 ("Education qualification", False, 18, "list:Below G.C.E. O/L,G.C.E. O/L,G.C.E. A/L,Vocational / NVQ,Diploma,Degree,Postgraduate", ""),
 ("Mobile number", True, 13, "text", "07X XXX XXXX. Keep as Text so the leading 0 is not lost."),
 ("WhatsApp number", False, 13, "text", ""),
 ("Email", False, 22, "text", ""),
 ("Permanent address", True, 30, "text", ""),
 ("Proposed agribusiness", True, 26, "text", ""),
 ("Business category", True, 20, "category", "From the list, or type another category."),
 ("Type of business", True, 12, "list:Start-up,Scale-up", ""),
 ("Business registered", False, 10, "list:Yes,No", ""),
 ("Business registration number", False, 16, "text", ""),
 ("Registering authority", False, 18, "text", ""),
 ("Land / building ownership", False, 14, "list:Owned,Leased,Family-owned,Other", ""),
 ("Ownership (other)", False, 14, "text", "If ownership is Other, say what it is."),
 ("Land extent (acres)", False, 10, "number", ""),
 ("Related experience (years)", False, 10, "number", ""),
 ("Related experience", False, 24, "text", ""),
 ("Plan: total investment (LKR)", False, 14, "money", ""),
 ("Plan: own contribution (LKR)", False, 14, "money", ""),
 ("Plan: bank loan (LKR)", False, 14, "money", ""),
 ("Plan: SARP contribution (LKR)", False, 14, "money", "Up to the maximum grant (Settings)."),
 ("Existing resources (description)", False, 26, "text", ""),
 ("Required resources (description)", False, 26, "text", ""),
 ("Data-use consent signed", True, 10, "list:Yes,No", "Rows without a signed consent form are not loaded."),
 ("Consent form ref", False, 12, "text", ""),
 ("NIC copy collected", False, 10, "list:Yes,No", ""),
 ("Remarks", False, 24, "text", ""),
 ("Captured by", False, 16, "text", "Name of the officer who collected the data."),
 ("Venue / session", False, 18, "text", "e.g. Vavuniya DS office, 18 Nov 2026."),
]
EXAMPLE = ["EX-001", "2026-11-18", "Vavuniya South", "Vavuniya", "Vavuniya South", "Asikulam", "VAU01", "", "Vavuniya South ASC", "EXAMPLE ROW - DELETE ME", "200013600123", "2000-05-15", "Male", "Tamil", "G.C.E. A/L", "0771234567", "0771234567", "", "12 Main Street, Vavuniya", "Chilli and onion cultivation", "Vegetable cultivation", "Start-up", "No", "", "", "Family-owned", "", 1.5, 3, "Helped on family farm", 1500000, 300000, 300000, 900000, "1.5 acres family land, dug well", "Drip irrigation kit, water pump", "Yes", "CF-0001", "Yes", "", "K. Tharshan", "Vavuniya DS office, 18 Nov 2026"]
assert len(EXAMPLE) == len(COLS)
wb = Workbook()
# ---- Instructions
ins = wb.active; ins.title = "Instructions"
lines = [("SARP YED: applicant upload template", True),
 ("Use this file to load applicants collected outside the system (for example the data collection of 18 November 2026) into the SARP YED Management System: menu Upload collected data.", False),
 ("", False),
 ("How to fill it", True),
 ("1. One row per applicant on the Applicants sheet, starting on row 3. Row 2 is an example: delete it before uploading.", False),
 ("2. Columns with a dark green header and * are required. Light green columns are optional.", False),
 ("3. District, DS division and GND name must be written exactly as on the Locations sheet (copy and paste). The SARP code fills in automatically in the system.", False),
 ("4. NIC and phone numbers: keep these columns as Text (they already are) so leading digits and zeros are kept.", False),
 ("5. Dates: type them as 2026-11-18 or 18/11/2026.", False),
 ("6. Resources (optional): one row per item on the Existing resources and Required resources sheets, with the applicant's NIC number to link it.", False),
 ("7. Do not change the column names. You can leave out columns you do not use, but keep the header row.", False),
 ("", False),
 ("What happens when you upload", True),
 ("The system checks every row before saving: valid NIC, date of birth matches the NIC, age within the youth band, programme district, location on the master data, signed consent, and duplicates (in the file and already in the system). You see a preview first.", False),
 ("Rows that pass arrive as Drafts. Open each one, check and correct it with Edit applicant details, then Complete registration (the beneficiary ID is issued then). Rows with a failed check go to eligibility review. Rows without consent, with an invalid NIC, outside the programme districts, outside your own district (Field Officers) or already in the system are skipped, with the reason shown.", False),
 ("The offline data capture form's own Excel export (Applicants sheet) can also be uploaded as it is.", False),
 ("", False),
 ("Personal data", True),
 ("This file holds personal data. Keep it only in the project's secured folder, do not send it by email or chat, and delete it after a successful upload.", False)]
for t, b in lines:
    ins.append([t]); c = ins.cell(row=ins.max_row, column=1); c.font = Font(name=A, size=14 if ins.max_row == 1 else 10, bold=b); c.alignment = Alignment(wrap_text=True, vertical="top")
ins.column_dimensions["A"].width = 120
# ---- Applicants
ws = wb.create_sheet("Applicants")
ws.append([h + (" *" if r else "") for h, r, *_ in COLS])
for i, (h, r, w, kind, note) in enumerate(COLS, 1):
    c = ws.cell(row=1, column=i); c.font = hdr; c.fill = req_fill if r else opt_fill; c.alignment = Alignment(wrap_text=True, vertical="center")
    if note: c.comment = Comment(note, "SARP YED")
    ws.column_dimensions[c.column_letter].width = w
ws.row_dimensions[1].height = 42
ws.append(EXAMPLE)
for c in ws[2]: c.font = ex_font
N = 2000
for i, (h, r, w, kind, note) in enumerate(COLS, 1):
    col = ws.cell(row=1, column=i).column_letter
    for row in range(2, N + 2):
        cell = ws[f"{col}{row}"]
        if kind == "text" or kind in ("ds", "district", "category") or kind.startswith("list"): cell.number_format = "@"
        elif kind == "date": cell.number_format = "yyyy-mm-dd"
        elif kind == "money": cell.number_format = "#,##0"
        elif kind == "number": cell.number_format = "0.0#"
# dropdowns
lists = wb.create_sheet("Lists")
lists.append(["District", "DS division", "Business category"])
dsl = sorted({r[1] for r in loc["rows"]})
for k in range(max(len(DISTRICTS), len(dsl), len(CATS))):
    lists.append([DISTRICTS[k] if k < len(DISTRICTS) else None, dsl[k] if k < len(dsl) else None, CATS[k] if k < len(CATS) else None])
for c in lists[1]: c.font = Font(name=A, bold=True)
def add_dv(col_idx, formula, strict=True, msg=""):
    col = ws.cell(row=1, column=col_idx).column_letter
    dv = DataValidation(type="list", formula1=formula, allow_blank=True, showErrorMessage=strict, errorStyle="stop" if strict else "warning", error=msg or "Choose a value from the list", errorTitle="SARP YED")
    ws.add_data_validation(dv); dv.add(f"{col}2:{col}{N + 1}")
for i, (h, r, w, kind, note) in enumerate(COLS, 1):
    if kind == "district": add_dv(i, f"=Lists!$A$2:$A${len(DISTRICTS) + 1}")
    elif kind == "ds": add_dv(i, f"=Lists!$B$2:$B${len(dsl) + 1}", msg="Use a DS division name from the Locations sheet")
    elif kind == "category": add_dv(i, f"=Lists!$C$2:$C${len(CATS) + 1}", strict=False, msg="Not in the standard list: it will be saved as an Other category")
    elif kind.startswith("list:"): add_dv(i, '"' + kind[5:] + '"')
ws.freeze_panes = "A2"; ws.auto_filter.ref = f"A1:{ws.cell(row=1, column=len(COLS)).column_letter}1"
# ---- resources
for name, heads, widths in [("Existing resources", ["NIC number *", "Applicant", "Item *", "Quantity", "Unit", "Condition / status", "Remarks"], [15, 26, 30, 10, 10, 18, 24]),
                            ("Required resources", ["NIC number *", "Applicant", "Item *", "Quantity", "Unit", "Estimated cost (LKR)", "Priority", "Remarks"], [15, 26, 30, 10, 10, 16, 10, 24])]:
    rs = wb.create_sheet(name); rs.append(heads)
    for i, c in enumerate(rs[1], 1): c.font = hdr; c.fill = req_fill if "*" in c.value else opt_fill; rs.column_dimensions[c.column_letter].width = widths[i - 1]
    rs.append(["200013600123", "EXAMPLE ROW - DELETE ME", "Dug well" if name.startswith("Existing") else "Drip irrigation kit", 1, "Nos" if name.startswith("Existing") else "set"] + (["Good", ""] if name.startswith("Existing") else [150000, "High", ""]))
    for c in rs[2]: c.font = ex_font
    for row in range(2, 5002): rs[f"A{row}"].number_format = "@"
    if name.startswith("Required"):
        dv = DataValidation(type="list", formula1='"High,Medium,Low"', allow_blank=True); rs.add_data_validation(dv); dv.add("G2:G5001")
    rs.freeze_panes = "A2"
# ---- Locations
lo = wb.create_sheet("Locations"); lo.append(["District", "DS division", "GND name", "GND number", "SARP code"])
for c in lo[1]: c.font = hdr; c.fill = req_fill
order = {d: i for i, d in enumerate(DISTRICTS)}
for r in sorted(loc["rows"], key=lambda r: (order.get(r[0], 9), r[1], r[2])): lo.append([r[0], r[1], r[2], r[3] or None, r[4]])
for col, w in zip("ABCDE", (14, 26, 32, 11, 11)): lo.column_dimensions[col].width = w
lo.freeze_panes = "A2"; lo.auto_filter.ref = f"A1:E{lo.max_row}"
for sh in (lists, lo):
    for row in sh.iter_rows(min_row=2):
        for c in row: c.font = base
lists.sheet_state = "hidden"
out = os.path.join(ROOT, "templates", "SARP_YED_Applicant_Upload_Template.xlsx"); wb.save(out); print(out, lo.max_row - 1, "GNDs")
