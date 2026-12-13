# Builds docs/SARP_YED_Website_QA_Results.xlsx from the result files the test scripts write.
# Run after: site_qa.js, demo qa_suite.js (on the main page), capture t2/t3/t5/t6/t7/t8 (t3-t7 stdout saved to out/stdout_tN.txt), run85.js, compare.py.
import json, os, sys, datetime
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment
HERE = os.path.dirname(os.path.abspath(__file__)); CF = os.path.join(HERE, "capture-form", "out")
commit = sys.argv[1] if len(sys.argv) > 1 else "(working copy)"
rows = []
for r in json.load(open(os.path.join(HERE, "upload", "out", "results.json"))):
    rows.append((r["id"], r["area"], r["name"], r["result"], r.get("detail") or None))
for r in json.load(open(os.path.join(HERE, "live", "live_results.json"))):
    rows.append((r["id"], r["area"], r["name"], r["result"], r.get("detail") or None))
for r in json.load(open(os.path.join(HERE, "site", "out", "site_results.json"))):
    rows.append((r["id"], "Website: " + r["area"], r["name"], r["result"], r.get("detail") or None))
for r in json.load(open(os.path.join(HERE, "demo", "out", "results.json")))["results"]:
    rows.append((r["id"], "Demo: " + r["area"], r["title"], "PASS" if r["status"] == "Pass" else "FAIL", r["actual"] or None))
for r in json.load(open(os.path.join(CF, "run85_results.json"))):
    area = "Form: automatic save to folder" if r["id"].startswith("AS") else "Form: 85-applicant run"
    rows.append((r["id"], area, r["name"], r["result"], r.get("detail") or None))
cmp = json.load(open(os.path.join(CF, "compare_result.json")))
rows.append(("XL-01", "Form: Excel completeness", f"All {cmp['checked']:,} values for 85 applicants match what was typed", "PASS" if not cmp["mismatch"] else "FAIL", None))
rows.append(("XL-02", "Form: Excel completeness", f"Resource rows complete: {cmp['ex_rows'][0]} existing and {cmp['rq_rows'][0]} required", "PASS" if cmp["ex_rows"][2] and cmp["rq_rows"][2] else "FAIL", None))
def lines(prefix, area, items):
    for i, (st, name, det) in enumerate(items, 1):
        rows.append((f"{prefix}-{i:02d}", area, name, st, det or None))
lines("FB", "Form: fields, checks, backups", json.load(open(os.path.join(CF, "results2.json"))))
for t, prefix, area in [("t3", "DL", "Form: location master data and cascade"), ("t5", "SU", "Form: session setup"), ("t6", "GN", "Form: GND number and SARP code"), ("t7", "SP", "Form: summary and paper form")]:
    items = []
    for ln in open(os.path.join(CF, f"stdout_{t}.txt"), encoding="utf-8"):
        p = ln.rstrip("\n").split(" | ")
        if len(p) >= 2 and p[0] in ("PASS", "FAIL"): items.append((p[0], p[1], " | ".join(p[2:]).strip()))
    lines(prefix, area, items)
lines("S1", "Form: SOP-01 changes", json.load(open(os.path.join(CF, "results8.json"))))

wb = Workbook(); ws = wb.active; ws.title = "Summary"; rs = wb.create_sheet("Results")
hdr = Font(name="Arial", bold=True, color="FFFFFF"); fill = PatternFill("solid", fgColor="1F5E2B"); base = Font(name="Arial", size=10)
rs.append(["Test ID", "Area", "What was checked", "Result", "Detail"])
for c in rs[1]: c.font = hdr; c.fill = fill
for r in rows: rs.append(list(r))
for row in rs.iter_rows(min_row=2):
    for c in row: c.font = base; c.alignment = Alignment(vertical="top", wrap_text=c.column in (3, 5))
