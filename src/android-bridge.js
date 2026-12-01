import {receiptBitmap,fastReceipt} from './android-receipt.js';
import {raw} from './android-raw.js';
const n=globalThis.AndroidPOS;
if(n){
 document.documentElement.dataset.android="yes";
 const check=r=>{if(typeof r==='string'&&r.startsWith('ERROR:'))throw Error(r.slice(7));return r};
 // Cache small settings for this WebView session; SQLite remains authoritative for writes.
 const cache=new Map();
 const remember=(k,v)=>{if(v===null||v.length<=65536)cache.set(k,v);else cache.delete(k);return v};
 const get=k=>cache.has(k)?cache.get(k):remember(k,n.get(k));
 const put=(k,v)=>{v=String(v);check(n.put(k,v));remember(k,v)};
 const read=(k,f)=>JSON.parse(get(k)||JSON.stringify(f));
 const requests=new Map();
 window.androidDeveloperResult=(id,result)=>{const pending=requests.get(id);if(!pending)return;requests.delete(id);clearTimeout(pending.timer);pending.resolve(result)};
 const verify=password=>new Promise((resolve,reject)=>{const id=crypto.randomUUID();const timer=setTimeout(()=>{requests.delete(id);reject(Error('Developer verification timed out'))},120000);requests.set(id,{resolve,timer});try{n.verifyDeveloperAsync(id,password)}catch(e){clearTimeout(timer);requests.delete(id);reject(e)}});
 let backupTimer;const backup=()=>n.requestLocalBackup();
 const schedule=()=>{clearTimeout(backupTimer);backupTimer=setTimeout(()=>{try{backup()}catch(e){console.error(e)}},1200)};
 let token='',until=0;
 const valid=t=>{if(!token||t!==token||Date.now()>until)throw Error('Developer verification required')};
 const info=()=>({configured:true,folder:'Private app storage',interval:'daily',cloud:false,lastCloud:'',lastError:''});
 window.royalLocal={getItem:get,setItem(k,v){put(k,v);schedule()},initialBackup:backup,async manage(action,email,t){valid(t);if(action==='export')return check(n.backup());if(action==='restore'){n.restore();return 'Choose an Android POS backup JSON file.'}if(action==='info')return {database:'Android SQLite',backup:'Private app storage',cloud:'Unavailable'};if(action==='folder')return 'Use Backup database to choose an external location.';throw Error('Unsupported operation')}};
 window.posDeveloper=async(action,arg={})=>{if(action==='status')return info();if(action==='verify'){check(await verify(String(arg.password||'')));token=crypto.randomUUID();until=Date.now()+600000;return token}valid(arg.token);if(action==='lock'){token='';return true}if(action==='info'||action==='save')return info();throw Error('Cloud backup / folder selection is not available on Android')};
 const settings=t=>{const s=read('royal-android-printer-'+t,{mode:'lan',paper:'80mm',host:'',port:9100,cut:false,language:'en',rawStyle:'raster',autoBill:false,autoKot:false});return t==='billing'?{...s,rawStyle:s.receiptLayout===3?s.rawStyle:s.rawStyle==='text'?'text':'hybrid'}:s.receiptLayout===2||s.receiptLayout===3?s:{...s,rawStyle:'raster'};};
 const jobsKey='royal-android-print-jobs';let jobs=read(jobsKey,[]);for(const j of jobs)if(j.state==='pending'){j.state='uncertain';j.error='App closed during print; check printer before retry'};
 const saveJobs=()=>put(jobsKey,JSON.stringify(jobs));saveJobs();
 const b64=bytes=>{let s='';for(let i=0;i<bytes.length;i+=8192)s+=String.fromCharCode(...bytes.subarray(i,i+8192));return btoa(s)};
 let printTail=Promise.resolve();
 function send(j){const task=printTail.then(()=>sendOne(j));printTail=task.catch(()=>{});return task}
 async function sendOne(j){const s=settings(j.target);j.state='pending';j.error='';saveJobs();try{const data=b64(j.kind==='receipt'&&s.rawStyle!=='text'?await (s.rawStyle==='hybrid'?fastReceipt(j.order,s):receiptBitmap(j.order,s)):raw(j,s.paper,s.cut));if(s.mode==='bluetooth'){check(n.bluetoothPrint(s.name,data))}else{if(!s.host)throw Error('Configure LAN printer IP first');check(n.lan(s.host,Number(s.port),data));}j.state='sent'}catch(e){j.state='uncertain';j.error=e.message}saveJobs();return {...j}}
 window.posPrinter={async list(){return JSON.parse(n.bluetoothList())},scan(){n.bluetoothScan()},async connect(name){return check(n.bluetoothConnect(name))},async get(t){return settings(t)},async save(s,t){if(s.mode==='bluetooth'){if(!/^([0-9A-F]{2}:){5}[0-9A-F]{2}$/i.test(s.name))throw Error('Select a Bluetooth printer');await this.connect(s.name)}else if(!/^\d{1,3}(\.\d{1,3}){3}$/.test(s.host)||s.host.split('.').some(x=>Number(x)>255)||!Number.isInteger(s.port)||s.port<1||s.port>65535)throw Error('Valid LAN IPv4 and port required');put('royal-android-printer-'+t,JSON.stringify({...s,mode:s.mode==='bluetooth'?'bluetooth':'lan',rawStyle:s.rawStyle==='text'?'text':t==='billing'&&s.rawStyle==='hybrid'?'hybrid':'raster',language:'en',logo:s.logo||'',receiptLayout:3}));return settings(t)},async jobs(){return jobs.map(j=>({...j}))},async queue(j){const old=jobs.find(x=>x.id===j.id);if(old)return {...old};const entry={...j,target:j.kind==='kot'?'kitchen':j.target||'billing',state:'pending'};jobs.unshift(entry);return send(entry)},async retry(id){const j=jobs.find(x=>x.id===id);if(!j||!['uncertain','canceled'].includes(j.state))throw Error('Job not eligible for retry');return send(j)},async cancel(id){const j=jobs.find(x=>x.id===id);if(j?.state==='pending'){j.state='canceled';saveJobs()}}};
 // Snapshot the print DOM synchronously before the original report removes its temporary element.
 let icon='';fetch('./icon.png').then(r=>r.blob()).then(b=>{const fr=new FileReader();fr.onload=()=>{icon=fr.result};fr.readAsDataURL(b)}).catch(()=>{});
 window.print=()=>{const clone=document.documentElement.cloneNode(true);clone.querySelectorAll('script,link[rel=stylesheet]').forEach(x=>x.remove());for(const img of clone.querySelectorAll('img'))if((img.getAttribute('src')||'').endsWith('icon.png')&&icon)img.src=icon;let css='';for(const sheet of document.styleSheets){try{css+=Array.from(sheet.cssRules,r=>r.cssText).join('\n')}catch{}}const style=document.createElement('style');style.textContent=css;clone.querySelector('head').append(style);n.print('<!doctype html>'+clone.outerHTML,'Aurevix POS Report')};
 window.androidExport=async(blob,name)=>check(n.export(name,b64(new Uint8Array(await blob.arrayBuffer()))));
}
