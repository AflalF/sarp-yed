# SARP YED Management System: data capture form, demo and specification

Work for Indo-Lanka Greenhouse and Agri Solutions (Pvt) Ltd, technical consultants to the Youth Enterprise Development (YED) component of SARP (Smallholder Agribusiness and Resilience Project, Ministry of Agriculture / IFAD).

This repository contains no applicant data. Never commit capture backups or Excel exports.

## Online

- Main page: the **pilot** (no sample data; asks for the user's name; records stay in that browser only; daily backup under Backup and export): https://sarp-yed.vercel.app/ and https://aflalf.github.io/sarp-yed/
- Demo with 31 fictional applicants, for presentations (separate browser storage, never mixes with the pilot): https://sarp-yed.vercel.app/demo/sarp-yed-demo.html

The pilot has no server, database or logins: anyone with the link can choose any role, and each browser holds its own records. Use one computer for data entry and back up daily until the shared database (PostgreSQL, hosted in Sri Lanka) and logins are built.
- Capture form: https://aflalf.github.io/sarp-yed/capture-form/SARP_YED_Data_Capture.html (for showing the form; use the downloaded file for real data)

## What is here

| Folder | Contents |
| --- | --- |
| `index.html` | The system demo, served as the main page of the site; its "Data capture form" menu item opens `capture-form/SARP_YED_Data_Capture.html` inside it. Keep it identical to `demo/sarp-yed-demo.html`. |
| `capture-form/` | `SARP_YED_Data_Capture.html`: offline pre-registration capture form (single file, Chrome or Edge). `location_master.json`: the location master data built into the form and the system (District → DS → GND → GND number and SARP code; 1,608 GNDs, 61 DS, from the six district files of 13 December 2026). |
| `demo/` | `sarp-yed-demo.html`: clickable demo of the full management system (10 roles incl. Ministry Official, 31 fictional applicants, capture import, Applicant Summary Report), aligned to specification v1.4. |
| `docs/` | Functional and technical specification v1.4, location master data validation report, website QA results, demo script. |
| `tests/capture-form/` | Playwright tests for the capture form, including the 85-applicant run and cell-by-cell Excel check. |
| `tests/demo/` | Playwright QA suite for the demo (78 scenarios). `tests/build_qa_workbook.py` builds the QA results workbook. |
| `tools/` | `build_spec.js`: generates the specification Word file (docx-js) from the images in `tools/assets`. |

## Using the files

- **Capture form and demo:** download the `.html` file and open it in Chrome or Edge. No server or internet needed. Data stays in that browser until exported.
- **User guide for the capture form:** see the separate guide document shared with the team.

## Running the tests

Requires Node.js 18+ and Playwright (`npm i -D playwright && npx playwright install chromium`).

```bash
# demo QA suite (78 scenarios)
node tests/demo/qa_suite.js

# capture form suites
python3 tests/capture-form/make_fixtures.py   # small master-data fixtures for t2, t3, t6, t8
node tests/capture-form/t3.js      # location master data and District → DS → GND cascade
node tests/capture-form/t5.js      # session setup
node tests/capture-form/t6.js      # GND number and SARP code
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
APP=http://localhost:8766/sarp-yed/ node tests/demo/qa_suite.js   # 78 demo scenarios on the main page
```

Latest results: `docs/SARP_YED_Website_QA_Results.xlsx` (all passed, 13 December 2026).

## Building the specification

```bash
cd tools && npm i docx && node build_spec.js
```

The script reads the images in `tools/assets/` and writes `docs/SARP_YED_Functional_Technical_Specification_v1.4.docx`.

## Status

- Capture form: version 3 (13 December 2026): SOP-01 changes (resource item list, registration date and location, official GN numbers, consultancy question removed).
- Location master data (13 December 2026): mandatory District → DS → GND, automatic locked SARP code, optional GND number, validated master-data upload in Settings (system) and Session setup (capture form).
- Demo: aligned to specification v1.4 (13 December 2026): SOP-01 changes, including filters, continuous status, Applicant Summary Report, Senior Team verification and Ministry screening.
- Open decisions are listed in Section 15 of the specification.
