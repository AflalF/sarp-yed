// SOP-01 application-stage changes in the offline capture form
const {chromium}=require('playwright');const fs=require('fs');const path=require('path');
const URL='file://'+path.resolve(__dirname,'../../capture-form/SARP_YED_Data_Capture.html'),OUT=__dirname+'/out/';
const res=[];const ok=(n,c,d='')=>res.push([c?'PASS':'FAIL',n,c?'':String(d)]);
(async()=>{const b=await chromium.launch();const ctx=await b.newContext({acceptDownloads:true});const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));p.on('dialog',d=>d.accept());
const T=()=>p.textContent('#toast');
await p.goto(URL);await p.fill('#sCapturer','T8');await p.fill('#sDevice','L8');await p.selectOption('#sDist','Vavuniya');await p.selectOption('#sDS','Vavuniya South');await p.click('#saveSetup');
ok('Consultancy consent question removed',(await p.locator('[name=consultConsent]').count())===0&&!/Indo-Lanka consultancy/.test(await p.textContent('#f')));
ok('Registration date defaults to today; location defaults to the session DS',(await p.inputValue('[name=regDate]'))===new Date().toLocaleDateString('en-CA')&&(await p.inputValue('[name=regLoc]'))==='Vavuniya South',await p.inputValue('[name=regLoc]'));
const locs=await p.$$eval('[name=regLoc] optgroup',g=>g.map(x=>x.label));ok('Registration location lists DS divisions grouped by the 6 districts',locs.length===6,locs);
const fill=async()=>{await p.selectOption('[name=gn]',{index:1});await p.fill('[name=name]','Item Test');await p.fill('[name=nic]','200012345678');await p.selectOption('[name=gender]','Male');await p.selectOption('[name=lang]','Tamil');await p.fill('[name=mobile]','0771234567');await p.fill('[name=address]','1 Rd');await p.fill('[name=business]','Biz');await p.selectOption('[name=category]','Livestock');await p.selectOption('[name=type]','Start-up');await p.check('[name=consent][value=Yes]');await p.check('[name=nicSeen]');};
await fill();
const n=await p.$$eval('#resItems option',o=>o.length);ok('Searchable predefined resource item list (with Other (specify))',n>50&&await p.$eval('#resItems option:last-child',o=>o.value)==='Other (specify)',n);
await p.click('[data-addrow=ex]');const it=p.locator('#resEx tr:nth-child(1) [data-k=item]');await it.fill('Water pump');
ok('Choosing an item fills its default unit',(await p.inputValue('#resEx tr:nth-child(1) [data-k=unit]'))==='Nos');
await p.click('[data-addrow=ex]');await p.fill('#resEx tr:nth-child(2) [data-k=item]','Bicycle');await p.click('button[type=submit]');
ok('Item typed outside the list is refused',(await p.textContent('#resExErr')).includes('not on the item list'),await p.textContent('#resExErr'));
await p.fill('#resEx tr:nth-child(2) [data-k=item]','Other (specify)');ok('Other (specify) shows a box to type the item',await p.isVisible('#resEx tr:nth-child(2) [data-ko]'));
await p.click('button[type=submit]');ok('Other (specify) without text is refused',(await p.textContent('#resExErr')).includes('row 2'));
await p.fill('#resEx tr:nth-child(2) [data-ko]','Bicycle');
await p.fill('[name=regDate]','2031-01-01');await p.click('button[type=submit]');ok('Future registration date refused',(await p.textContent('[data-err=regDate]')).includes('future'));
await p.fill('[name=regDate]','2026-11-18');await p.selectOption('[name=regLoc]','Vengalacheddikulam');await p.click('button[type=submit]');
ok('Record saves with registration date, location and resource items',(await T()).includes('Saved: L8-001'),await T());
const rec=await p.evaluate(()=>DB.records[0]);ok('Stored values: regDate, regLoc, items',rec.regDate==='2026-11-18'&&rec.regLoc==='Vengalacheddikulam'&&rec.resEx[0].item==='Water pump'&&rec.resEx[1].item==='Other: Bicycle'&&!('consultConsent' in rec),JSON.stringify([rec.regDate,rec.regLoc,rec.resEx]));
ok('Registration date and location kept for the next applicant',(await p.inputValue('[name=regDate]'))==='2026-11-18'&&(await p.inputValue('[name=regLoc]'))==='Vengalacheddikulam');
// edit restores Other item
await p.click('nav button[data-tab=list]');await p.click('[data-edit]');ok('Edit restores Other (specify) item',(await p.inputValue('#resEx tr:nth-child(2) [data-k=item]'))==='Other (specify)'&&(await p.inputValue('#resEx tr:nth-child(2) [data-ko]'))==='Bicycle');
await p.click('#cancelEdit');
// GN number from an official list is shown read-only
await p.click('nav button[data-tab=setup]');await p.setInputFiles('#gnFile',OUT+'gn_list.xlsx');await p.waitForTimeout(500);await p.click('nav button[data-tab=form]');
await p.selectOption('[name=district]','Vavuniya');await p.selectOption('[name=ds]','Vavuniya South');await p.selectOption('[name=gn]','214|Nedunkulam');
ok('GN name selection shows its official number read-only',(await p.inputValue('[name=gnNumber]'))==='214'&&await p.$eval('[name=gnNumber]',e=>e.readOnly)&&(await p.textContent('#gnNoHint')).includes('Official'));
await p.selectOption('[name=district]','Mannar');await p.selectOption('[name=ds]','Madhu');await p.selectOption('[name=gn]','|Periyapandivirichchan');
ok('GN without an official number stays editable',!(await p.$eval('[name=gnNumber]',e=>e.readOnly)));
// Excel columns
await p.click('nav button[data-tab=export]');const [d]=await Promise.all([p.waitForEvent('download'),p.click('#expXlsx')]);await d.saveAs(OUT+'t8.xlsx');
const head=await p.evaluate(async(b64)=>{const s=atob(b64),u=new Uint8Array(s.length);for(let i=0;i<s.length;i++)u[i]=s.charCodeAt(i);return (await readXlsx(u.buffer))[0].rows[0];},fs.readFileSync(OUT+'t8.xlsx').toString('base64'));
ok('Excel has Registration date and location; no consultancy column',head[1]==='Registration date'&&head[2]==='Registration location (DS division)'&&!head.some(h=>/consultancy/i.test(h)),head.slice(0,4).join('|'));
const [pop]=await Promise.all([p.waitForEvent('popup'),p.click('#printBlank')]);await pop.waitForLoadState();const pt=await pop.textContent('body');
ok('Paper form: registration date/location added, consultancy removed, item list note',/Registration date \*/.test(pt)&&/Registration location/.test(pt)&&!/consultancy/i.test(pt)&&/item list/.test(pt));
ok('No JavaScript errors',errs.length===0,errs.join(';'));
fs.writeFileSync(OUT+'results8.json',JSON.stringify(res,null,1));res.forEach(r=>console.log(r.join(' | ')));console.log(res.filter(r=>r[0]=='PASS').length+'/'+res.length);await b.close();})();
