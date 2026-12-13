# Fills a copy of the upload template the way a field team would (fictional people), including rows that must be skipped.
import os, datetime
from openpyxl import load_workbook
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(os.path.dirname(HERE))
wb = load_workbook(os.path.join(ROOT, "templates", "SARP_YED_Applicant_Upload_Template.xlsx"))
ws = wb["Applicants"]
def nic(year, doy, female=False, tail="0123"): return f"{year}{doy + (500 if female else 0):03d}{tail}"[:12].ljust(12, "0")
rows = [
 # ref, regDate, regLoc, district, ds, gnd, sarp, gnNo, asc, name, nic, dob, gender, lang, edu, mobile, wa, email, address, business, category, type, bizReg, ..., consent
 ("N18-001", datetime.date(2026, 11, 18), "Vavuniya South", "Vavuniya", "Vavuniya South", "Asikulam", "", "", "", "Kumaran Selvam", "200013600123", datetime.date(2000, 5, 15), "Male", "Tamil", "G.C.E. A/L", "771234567", "", "", "12 Main St, Vavuniya", "Chilli cultivation", "Vegetable cultivation", "Start-up", "Yes"),
 ("N18-002", "18/11/2026", "Vavuniya", "VAV", "Vavuniya", "Kandapuram", "VAU02", "", "", "Priya Nathan", "199865001234", "1998-05-29", "Female", "Tamil", "Degree", "0779876543", "0779876543", "priya@example.com", "4 Lake Rd", "Mushroom house", "Mushroom production", "Scale-up", "yes"),
 ("N18-003", "2026-11-18", "Vavuniya South", "Vavuniya", "Vavuniya South", "Not A Real GND", "", "", "", "Ravi Typed Location", "199720001234", "1997-07-19", "Male", "Tamil", "", "0711111111", "", "", "1 Road", "Goat rearing", "Livestock", "Start-up", "Yes"),
 ("N18-004", "2026-11-18", "Madhu", "Mannar", "Madhu", "Madhu", "", "", "", "Mannar Applicant", "199915001234", "1999-05-29", "Male", "Tamil", "", "0722222222", "", "", "Madhu", "Fish pond", "Aquaculture", "Start-up", "Yes"),
 ("N18-005", "2026-11-18", "Vavuniya South", "Vavuniya", "Vavuniya South", "Alagalla", "", "", "", "No Consent Person", "199810001234", "1998-04-09", "Male", "Tamil", "", "0733333333", "", "", "x", "y", "Marketing", "Start-up", "No"),
 ("N18-006", "2026-11-18", "Vavuniya South", "Vavuniya", "Vavuniya South", "Alagalla", "", "", "", "Same NIC Twice", "200013600123", "2000-05-15", "Male", "Tamil", "", "0744444444", "", "", "x", "y", "Marketing", "Start-up", "Yes"),
 ("N18-007", "2026-11-18", "Vavuniya South", "Vavuniya", "Vavuniya South", "Alagalla", "", "", "", "Too Old Person", "198510001234", "1985-04-09", "Male", "Sinhala", "", "0755555555", "", "", "x", "Nursery", "Plant nursery", "Start-up", "Yes"),
 ("N18-008", "2026-11-18", "Vavuniya South", "Vavuniya", "Vavuniya South", "Alagalla", "", "", "", "Bad Nic", "12345", "1999-01-01", "Male", "Tamil", "", "0766666666", "", "", "x", "y", "Marketing", "Start-up", "Yes"),
 ("N18-009", "2026-11-18", "Vavuniya", "Vavuniya", "Vavuniya", "Kandapuram", "", "", "", "Missing Bits", "200101501234", "2001-01-15", "", "Tamil", "", "", "", "", "", "", "", "", "Yes"),
]
# columns: indexes in the template (0-based) for the fields above, then consent at its column
head = [c.value.replace(" *", "") for c in ws[1]]
idx = {h: i for i, h in enumerate(head)}
fields = ["Capture ref", "Registration date", "Registration location (DS division)", "District", "DS division", "GND name", "SARP code", "GND number", "Agrarian Service Centre", "Full name (as on NIC)", "NIC number", "Date of birth", "Gender", "Preferred language", "Education qualification", "Mobile number", "WhatsApp number", "Email", "Permanent address", "Proposed agribusiness", "Business category", "Type of business", "Data-use consent signed"]
for r, vals in enumerate(rows, start=3):
    for f, v in zip(fields, vals): ws.cell(row=r, column=idx[f] + 1, value=v)
    ws.cell(row=r, column=idx["Plan: SARP contribution (LKR)"] + 1, value=800000 if r == 3 else None)
ex = wb["Existing resources"]; ex.append(["200013600123", "Kumaran Selvam", "Dug well", 1, "Nos", "Good", ""])
rq = wb["Required resources"]; rq.append(["200013600123", "Kumaran Selvam", "Drip irrigation kit", 1, "set", 150000, "High", ""])
wb.save(os.path.join(HERE, "nov18_upload.xlsx")); print("ok")
