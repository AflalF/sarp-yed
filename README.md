# SARP YED Management System: data capture form, demo and specification

Work for Indo-Lanka Greenhouse and Agri Solutions (Pvt) Ltd, technical consultants to the Youth Enterprise Development (YED) component of SARP (Smallholder Agribusiness and Resilience Project, Ministry of Agriculture / IFAD).

This repository contains no applicant data. Never commit capture backups or Excel exports.

## Online

- Main page (the system demo; the data capture form is in its menu): https://aflalf.github.io/sarp-yed/
- Demo: https://aflalf.github.io/sarp-yed/demo/sarp-yed-demo.html
- Capture form: https://aflalf.github.io/sarp-yed/capture-form/SARP_YED_Data_Capture.html (for showing the form; use the downloaded file for real data)

## What is here

| Folder | Contents |
| --- | --- |
| `index.html` | The system demo, served as the main page of the site; its "Data capture form" menu item opens `capture-form/SARP_YED_Data_Capture.html` inside it. Keep it identical to `demo/sarp-yed-demo.html`. |
| `capture-form/` | `SARP_YED_Data_Capture.html`: offline pre-registration capture form (single file, Chrome or Edge). `ds_gn_audit_list.json`: the DS/GN audit list built into the form (6 districts, 61 DS, 1,604 GN). |
| `demo/` | `sarp-yed-demo.html`: clickable demo of the full management system (10 roles incl. Ministry Official, 31 fictional applicants, capture import, Applicant Summary Report), aligned to specification v1.3. |
| `docs/` | Functional and technical specification v1.3 (SOP-01 Application Stage changes), website QA results, demo script. |
| `tests/capture-form/` | Playwright tests for the capture form, including the 85-applicant run and cell-by-cell Excel check. |
| `tests/demo/` | Playwright QA suite for the demo (75 scenarios). `tests/build_qa_workbook.py` builds the QA results workbook. |
| `tools/` | `build_spec.js`: generates the specification Word file (docx-js) from the images in `tools/assets`. |

## Using the files

- **Capture form and demo:** download the `.html` file and open it in Chrome or Edge. No server or internet needed. Data stays in that browser until exported.
- **User guide for the capture form:** see the separate guide document shared with the team.

## Running the tests

Requires Node.js 18+ and Playwright (`npm i -D playwright && npx playwright install chromium`).

```bash
# demo QA suite (75 scenarios)
node tests/demo/qa_suite.js

# capture form suites
python3 tests/capture-form/make_fixtures.py /path/to/DS_GN_audit.xlsx   # GN-list fixtures (audit workbook optional, for t3)
node tests/capture-form/t3.js      # dropdowns and audit list
node tests/capture-form/t5.js      # session setup
node tests/capture-form/t6.js      # manual GN number
node tests/capture-form/t7.js      # session summary, Excel summary sheet, paper form
node tests/capture-form/t8.js      # SOP-01 changes: item list, registration date/location, GN numbers

# 85-applicant run and Excel check (needs a local web server for the folder auto-save test)
cd capture-form && python3 -m http.server 8765 &   # from the repository root
cd tests/capture-form/out && python3 ../gen.py && node ../run85.js && python3 ../compare.py
```

`t2.js` uses the fixtures from `make_fixtures.py`, and `run85.js` writes `out/folder_backup.json`, which the demo's import tests read.

### Full website QA (as served by GitHub Pages)

```bash
mkdir -p /tmp/site/sarp-yed && cp -r index.html 404.html demo capture-form /tmp/site/sarp-yed/
(cd /tmp/site && python3 -m http.server 8766 &)
node tests/site/site_qa.js                                   # 23 site and end-to-end checks
APP=http://localhost:8766/sarp-yed/ node tests/demo/qa_suite.js   # 75 demo scenarios on the main page
```

Latest results: `docs/SARP_YED_Website_QA_Results.xlsx` (all passed, 13 December 2026).

## Building the specification

```bash
cd tools && npm i docx && node build_spec.js
```

The script reads the images in `tools/assets/` and writes `docs/SARP_YED_Functional_Technical_Specification_v1.3.docx`.

## Status

- Capture form: version 3 (13 December 2026): SOP-01 changes (resource item list, registration date and location, official GN numbers, consultancy question removed).
- Demo: aligned to specification v1.3 (13 December 2026): SOP-01 changes, including filters, continuous status, Applicant Summary Report, Senior Team verification and Ministry screening.
- Open decisions are listed in Section 15 of the specification.
