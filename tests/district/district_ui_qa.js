// SARP YED — Change 01 (multi-district access) and Change 02 (Vegetable cultivation) screen checks.
// Runs the app page and drives its own functions; the live-system profile is simulated in the page
// (no sign-in, no network). Database rules for the same changes are tested in tests/db/district_qa.sql.
const { chromium } = require("playwright");
const path = require("path");
const APP = process.env.APP || ("file://" + path.resolve(__dirname, "../../demo/sarp-yed-demo.html"));
const R = []; const rec = (id, ok, title, info = "") => { R.push({ id, ok, title, info }); console.log(`${id} ${ok ? "PASS" : "FAIL"} ${title}${info ? " — " + info : ""}`); };

(async () => {
  const b = await chromium.launch();
  const newPage = async () => { const p = await (await b.newContext({ viewport: { width: 1366, height: 900 } })).newPage(); p.errs = []; p.on("pageerror", (e) => p.errs.push(e.message)); p.on("dialog", (d) => d.accept()); await p.goto(APP); await p.waitForTimeout(300); return p; };
  // put the page in "live system" state for one profile (function scope only; nothing is sent anywhere)
  const asLive = (p, r, districts) => p.evaluate(([r, d]) => { CLOUD = true; PROFILE = { user_id: "me", email: "me@qa.invalid", roles: [r], role: r, districts: d }; role = r; }, [r, districts]);
  let p = await newPage();

  // ---------- Change 01 ----------
  await p.selectOption("#roleSel", "FO"); await p.waitForTimeout(80);
  let t = await p.textContent("main");
  rec("MD-01", /Your district: Vavuniya\./.test(t), "Demo Field Officer still works in one district (Vavuniya)");

  await asLive(p, "FO", ["MAN", "VAV"]);
  let v = await p.evaluate(() => ({ codes: scopeCodes(), name: scopeName(), seen: [...new Set(visibleApps().map((a) => a.district))].sort() }));
  rec("MD-02", JSON.stringify(v.seen) === '["MAN","VAV"]', "Field Officer with Mannar + Vavuniya sees records of both, nothing else", v.seen.join(","));
  v = await p.evaluate(() => { ui.view = "register"; render(); return [...document.querySelectorAll('[name="district"] option')].map((o) => o.value).filter(Boolean); });
  rec("MD-03", JSON.stringify(v) === '["MAN","VAV"]', "Registration offers exactly the officer's districts", v.join(","));
  t = await p.textContent("main");
  rec("MD-04", /Your scope: Mannar, Vavuniya/.test(t) && /Quota \(Mannar, Vavuniya\)/.test(t), "Registration page names both districts and their combined quota");
  v = await p.evaluate(() => { const a = DB.apps.find((x) => x.district === "PUT" && x.status === "DRF") || Object.assign({}, DB.apps.find((x) => x.district === "PUT"), { status: "DRF" }); const b2 = Object.assign({}, a, { district: "MAN" }); return [canEdit(a), canEdit(b2)]; });
  rec("MD-05", v[0] === false && v[1] === true, "Can edit records in own districts only", JSON.stringify(v));
  v = await p.evaluate(() => { ui.view = "dashboard"; render(); return document.querySelector("main").textContent; });
  rec("MD-06", /Your districts: Mannar, Vavuniya\./.test(v), "Dashboard: 'Your districts: Mannar, Vavuniya'");

  await asLive(p, "FO", null);
  v = await p.evaluate(() => ({ n: visibleApps().length, all: DB.apps.length, opts: (ui.view = "register", render(), [...document.querySelectorAll('[name="district"] option')].map((o) => o.value).filter(Boolean)) }));
  rec("MD-07", v.n === v.all && v.opts.length === 6, "Field Officer with All districts sees every record and can register in all six", `${v.n}/${v.all}, ${v.opts.length} districts`);
  v = await p.evaluate(() => { ui.view = "dashboard"; render(); return document.querySelector("main").textContent; });
  rec("MD-08", /Your districts: All districts\./.test(v), "Dashboard says All districts");

  await asLive(p, "MIN", ["VAV"]);
  v = await p.evaluate(() => { DB.apps.filter((a) => a.district === "PUT").slice(0, 2).forEach((a) => (a.stv = a.stv || { by: "QA" })); return { seen: [...new Set(visibleApps().map((a) => a.district))], unver: visibleApps().filter((a) => !a.stv).length }; });
  rec("MD-09", v.seen.every((d) => d === "VAV") && v.unver === 0, "Ministry Official limited to Vavuniya sees only verified Vavuniya records", v.seen.join(","));
  await asLive(p, "MIN", null);
  v = await p.evaluate(() => [...new Set(visibleApps().map((a) => a.district))].length);
  rec("MD-10", v > 1, "Ministry Official with All districts sees verified records across districts", v + " districts");
  await asLive(p, "GO", ["MAN", "PUT"]);
  v = await p.evaluate(() => visibleApps().every((a) => ["MAN", "PUT"].includes(a.district) && ["SUB", "USR", "SAP", "SRJ"].includes(a.status)));
  rec("MD-11", v, "Government Official sees submitted records in their districts only");

  // Import check for a Field Officer with two districts
  await asLive(p, "FO", ["VAV", "MAN"]);
  v = await p.evaluate(() => { ui.view = "import"; render(); return document.querySelector("main").textContent; });
  rec("MD-12", /upload only applicants from Vavuniya, Mannar/.test(v), "Upload page names the officer's districts");

  // Users screen (System Administrator)
  await asLive(p, "AD", null);
  await p.evaluate(() => {
    window.__U = [{ user_id: "me", email: "me@qa.invalid", full_name: "QA Admin", roles: ["AD"], role: "AD", districts: null, active: true, created_at: "2026-12-18" },
      { user_id: "u2", email: "fo@qa.invalid", full_name: "QA Field", roles: ["FO", "MIN"], role: "FO", districts: ["MAN", "VAV"], active: true, created_at: "2026-12-18" }];
    USERS = JSON.parse(JSON.stringify(window.__U));
    window.__calls = []; window.userAdmin = async (body) => { window.__calls.push(body); return { email: body.email, password: "Tmp-QA-0000" }; };
    sb = { from: () => ({ update: (v) => ({ eq: async () => { window.__calls.push({ save: v }); return {}; } }), select: () => ({ order: () => new Promise(() => {}) }) }) };
    ui.view = "users"; render();
  });
  await p.waitForTimeout(100);
  v = await p.$$eval("main table tr td:nth-child(4) summary", (s) => s.map((x) => x.textContent.trim()));
  rec("MD-13", v[0] === "All districts" && v[1] === "Mannar, Vavuniya", "Users table shows each person's district access", v.join(" | "));
  v = await p.evaluate(() => [...document.querySelectorAll("main tr")][1].querySelectorAll(".distpick input:disabled").length);
  rec("MD-14", v === 7, "Your own district access is locked (cannot widen it yourself)", v + " locked");
  await p.click("#nuDist summary");
  v = await p.evaluate(() => ({ all: document.querySelector("#nuDist [data-dall]").checked, sum: document.querySelector("#nuDist summary").textContent }));
  rec("MD-15", v.all && v.sum === "All districts", "Add user: district access starts at All districts");
  await p.check('#nuDist [data-d="PUT"]');
  v = await p.evaluate(() => ({ all: document.querySelector("#nuDist [data-dall]").checked, sum: document.querySelector("#nuDist summary").textContent, r: readDists(document.querySelector("#nuDist")) }));
  rec("MD-16", !v.all && v.sum === "Puttalam" && JSON.stringify(v.r) === '["PUT"]', "Single district: ticking one district clears All", v.sum);
  await p.check('#nuDist [data-d="KUR"]');
  v = await p.evaluate(() => readDists(document.querySelector("#nuDist")));
  rec("MD-17", JSON.stringify(v) === '["PUT","KUR"]', "Multiple districts: several can be ticked", v.join(","));
  await p.fill("#nuName", "QA New Person"); await p.fill("#nuEmail", "new@qa.invalid"); await p.check('[data-nr="FO"]'); await p.check('[data-nr="MIN"]');
  await p.click("#nuGo"); await p.waitForTimeout(150);
  v = await p.evaluate(() => window.__calls.pop());
  rec("MD-18", v && JSON.stringify(v.districts) === '["PUT","KUR"]' && v.roles.join() === "FO,MIN", "Create user sends the chosen districts", JSON.stringify(v && v.districts));
  await p.evaluate(() => { closeModal && closeModal(); USERS = JSON.parse(JSON.stringify(window.__U)); ui.view = "users"; render(); }); await p.waitForTimeout(80);
  await p.click("#nuDist summary"); await p.check('#nuDist [data-d="VAV"]'); await p.check("#nuDist [data-dall]");
  v = await p.evaluate(() => ({ ticked: document.querySelectorAll("#nuDist [data-d]:checked").length, r: readDists(document.querySelector("#nuDist")) }));
  rec("MD-19", v.ticked === 0 && v.r === null, "Ticking All districts clears individual districts");
  await p.fill("#nuName", "QA All Person"); await p.fill("#nuEmail", "all@qa.invalid"); await p.check('[data-nr="ST"]'); await p.click("#nuGo"); await p.waitForTimeout(150);
  v = await p.evaluate(() => window.__calls.pop());
  rec("MD-20", v && v.districts === "all", "Create user with All districts sends 'all'", JSON.stringify(v && v.districts));
  await p.evaluate(() => { closeModal && closeModal(); USERS = JSON.parse(JSON.stringify(window.__U)); ui.view = "users"; render(); }); await p.waitForTimeout(80);
  await p.click("#nuDist summary"); await p.uncheck("#nuDist [data-dall]");
  await p.fill("#nuName", "QA None"); await p.fill("#nuEmail", "none@qa.invalid"); await p.check('[data-nr="FO"]'); await p.click("#nuGo"); await p.waitForTimeout(100);
  v = await p.textContent("#nuMsg");
  rec("MD-21", /Choose All districts or at least one district/.test(v), "Nothing ticked: user is not created, clear message", v);
  // edit the other user's access to a single district and save
  const row = p.locator('tr[data-uid="u2"]');
  await row.locator(".distpick summary").click(); await row.locator('[data-d="VAV"]').uncheck();
  await row.locator("[data-usave]").click(); await p.waitForTimeout(150);
  v = await p.evaluate(() => window.__calls.pop());
  rec("MD-22", v && v.save && JSON.stringify(v.save.districts) === '["MAN"]', "Saving a user changes them to a single district", JSON.stringify(v && v.save));
  await p.evaluate(() => { USERS = JSON.parse(JSON.stringify(window.__U)); ui.view = "users"; render(); }); await p.waitForTimeout(80);
  await row.locator(".distpick summary").click(); await row.locator("[data-dall]").check(); await row.locator("[data-usave]").click(); await p.waitForTimeout(150);
  v = await p.evaluate(() => window.__calls.pop());
  rec("MD-23", v && v.save && v.save.districts === null, "Saving with All districts means no district limit", JSON.stringify(v && v.save));
  await p.evaluate(() => { USERS = JSON.parse(JSON.stringify(window.__U)); ui.view = "users"; render(); }); await p.waitForTimeout(80);
  await p.locator('tr[data-uid="me"] [data-usave]').click(); await p.waitForTimeout(150);
  v = await p.evaluate(() => window.__calls.pop());
  rec("MD-24", v && v.save && !("districts" in v.save) && !("roles" in v.save), "Saving your own row never sends roles or districts");
  rec("MD-25", p.errs.length === 0, "No JavaScript errors (district checks)", p.errs.join(" | "));

  // ---------- Change 02 ----------
  p = await newPage();
  await p.selectOption("#roleSel", "FO"); await p.waitForTimeout(80);
  await p.evaluate(() => { ui.view = "register"; render(); });
  let cats = await p.$$eval('[name="category"] option', (o) => o.map((x) => x.value).filter(Boolean));
  const STD = ["Vegetable cultivation", "Fruit cultivation", "Mushroom production", "Protected agriculture", "Plant nursery", "Organic agriculture", "Irrigation technology", "Livestock"];
  rec("VC-01", cats[0] === "Vegetable cultivation" && STD.every((c) => cats.includes(c)) && cats.includes("__other__"), "Registration: Vegetable cultivation is in the Business category list, with all other categories", cats.length - 1 + " categories");
  await p.selectOption("#sCatSel", "Vegetable cultivation"); await p.click("#sCatDel"); await p.waitForTimeout(80);
  t = await p.textContent("#toast");
  cats = await p.$$eval("#sCatSel option", (o) => o.map((x) => x.value));
  rec("VC-02", /always offered/.test(t) && cats.includes("Vegetable cultivation"), "Session setup cannot remove Vegetable cultivation", t);
  await p.evaluate(() => { const S = sess(); S.categories = S.categories.filter((c) => c !== "Vegetable cultivation"); save(); ui.view = "register"; render(); });
  cats = await p.$$eval('[name="category"] option', (o) => o.map((x) => x.value).filter(Boolean));
  rec("VC-03", cats[0] === "Vegetable cultivation", "Even a session list saved earlier without it still offers Vegetable cultivation");
  const ref = await p.evaluate(() => { const a = DB.apps.find((x) => canEdit(x) && x.category !== "Vegetable cultivation"); return a ? (a.id || a.rec) : null; });
  await p.evaluate((r) => { ui.view = "app"; ui.app = r; ui.tab = "overview"; render(); }, ref);
  await p.locator('button:has-text("Edit applicant details")').first().click(); await p.waitForTimeout(120);
  cats = await p.$$eval('#regForm [name="category"] option', (o) => o.map((x) => x.value).filter(Boolean));
  rec("VC-04", cats.includes("Vegetable cultivation"), "Edit applicant details: Vegetable cultivation is in the list", ref);
  await p.selectOption('#regForm [name="category"]', "Vegetable cultivation");
  await p.click('#regForm button[type="submit"]'); await p.waitForTimeout(200);
  const after = await p.evaluate((r) => byId(r).category, ref);
  rec("VC-05", after === "Vegetable cultivation", "An existing record can be changed to Vegetable cultivation and saved", after);
  const vc = await p.evaluate(() => { const a = DB.apps.find((x) => x.category === "Vegetable cultivation" && canEdit(x)); return a ? (a.id || a.rec) : null; });
  await p.evaluate((r) => { ui.view = "app"; ui.app = r; ui.tab = "overview"; render(); }, vc);
  await p.locator('button:has-text("Edit applicant details")').first().click(); await p.waitForTimeout(120);
  const sel = await p.$eval('#regForm [name="category"]', (s) => s.value);
  rec("VC-06", sel === "Vegetable cultivation", "Editing a Vegetable cultivation record shows it selected");
  rec("VC-07", p.errs.length === 0, "No JavaScript errors (category checks)", p.errs.join(" | "));

  await b.close();
  const pass = R.filter((r) => r.ok).length; console.log(`\n${pass}/${R.length}`);
  require("fs").writeFileSync(path.join(__dirname, "district_ui_results.json"), JSON.stringify(R, null, 1));
  process.exit(pass === R.length ? 0 : 1);
})();
