// Location master data and cascading District → DS → GND (capture form)
const {chromium}=require('playwright');const fs=require('fs');
const URL='file://'+require('path').resolve(__dirname,'../../capture-form/SARP_YED_Data_Capture.html'),OUT=__dirname+'/out/';
const res=[];const ok=(n,c,d='')=>res.push([c?'PASS':'FAIL',n,c?'':String(d)]);
(async()=>{const b=await chromium.launch();const ctx=await b.newContext({acceptDownloads:true});const p=await ctx.newPage();
const errs=[];p.on('pageerror',e=>errs.push(e.message));p.on('console',m=>{if(m.type()==='error')errs.push(m.text())});p.on('dialog',d=>d.accept());
const T=async()=>await p.textContent('#toast');const opts=async(n)=>await p.$$eval(`[name=${n}] option`,o=>o.map(x=>x.textContent).filter(Boolean));const vals=async(n)=>await p.$$eval(`[name=${n}] option`,o=>o.map(x=>x.value).filter(Boolean));
await p.goto(URL);await p.fill('#sCapturer','Tester');await p.fill('#sDevice','L1');
const st=await p.textContent('#gnStatus');ok('Built-in master data: 1608 GNDs, Anuradhapura 15 DS / 319, Kurunegala 25 DS / 1035',st.includes('1608 GNDs')&&st.includes('Anuradhapura 15 DS / 319 GND')&&st.includes('Kurunegala 25 DS / 1035 GND'),st);
await p.click('#saveSetup');
ok('District mandatory and empty at start; DS and GND disabled',(await p.inputValue('[name=district]'))===''&&await p.isDisabled('[name=ds]')&&await p.isDisabled('[name=gn]'));
const cnt={Anuradhapura:15,Kurunegala:25,Mannar:3,Matale:5,Puttalam:10,Vavuniya:3};
for(const[d,n]of Object.entries(cnt)){await p.selectOption('[name=district]',d);const o=await opts('ds');ok(`${d}: ${n} DS divisions, no Other`,o.length===n&&!o.some(x=>/Other/.test(x)),o.length);}
await p.selectOption('[name=district]','Vavuniya');ok('GND disabled until DS chosen',await p.isDisabled('[name=gn]'));
await p.selectOption('[name=ds]','Vavuniya South');let g=await opts('gn');ok('Vavuniya South: 14 GNDs, no Other',g.length===14&&!g.some(x=>/Other/.test(x)),g.length);
const v=await vals('gn');ok('GND values are SARP codes',v.every(x=>/^VAU\d+$/.test(x)),v.slice(0,3));
await p.selectOption('[name=gn]',v[0]);const c1=await p.inputValue('[name=sarpCode]');await p.selectOption('[name=gn]',v[1]);const c2=await p.inputValue('[name=sarpCode]');
ok('SARP code fills in and follows the GND',c1===v[0]&&c2===v[1]);ok('SARP code is read-only',await p.$eval('[name=sarpCode]',e=>e.readOnly));
await p.selectOption('[name=ds]','Vavuniya');ok('Changing DS resets GND, number and SARP code',(await p.inputValue('[name=gn]'))===''&&(await p.inputValue('[name=sarpCode]'))===''&&(await p.inputValue('[name=gnNumber]'))==='');
await p.selectOption('[name=gn]',{index:1});await p.selectOption('[name=district]','Mannar');ok('Changing district resets DS, GND and SARP code',(await p.inputValue('[name=ds]'))===''&&(await p.inputValue('[name=sarpCode]'))===''&&await p.isDisabled('[name=gn]'));
await p.selectOption('[name=district]','Kurunegala');await p.selectOption('[name=ds]','Maho');g=await opts('gn');
ok('Same-name GNDs show their SARP code (Kumbukwewa ×3, Konwewa ×2)',g.filter(x=>/^Kumbukwewa \(KUR\d+\)$/.test(x)).length===3&&g.filter(x=>/^Konwewa \(KUR\d+\)$/.test(x)).length===2);
ok('Duplicate rows removed (each GND name once in Polpithigama)',await (async()=>{await p.selectOption('[name=ds]','Polpithigama');const o=await opts('gn');return o.length===new Set(o).size;})());
const fill=async(o)=>{for(const[k,val]of Object.entries(o)){const el=await p.$(`[name="${k}"]`);const t=await el.evaluate(e=>e.tagName+'|'+e.type);if(t.startsWith('SELECT'))await p.selectOption(`[name="${k}"]`,val);else if(t.endsWith('radio'))await p.check(`[name="${k}"][value="${val}"]`);else if(t.endsWith('checkbox')){if(val)await p.check(`[name="${k}"]`);}else await p.fill(`[name="${k}"]`,val);}};
const base={name:'List Person',nic:'200012345678',gender:'Male',lang:'Tamil',mobile:'0771234567',address:'1 Main',business:'Dairy',category:'Livestock',type:'Start-up',consent:'Yes',regLoc:'Vavuniya South',nicSeen:true};
await p.selectOption('[name=district]','Vavuniya');await p.selectOption('[name=ds]','Vavuniya South');await fill(base);await p.click('button[type=submit]');
ok('Save blocked without GND name',(await T()).includes('required')&&await p.$eval('[name=gn]',e=>e.classList.contains('bad')));
await p.selectOption('[name=gn]',v[2]);await p.click('button[type=submit]');let t=await T();ok('Record saves with district, DS, GND and SARP code',t.includes('Saved: L1-001')&&!t.includes('flagged'),t);
const r1=await p.evaluate(()=>DB.records[0]);ok('Stored SARP code and GND name from the master data',r1.sarpCode===v[2]&&r1.gnName&&r1.gnFromList===true,JSON.stringify([r1.sarpCode,r1.gnName]));
// category / education Other still available
await fill({...base,name:'Cat Other',nic:'199720100789',mobile:'0714444444'});await p.selectOption('[name=gn]',{index:1});
await p.selectOption('[name=category]','__other__');ok('Category Other shows text box',await p.isVisible('[name=categoryOther]'));
await p.fill('[name=categoryOther]','Spice processing');await p.selectOption('[name=edu]','__other__');await p.fill('[name=eduOther]','NVQ Level 4 Agriculture');await p.click('button[type=submit]');t=await T();ok('Category and education Other save',t.includes('L1-002'),t);
await p.click('nav button[data-tab=list]');await (await p.$$('[data-edit]'))[0].click();
ok('Edit restores district, DS, GND and SARP code',(await p.inputValue('[name=district]'))==='Vavuniya'&&(await p.inputValue('[name=gn]'))===v[2]&&(await p.inputValue('[name=sarpCode]'))===v[2]);
await p.click('#cancelEdit');
// earlier records without SARP code: resolved by name, or flagged
await p.evaluate(()=>{const recs=[{id:'old1',ref:'L1-090',district:'Vavuniya',ds:'Vavuniya South',gnName:'Asikulam',gnNo:'',name:'Old One',nic:'199012345678',dob:'1990-05-04',status:'Complete',flags:[],capturedAt:'2026-11-18T09:00:00Z',updatedAt:'2026-11-18T09:00:00Z',mobile:'0770000001',resEx:[],resRq:[]},{id:'old2',ref:'L1-091',district:'Vavuniya',ds:'Vavuniya South',gnName:'Typed Village',gnNo:'',name:'Old Two',nic:'199112345678',dob:'1991-05-04',status:'Complete',flags:[],capturedAt:'2026-11-18T09:00:00Z',updatedAt:'2026-11-18T09:00:00Z',mobile:'0770000002',resEx:[],resRq:[]}];localStorage.setItem('sarp-yed-capture-v1',JSON.stringify({records:recs,seq:91}));});
await p.reload();const mig=await p.evaluate(()=>DB.records.map(r=>[r.sarpCode||'',r.status,(r.flags||[]).join()]));
ok('Earlier records: matching GND gets its SARP code; unknown GND flagged to choose again',mig[0][0]==='VAU01'&&mig[1][0]===''&&mig[1][1]==='Check'&&/master data/.test(mig[1][2]),JSON.stringify(mig));
// load a master data file (subset with GND numbers)
await p.click('nav button[data-tab=setup]');await p.setInputFiles('#gnFile',OUT+'gn_list.xlsx');await p.waitForTimeout(500);t=await T();ok('Master data file loads (District, DS Division, GND Name, GND Number, SARP Code)',t.includes('Loaded 6 GNDs'),t);
await p.setInputFiles('#gnFile',OUT+'gn_list.csv');await p.waitForTimeout(300);ok('CSV master data loads (quoted comma)',(await T()).includes('Loaded 1'),await T());
await p.setInputFiles('#gnFile',OUT+'gn_old_layout.xlsx');await p.waitForTimeout(300);ok('File without a SARP Code column is refused',(await T()).includes('SARP Code'),await T());
await p.setInputFiles('#gnFile',OUT+'gn_list.xlsx');await p.waitForTimeout(400);
await p.click('nav button[data-tab=form]');await p.selectOption('[name=district]','Vavuniya');await p.selectOption('[name=ds]','Vavuniya South');ok('Loaded list drives the dropdown',(await opts('gn')).join('|')==='Nedunkulam|Poovarasankulam');
await p.click('nav button[data-tab=setup]');await p.click('#gnClear');await p.click('#mYes');ok('Back to built-in master data',(await p.textContent('#gnStatus')).includes('built in'));
const [d]=await Promise.all([p.waitForEvent('download'),p.click('#gnTemplate')]);await d.saveAs(OUT+'master_dl.xlsx');
const head=await p.evaluate(async(b64)=>{const s=atob(b64),u=new Uint8Array(s.length);for(let i=0;i<s.length;i++)u[i]=s.charCodeAt(i);const sh=(await readXlsx(u.buffer))[0];return [sh.rows[0].join('|'),sh.rows.length-1];},fs.readFileSync(OUT+'master_dl.xlsx').toString('base64'));
ok('Download master data gives the 5-column layout with all 1608 GNDs',head[0]==='District|DS Division|GND Name|GND Number|SARP Code'&&head[1]===1608,head);
ok('No JavaScript errors',errs.length===0,errs.join(';'));
res.forEach(r=>console.log(r.join(' | ')));console.log(res.filter(r=>r[0]=='PASS').length+'/'+res.length);await b.close();})();
