# Builds the small location master-data fixtures the capture tests read (out/gn_list.xlsx, out/gn_list.csv).
# Optional: python3 make_fixtures.py /path/to/DS_GN_audit.xlsx  (copied to out/DS_GN_audit.xlsx for t3.js)
import os, sys, shutil, openpyxl
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out"); os.makedirs(out, exist_ok=True)
wb = openpyxl.Workbook(); ws = wb.active; ws.title = "GN list"
for r in [["District", "DS Division", "GND Name", "GND Number", "SARP Code"], ["Vavuniya", "Vavuniya South", "Nedunkulam", "214", "VAU01"], ["Vavuniya", "Vavuniya South", "Poovarasankulam", "215", "VAU02"],
          ["Mannar", "Madhu", "Palampiddy", "MN/12", "MAN10"], ["Mannar", "Madhu", "Periyapandivirichchan", "", "MAN11"], ["Matale", "Dambulla", "Kandalama", "E/45", "MAT20"], ["Matale", "Dambulla", "Kapuwatta", "E/46", "MAT21"]]:
    ws.append(r)
wb.save(os.path.join(out, "gn_list.xlsx"))
wb2 = openpyxl.Workbook(); w2 = wb2.active
for r in [["District", "DS division", "GN number", "GN name"], ["Vavuniya", "Vavuniya South", "214", "Nedunkulam"]]: w2.append(r)
wb2.save(os.path.join(out, "gn_old_layout.xlsx"))
open(os.path.join(out, "gn_list.csv"), "w", encoding="utf-8").write('District,DS Division,GND Name,GND Number,SARP Code\nKurunegala,Galgamuwa,"Galgamuwa, North","12, A",KUR500\n')
if len(sys.argv) > 1: shutil.copy(sys.argv[1], os.path.join(out, "DS_GN_audit.xlsx"))
print("fixtures written to", out)
