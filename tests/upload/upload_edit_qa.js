// Upload collected data (Excel) and Edit applicant details: run on the pilot (browser-only) mode, same code as the live system.
const { chromium } = require("playwright"); const path = require("path"), fs = require("fs");
const BASE = process.env.BASE || "http://localhost:8766/sarp-yed/";
const res = []; const ok = (id, name, c, d = "") => { res.push({ id, area: "Upload and edit", name, result: c ? "PASS" : "FAIL", detail: c ? "" : String(d) }); console.log(id, c ? "PASS" : "FAIL", name, c ? "" : d); };
(async () => {
  const b = await chromium.launch(); const ctx = await b.newContext({ acceptDownloads: true, viewport: { width: 1366, height: 900 } });
  await ctx.route("**/config.js", (r) => r.fulfill({ status: 404, body: "" }));
  const p = await ctx.newPage(); const errs = []; p.on("pageerror", (e) => errs.push(e.message));
  await p.goto(BASE); await p.waitForTimeout(400);
  if (await p.locator(".modal #pn").count()) { await p.fill("#pn", "QA Tester"); await p.click("#mok"); }
  const role = async (r) => { await p.selectOption("#roleSel", r); await p.waitForTimeout(150); };
  const nav = async (v) => { await p.click(`[data-nav="${v}"]`); await p.waitForTimeout(200); };
  await role("FO");
  ok("UP-01", "Field Officer has the Upload collected data menu", await p.locator('[data-nav="import"]').count() === 1);
  await nav("import");
  const href = await p.getAttribute('a[download]', "href");
  const tpl = await p.request.get(new URL(href, BASE).href);
  ok("UP-02", "Excel template downloads from the upload page", tpl.status() === 200 && (await tpl.body()).length > 50000, tpl.status());
  await p.setInputFiles("#impFile", path.join(__dirname, "nov18_upload.xlsx")); await p.waitForTimeout(800);
  const prev = await p.textContent("#impPreview");
  ok("UP-03", "Preview counts: 4 Draft, 1 eligibility review, 4 skipped (example row ignored)", /Preview: 9 records/.test(prev) && /4 will arrive as Draft · 1 go to eligibility review · 4 will be skipped/.test(prev), prev.slice(0, 200));
  ok("UP-04", "Skipped rows give the reason: outside district, no consent, NIC twice in file, invalid NIC", ["Outside your district (Mannar)", "No data-use consent", "NIC appears twice in this file", "NIC not valid"].every((t) => prev.includes(t)), prev);
  ok("UP-05", "Typed location, date of birth not matching the NIC, and missing fields are listed as things to fix", /location not on the master data/.test(prev) && /date of birth 1997-07-19 does not match the NIC \(1997-07-18\)/.test(prev) && /missing gender, mobile, address, agribusiness, category, type of business/.test(prev), prev);
  ok("UP-06", "Mobile without leading 0 and dd/mm/yyyy dates are understood (no format complaints)", !/Mobile must|date of birth must/i.test(prev));
  await p.click("#impGo"); await p.waitForTimeout(200); if (await p.locator("#keyBtn").count()) { await p.click("#keyBtn"); await p.waitForTimeout(700); }
  const apps = await p.evaluate(() => DB.apps.map((a) => ({ rec: a.rec, name: a.name, status: a.status, nic: a.nic, mobile: a.mobile, dob: a.dob, regDate: a.regDate, sarp: a.sarpCode, gn: a.gn, resEx: (a.resEx || []).length, resRq: (a.resRq || []).length, fin: a.finPlan && a.finPlan.sarp, note: a.history[0].note })));
  ok("UP-07", "5 records created: 4 Draft and 1 eligibility review", apps.length === 5 && apps.filter((a) => a.status === "DRF").length === 4 && apps.filter((a) => a.status === "ELR").length === 1, JSON.stringify(apps.map((a) => a.status)));
  const k = apps.find((a) => a.name === "Kumaran Selvam");
  ok("UP-08", "Values carried over: mobile 0771234567, dates, SARP code VAU01, resources 1+1, SARP contribution", k && k.mobile === "0771234567" && k.dob === "2000-05-15" && k.regDate === "2026-11-18" && k.sarp === "VAU01" && k.resEx === 1 && k.resRq === 1 && k.fin === 800000, JSON.stringify(k));
  ok("UP-09", "District code VAV and SARP code accepted; history says Excel upload", apps.some((a) => a.name === "Priya Nathan" && a.sarp === "VAU02") && /Excel upload nov18_upload.xlsx/.test(k.note), JSON.stringify(apps.find((a) => a.name === "Priya Nathan")));
  // upload again: everything is now a duplicate
  await nav("import"); await p.setInputFiles("#impFile", path.join(__dirname, "nov18_upload.xlsx")); await p.waitForTimeout(800);
  ok("UP-10", "Uploading the same file again skips the records already in the system", /0 will arrive as Draft · 0 go to eligibility review/.test(await p.textContent("#impPreview")), (await p.textContent("#impPreview")).slice(0, 160));
  // ---------- edit ----------
  const open = async (name) => { const rec = await p.evaluate((n) => { const a = DB.apps.find((x) => x.name === n); return a.id || a.rec; }, name); await p.evaluate((r) => { ui.view = "app"; ui.app = r; render(); }, rec); await p.waitForTimeout(200); return rec; };
  await open("Missing Bits");
  ok("ED-01", "Field Officer sees Edit applicant details on a draft", await p.locator('.actions button:has-text("Edit applicant details")').count() === 1);
  await p.click('.actions button:has-text("Edit applicant details")'); await p.waitForTimeout(300);
  ok("ED-02", "Edit form opens prefilled (name, NIC, DS, GND)", (await p.inputValue('[name="name"]')) === "Missing Bits" && (await p.inputValue('[name="nic"]')) === "200101501234" && (await p.inputValue('[name="ds"]')) === "Vavuniya" && (await p.inputValue('[name="gn"]')) === "VAU02");
  await p.fill('[name="mobile"]', "0712345678"); await p.selectOption('[name="gender"]', "Male"); await p.fill('[name="address"]', "5 New Road");
  await p.click('#regForm button[type="submit"]'); await p.waitForTimeout(300);
  const mb = await p.evaluate(() => { const a = DB.apps.find((x) => x.name === "Missing Bits"); return { status: a.status, mobile: a.mobile, gender: a.gender, address: a.address, hist: a.history[a.history.length - 1].note, edits: (a.edits || []).length, audit: DB.audit[0].action, view: ui.view }; });
  ok("ED-03", "Draft saved with fields still missing; status stays Draft; changes recorded in history, edits list and audit", mb.status === "DRF" && mb.mobile === "0712345678" && mb.gender === "Male" && mb.edits === 1 && /Mobile: \(blank\) → 0712345678/.test(mb.hist) && /Applicant details edited/.test(mb.audit) && mb.view === "app", JSON.stringify(mb));
  // typed location fixed by choosing from master data
  await open("Ravi Typed Location"); await p.click('.actions button:has-text("Edit applicant details")'); await p.waitForTimeout(300);
  ok("ED-04", "Record with a typed location shows it and asks to choose from the master data", /Location typed at capture/.test(await p.textContent("main")));
  await p.selectOption('[name="gn"]', "VAU18"); await p.fill('[name="dob"]', "1997-07-18"); await p.click('#regForm button[type="submit"]'); await p.waitForTimeout(300);
  const rv = await p.evaluate(() => { const a = DB.apps.find((x) => x.name === "Ravi Typed Location"); return { gn: a.gn, sarp: a.sarpCode, issue: !!a.locIssue, dob: a.dob }; });
  ok("ED-05", "Choosing the GND fixes the location (SARP code set, issue cleared); date of birth corrected to match the NIC", rv.gn === "Alagalla" && rv.sarp === "VAU18" && !rv.issue && rv.dob === "1997-07-18", JSON.stringify(rv));
  // complete registration after editing, then edit a registered record
  await open("Kumaran Selvam"); await p.click('.actions button:has-text("Complete registration")'); await p.waitForTimeout(200); await p.click("#mok"); await p.waitForTimeout(300);
  const id = await p.evaluate(() => DB.apps.find((x) => x.name === "Kumaran Selvam").id);
  ok("ED-06", "Uploaded draft completes to Registered with a beneficiary ID", /^SARP-VAV-\d{4}$/.test(id || ""), id);
  await open("Kumaran Selvam"); await p.click('.actions button:has-text("Edit applicant details")'); await p.waitForTimeout(300);
  await p.fill('[name="nic"]', "12345"); await p.click('#regForm button[type="submit"]'); await p.waitForTimeout(200);
  ok("ED-07", "Invalid NIC is refused on a registered record", /NIC format is not valid/.test(await p.textContent("#toast")) && (await p.evaluate(() => DB.apps.find((x) => x.name === "Kumaran Selvam").nic)) === "200013600123");
  await p.fill('[name="nic"]', "200013600123"); await p.fill('[name="mobile"]', "07712"); await p.click('#regForm button[type="submit"]'); await p.waitForTimeout(200);
  ok("ED-08", "Invalid mobile is refused", /Mobile must be/.test(await p.textContent("#toast")));
  await p.fill('[name="mobile"]', "0770000001"); await p.fill('[name="business"]', "Chilli and onion cultivation"); await p.click('#regForm button[type="submit"]'); await p.waitForTimeout(300);
  const ke = await p.evaluate(() => { const a = DB.apps.find((x) => x.name === "Kumaran Selvam"); return { mobile: a.mobile, business: a.business, status: a.status, id: a.id, last: a.history[a.history.length - 1].note }; });
  ok("ED-09", "Registered record edited: values saved, status and ID unchanged, before → after recorded", ke.mobile === "0770000001" && ke.business === "Chilli and onion cultivation" && ke.status === "REG" && ke.id === id && /Proposed agribusiness: Chilli cultivation → Chilli and onion cultivation/.test(ke.last), JSON.stringify(ke));
  await p.click('.actions button:has-text("Edit applicant details")'); await p.waitForTimeout(300); await p.click('#regForm button[type="submit"]'); await p.waitForTimeout(200);
  ok("ED-10", "Saving with no changes says so and records nothing", /No changes to save/.test(await p.textContent("#toast")));
  await p.click('.actions button:has-text("Edit applicant details")'); await p.waitForTimeout(300);
  const distOpts = await p.$$eval('[name="district"] option', (o) => o.map((x) => x.value).filter(Boolean));
  ok("ED-11", "After the ID is issued the district cannot be changed (only its own district offered)", distOpts.length === 1 && distOpts[0] === "VAV", distOpts.join(","));
  await p.fill('[name="dob"]', "1980-01-01"); await p.click('#regForm button[type="submit"]'); await p.waitForTimeout(200);
  ok("ED-12", "Date of birth must still match the NIC", /must match the NIC/.test(await p.textContent("#toast")));
  // roles
  await role("ST"); await open("Priya Nathan");
  ok("ED-13", "Senior Team can edit", await p.locator('.actions button:has-text("Edit applicant details")').count() === 1);
  await role("MG"); await open("Priya Nathan");
  ok("ED-14", "Management can edit", await p.locator('.actions button:has-text("Edit applicant details")').count() === 1);
  await role("MIN"); const minSees = await p.evaluate(() => { const a = DB.apps.find((x) => x.name === "Priya Nathan"); return typeof canEdit === "function" && canEdit(a); });
  ok("ED-15", "Ministry, Freelancer and Reviewer cannot edit applicant details", !minSees && await (async () => { await role("FL"); return !(await p.evaluate(() => canEdit(DB.apps[0]))); })() && await (async () => { await role("RV"); return !(await p.evaluate(() => canEdit(DB.apps[0]))); })());
  await role("ST"); await p.evaluate(() => { const a = DB.apps.find((x) => x.name === "Too Old Person"); a.status = "WDN"; });
  ok("ED-16", "Withdrawn records cannot be edited", !(await p.evaluate(() => canEdit(DB.apps.find((x) => x.name === "Too Old Person")))));
  // capture-form export is accepted too
  ok("UP-11", "No JavaScript errors", errs.length === 0, errs.join(" | "));
  fs.mkdirSync(path.join(__dirname, "out"), { recursive: true }); fs.writeFileSync(path.join(__dirname, "out", "results.json"), JSON.stringify(res, null, 1));
  console.log(`${res.filter((r) => r.result === "PASS").length}/${res.length}`); await b.close();
})().catch((e) => { console.error(e); process.exit(1); });