for col, w in zip("ABCDE", (10, 30, 70, 9, 70)): rs.column_dimensions[col].width = w
rs.freeze_panes = "A2"; rs.auto_filter.ref = f"A1:E{len(rows) + 1}"
n = len(rows) + 1
ws["A1"] = "SARP YED Management System: full QA results (live system)"; ws["A1"].font = Font(name="Arial", bold=True, size=14)
ws["A2"] = (f"Run on {datetime.date.today():%d %B %Y} against commit {commit} of github.com/AflalF/sarp-yed. Live checks (DB, LV) ran on the live database (Supabase, Singapore) and website "
            "(indo-lanka.net / sarp-yed.vercel.app); the other suites ran on an exact copy in Chromium. Test data is fictional and was removed from the live database.")
ws["A2"].font = base; ws["A2"].alignment = Alignment(wrap_text=True); ws.merge_cells("A2:F2"); ws.row_dimensions[2].height = 48
ws.append([]); ws.append(["Area", "Tests", "Passed", "Failed", "Fixed", "Open / not run"])
for c in ws[4]: c.font = hdr; c.fill = fill
areas = list(dict.fromkeys(r[1] for r in rows)); first = 5
for i, a in enumerate(areas):
    r = first + i
    ws.append([a, f"=COUNTIF(Results!$B$2:$B${n},A{r})", f'=COUNTIFS(Results!$B$2:$B${n},A{r},Results!$D$2:$D${n},"PASS")', f'=COUNTIFS(Results!$B$2:$B${n},A{r},Results!$D$2:$D${n},"FAIL")', f'=COUNTIFS(Results!$B$2:$B${n},A{r},Results!$D$2:$D${n},"FIXED")', f'=COUNTIFS(Results!$B$2:$B${n},A{r},Results!$D$2:$D${n},"OPEN")+COUNTIFS(Results!$B$2:$B${n},A{r},Results!$D$2:$D${n},"NOT RUN")'])
last = first + len(areas) - 1
ws.append(["Total", f"=SUM(B{first}:B{last})", f"=SUM(C{first}:C{last})", f"=SUM(D{first}:D{last})", f"=SUM(E{first}:E{last})", f"=SUM(F{first}:F{last})"])
for row in ws.iter_rows(min_row=first, max_row=last + 1):
    for c in row: c.font = Font(name="Arial", size=10, bold=(c.row == last + 1))
notes = ["Notes",
         "1. SOP-01 changes covered: resource item list with Other (specify); linked District, DS and GN with uploaded official GN numbers; consultancy consent removed; WhatsApp, email, registration date and location; Applicants list filters and one continuous status; Applicant Summary Report with Senior Team verification; Ministry screening, physical visit and clearance with remarks history.",
         "2. Database checks DB-01 to DB-34 sign in as each role (Field Officer, Senior Team, Ministry, Freelancer, Manager, System Administrator, no access, not signed in) inside one transaction that is rolled back, so they leave no data.",
         "3. Open items: switch on daily backups and leaked-password protection (Supabase Pro); written PMU/Ministry approval for hosting in Singapore; sign in once with each real staff role after accounts are created.",
         "4. Automatic save to a folder (offline capture form) was tested with a simulated folder. Test it once for real on the capture laptop."]
ws.append([])
for t in notes:
    ws.append([t]); c = ws.cell(row=ws.max_row, column=1); c.font = Font(name="Arial", size=10, bold=(t == "Notes")); c.alignment = Alignment(wrap_text=True)
    ws.merge_cells(start_row=ws.max_row, start_column=1, end_row=ws.max_row, end_column=6); ws.row_dimensions[ws.max_row].height = 15 if t == "Notes" else 44
for col, w in zip("ABCDEF", (38, 10, 10, 10, 10, 14)): ws.column_dimensions[col].width = w
out = os.path.join(HERE, "..", "docs", "SARP_YED_Website_QA_Results.xlsx"); wb.save(out)
print(len(rows), "results;", sum(r[3] == "PASS" for r in rows), "passed ->", out)
