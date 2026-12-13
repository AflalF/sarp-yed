# Builds the small GN-list fixtures the capture tests read (out/gn_list.xlsx, out/gn_list.csv).
# Optional: python3 make_fixtures.py /path/to/DS_GN_audit.xlsx  (copied to out/DS_GN_audit.xlsx for t3.js)
import os, sys, shutil, openpyxl
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out"); os.makedirs(out, exist_ok=True)
wb = openpyxl.Workbook(); ws = wb.active; ws.title = "GN list"
for r in [["District", "DS division", "GN number", "GN name"], ["Vavuniya", "Vavuniya South", "214", "Nedunkulam"], ["Vavuniya", "Vavuniya South", "215", "Poovarasankulam"],
          ["Mannar", "Madhu", "MN/12", "Palampiddy"], ["Mannar", "Madhu", "", "Periyapandivirichchan"], ["Matale", "Dambulla", "E/45", "Kandalama"], ["Matale", "Dambulla", "E/46", "Kapuwatta"]]:
    ws.append(r)
wb.save(os.path.join(out, "gn_list.xlsx"))
open(os.path.join(out, "gn_list.csv"), "w", encoding="utf-8").write('District,DS division,GN number,GN name\nKurunegala,Galgamuwa,"12, A","Galgamuwa, North"\n')
if len(sys.argv) > 1: shutil.copy(sys.argv[1], os.path.join(out, "DS_GN_audit.xlsx"))
print("fixtures written to", out)
