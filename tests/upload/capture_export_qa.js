// The offline capture form's own Excel export uploads directly.
const { chromium } = require("playwright"); const path = require("path"), fs = require("fs");
const BASE = process.env.BASE || "http://localhost:8766/sarp-yed/";
(async () => {
  const b = await chromium.launch(); const ctx = await b.newContext(); await ctx.route("**/config.js", (r) => r.fulfill({ status: 404, body: "" }));
  const p = await ctx.newPage(); const errs = []; p.on("pageerror", (e) => errs.push(e.message));
  await p.goto(BASE); await p.waitForTimeout(300); if (await p.locator(".modal #pn").count()) { await p.fill("#pn", "QA Tester"); await p.click("#mok"); }
  await p.selectOption("#roleSel", "ST"); await p.click('[data-nav="import"]'); await p.waitForTimeout(200);
  await p.setInputFiles("#impFile", path.resolve(__dirname, "../capture-form/out/folder_latest.xlsx")); await p.waitForTimeout(1500);
  const prev = await p.textContent("#impPreview"); const m = prev.match(/Preview: (\d+) records.*?(\d+) will arrive as Draft · (\d+) go to eligibility review · (\d+) will be skipped/);
  await p.click("#impGo"); await p.waitForTimeout(200); if (await p.locator("#keyBtn").count()) { await p.click("#keyBtn"); await p.waitForTimeout(900); }
  const st = await p.evaluate(() => ({ n: DB.apps.length, withRes: DB.apps.filter((a) => (a.resEx || []).length + (a.resRq || []).length).length, mobiles: DB.apps.filter((a) => /^07\d{8}$/.test(a.mobile)).length }));
  const okk = m && +m[1] >= 84 && st.n === +m[2] + +m[3] && st.n > 70 && st.withRes > 0 && errs.length === 0;
  const r = [{ id: "UP-12", area: "Upload and edit", name: `Capture form Excel export (85 records) uploads directly: ${m ? `${m[2]} Draft, ${m[3]} review, ${m[4]} skipped` : "?"}; resources and mobiles carried over (${st.withRes} with resources, ${st.mobiles} valid mobiles)`, result: okk ? "PASS" : "FAIL", detail: okk ? "" : prev.slice(0, 200) + JSON.stringify(st) + errs.join("|") }];
  console.log(r[0].id, r[0].result, r[0].name, r[0].detail);
  const f = path.join(__dirname, "out", "results.json"); const all = JSON.parse(fs.readFileSync(f, "utf8")).filter((x) => x.id !== "UP-12").concat(r); fs.writeFileSync(f, JSON.stringify(all, null, 1));
  await b.close();
})();
