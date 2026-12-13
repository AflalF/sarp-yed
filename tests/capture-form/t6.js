// GND number (optional, filled from the master data when known) and SARP code
const {chromium}=require('playwright');const fs=require('fs');const OUT=__dirname+'/out/';const res=[];const ok=(n,c,d='')=>res.push([c?'PASS':'FAIL',n,c?'':String(d)]);
(async()=>{const b=await chromium.launch();const ctx=await b.newContext({acceptDownloads:true});const p=await ctx.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));p.on('dialog',d=>d.accept());const T=()=>p.textContent('#toast');
await p.goto('file://'+require('path').resolve(__dirname,'../../capture-form/SARP_YED_Data_Capture.html'));await p.fill('#sCapturer','T');await p.fill('#sDevice','L1');await p.selectOption('#sDist','Vavuniya');await p.selectOption('#sDS','Vavuniya South');await p.click('#saveSetup');
ok('GND number box hidden until a GND is chosen',await p.isHidden('#gnNumWrap'));
await p.selectOption('[name=gn]',{index:2});ok('GND number box appears; empty and editable when the master data has no number',await p.isVisible('[name=gnNumber]')&&await p.inputValue('[name=gnNumber]')===''&&!(await p.$eval('[name=gnNumber]',e=>e.readOnly)));
const code=await p.inputValue('[name=gn]');
const base=async(n,nic,mob)=>{await p.fill('[name=name]',n);await p.fill('[name=nic]',nic);await p.selectOption('[name=gender]','Male');await p.selectOption('[name=lang]','Tamil');await p.fill('[name=mobile]',mob);await p.fill('[name=address]','1 Rd');await p.fill('[name=business]','Biz');await p.selectOption('[name=category]','Livestock');await p.selectOption('[name=type]','Start-up');await p.check('[name=consent][value=Yes]');await p.check('[name=nicSeen]');};
await base('GN Num One','200012345678','0771111111');await p.fill('[name=gnNumber]','214 #');await p.click('button[type=submit]');
ok('Invalid GND number refused',(await p.textContent('[data-err=gnNumber]')).includes('Letters'));
await p.fill('[name=gnNumber]','214/B');await p.click('button[type=submit]');let t=await T();ok('Typed GND number saves',t.includes('L1-001'),t);
ok('GND number and SARP code cleared for the next applicant (DS kept)',await p.inputValue('[name=gnNumber]')===''&&await p.inputValue('[name=sarpCode]')===''&&await p.isHidden('#gnNumWrap'));
await p.selectOption('[name=gn]',{index:3});await base('GN Num Two','199935012345','0762222222');await p.click('button[type=submit]');t=await T();ok('GND number stays optional',t.includes('L1-002'),t);
await p.click('nav button[data-tab=list]');await (await p.$$('[data-edit]'))[0].click();ok('Edit restores GND, typed number and SARP code',(await p.inputValue('[name=gn]'))===code&&await p.inputValue('[name=gnNumber]')==='214/B'&&await p.inputValue('[name=sarpCode]')===code);
await p.click('#cancelEdit');
// master data with GND numbers: number fills in, read-only
await p.click('nav button[data-tab=setup]');await p.setInputFiles('#gnFile',OUT+'gn_list.xlsx');await p.waitForTimeout(500);await p.click('nav button[data-tab=form]');
await p.selectOption('[name=district]','Vavuniya');await p.selectOption('[name=ds]','Vavuniya South');await p.selectOption('[name=gn]','VAU01');
ok('GND number from the master data fills in, read-only',await p.inputValue('[name=gnNumber]')==='214'&&await p.$eval('[name=gnNumber]',e=>e.readOnly)&&(await p.textContent('#gnNoHint')).includes('master data'));
await p.selectOption('[name=gn]','VAU02');ok('Changing the GND refreshes number and SARP code',await p.inputValue('[name=gnNumber]')==='215'&&await p.inputValue('[name=sarpCode]')==='VAU02');
await p.selectOption('[name=district]','Mannar');await p.selectOption('[name=ds]','Madhu');await p.selectOption('[name=gn]',{label:'Periyapandivirichchan'});ok('GND without a number on the master data stays editable',!(await p.$eval('[name=gnNumber]',e=>e.readOnly)));
await p.click('nav button[data-tab=export]');const [d]=await Promise.all([p.waitForEvent('download'),p.click('#expXlsx')]);await d.saveAs(OUT+'t6.xlsx');
const h=await p.evaluate(async(b64)=>{const s=atob(b64),u=new Uint8Array(s.length);for(let i=0;i<s.length;i++)u[i]=s.charCodeAt(i);const sh=(await readXlsx(u.buffer))[0];return [sh.rows[0],sh.rows[1]];},fs.readFileSync(OUT+'t6.xlsx').toString('base64'));
const ix=h[0].indexOf('SARP code');ok('Excel has GND number and SARP code columns',ix>0&&h[0].includes('GND number')&&h[1][ix]===code,h[0].slice(0,9).join('|'));
ok('No JavaScript errors',errs.length===0,errs.join(';'));res.forEach(r=>console.log(r.join(' | ')));console.log(res.filter(r=>r[0]=='PASS').length+'/'+res.length);await b.close();})();
