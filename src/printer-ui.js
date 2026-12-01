import {localStore} from './local-store.js';
import {prepareReceiptLogo} from './receipt-logo.js';
import {receiptJob} from './receipt-job.js';
import {kitchenOrder} from './kitchen.js';

const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));

export function kotBoardEnabled(store=localStore){return store?.getItem('royal-kot-board')!=='off'}
export function saveKotBoard(enabled,store=localStore){store.setItem('royal-kot-board',enabled?'on':'off')}
export function kitchenPrintingEnabled(store=localStore){return store?.getItem('royal-kitchen-print-enabled')==='on'}
export function saveKitchenPrintingEnabled(enabled,store=localStore){store?.setItem('royal-kitchen-print-enabled',enabled?'on':'off')}

export function printerOptions(names,selected=''){
 const found=names.some(n=>n.name===selected);
 return `<option value="" ${!selected?'selected':''}>Select installed printer</option>${selected&&!found?`<option value="${esc(selected)}" selected disabled>${esc(selected)} (not available)</option>`:''}${names.map(n=>`<option value="${esc(n.name)}" ${n.name===selected?'selected':''}>${esc(n.displayName||n.name)}${n.isDefault?' (Default)':''}</option>`).join('')}`
}

function routingPanel(){
 return `<section class="printer-business-card kot-routing-card"><div class="printer-section-title"><div><h2>Kitchen routing</h2><p>Control whether this terminal shows live KOT tickets and sends kitchen print jobs.</p></div><span class="status-chip ${kotBoardEnabled()?'done':'canceled'}">${kotBoardEnabled()?'Board enabled':'Board disabled'}</span></div><form id="kotBoardSettings" class="printer-settings-form compact-printer-form"><label class="toggle-card span-2"><span><b>Enable KOT Board on this terminal</b><small>Only kitchen items appear on the board. Existing orders keep their current routing.</small></span><input type="checkbox" name="kotBoard" ${kotBoardEnabled()?'checked':''}></label><div class="printer-actions span-2"><button class="blue">Save board setting</button><button type="button" data-act="enableMadeKitchen">Enable Kitchen Item for all Made to Order products</button></div></form></section>`
}

export function queueRows(jobs=[]){
 if(!jobs.length)return '<tr><td colspan="4">No queued print jobs.</td></tr>';
 return jobs.map(j=>`<tr><td>${esc(j.id)}</td><td><span class="status-chip ${j.state==='sent'?'done':j.state==='uncertain'?'canceled':''}">${esc(j.state)}</span></td><td>${esc(j.error||'—')}</td><td>${['uncertain','canceled'].includes(j.state)?`<button data-act="printerRetry:${esc(j.id)}">Retry</button>`:j.state==='pending'?`<button data-act="printerCancel:${esc(j.id)}">Cancel</button>`:'—'}</td></tr>`).join('')
}

export async function printerPanel(target='billing'){
 const p=window.posPrinter;
 const hero=`<section class="printer-card printer-hero"><div><small>DEVICE PRINT SETTINGS</small><h2>Professional printer setup</h2><p>Choose separate printers for customer bills and KOT tickets, control automatic printing, and manage the retry queue.</p></div><div class="printer-target-switch"><button class="${target==='billing'?'blue':''}" data-act="printerConfig:billing">Billing printer</button><button class="${target==='kitchen'?'blue':''}" data-act="printerConfig:kitchen">Kitchen printer</button></div></section>`;
 if(!p)return routingPanel()+hero+'<section class="printer-card"><h3>Desktop printer support unavailable</h3><p>Automatic bill and kitchen printing requires the Windows desktop application.</p></section>';
 const s=await p.get(target)||{mode:'driver',paper:'80mm',name:'',host:'192.168.1.100',port:9100,cut:true,language:'en'};
 if(target==='kitchen'&&typeof s.autoKot==='boolean')saveKitchenPrintingEnabled(s.autoKot);
 const names=await p.list(),jobs=await p.jobs();
 const title=target==='kitchen'?'Kitchen printer':'Billing printer';
 const autoEnabled=target==='kitchen'?!!s.autoKot:!!s.autoBill;
 const autoLabel=target==='kitchen'?'Automatic KOT printing':'Automatic customer bill printing';
 const statusValue=s.mode==='lan'?(s.host?`${s.host}:${s.port}`:'LAN printer'):s.name||'Not selected';
 return `${routingPanel()}${hero}<section class="printer-card printer-card-elevated"><div class="printer-section-title"><div><h2>${title}</h2><p>Current destination: ${esc(statusValue)} · ${esc(String(s.paper||'80mm').toUpperCase())}</p></div><span class="status-chip ${autoEnabled?'done':'canceled'}">${autoEnabled?'Enabled':'Disabled'}</span></div><div class="printer-status-strip"><article><small>Printer mode</small><strong>${esc(String(s.mode||'driver').toUpperCase())}</strong></article><article><small>Selected printer</small><strong>${esc(s.name||'Not selected')}</strong></article><article><small>${autoLabel}</small><strong>${autoEnabled?'ON':'OFF'}</strong></article></div><form id="printerSettings" class="printer-settings-form"><input type="hidden" name="target" value="${target}"><label ${window.AndroidPOS?'hidden':''}>Language<select name="language"><option value="en" ${s.language!=='si'?'selected':''}>English</option><option value="si" ${s.language==='si'?'selected':''}>සිංහල</option></select></label><label>Mode<select name="mode">${(window.AndroidPOS?['bluetooth','lan']:['driver','usb','lan']).map(x=>`<option value="${x}" ${x===s.mode?'selected':''}>${x}</option>`).join('')}</select></label><label>Paper<select name="paper">${(window.AndroidPOS?['58mm','80mm']:['58mm','80mm','A4']).map(x=>`<option value="${x}" ${x===s.paper?'selected':''}>${x}</option>`).join('')}</select></label><label data-printer-local ${s.mode==='lan'?'hidden':''}>${window.AndroidPOS?'Available Bluetooth devices / printers':'Available Windows printers'}<select name="name">${printerOptions(names,s.name)}</select></label><label data-printer-lan ${s.mode!=='lan'?'hidden':''} class="span-2">LAN IPv4<input name="host" value="${esc(s.host)}" placeholder="192.168.1.100"></label><label data-printer-lan ${s.mode!=='lan'?'hidden':''}>Port<input name="port" type="number" value="${esc(s.port)}"></label><label class="span-2">Ticket rendering<select name="rawStyle">${window.AndroidPOS&&target==='billing'?`<option value="hybrid" ${s.rawStyle==='hybrid'?'selected':''}>Fast receipt (native text + logo)</option>`:''}<option value="raster" ${s.rawStyle!=='text'&&s.rawStyle!=='hybrid'?'selected':''}>Professional raster (logo, bold number, aligned totals)</option><option value="text" ${s.rawStyle==='text'?'selected':''}>Compatibility text (English, no logo)</option></select><small>Fast receipt uses native printer fonts and a small logo; unsupported characters use full raster. Professional mode prints the designed ticket as an ESC/POS bitmap. Sinhala always uses raster. Driver mode ignores this option.</small></label><label class="toggle-card"><span><b>Auto cut</b><small>Use the printer cutter after printing when supported.</small></span><input type="checkbox" name="cut" ${s.cut?'checked':''}></label>${target==='kitchen'?`<label class="toggle-card span-2 highlight-kot"><span><b>Enable automatic KOT printing</b><small>When enabled, Place Order / Add Items sends KOT tickets to the selected kitchen printer and unlocks detailed live KOT board view.</small></span><input type="checkbox" name="autoKot" ${s.autoKot?'checked':''}></label>`:`<label class="toggle-card span-2 highlight-bill"><span><b>Enable automatic bill printing</b><small>Automatically print the customer bill after successful payment for both Pay & Close and Pay Only.</small></span><input type="checkbox" name="autoBill" ${s.autoBill?'checked':''}></label>`}<label class="span-2">Receipt logo (Fast receipt / Professional raster / driver, PNG/JPEG/WebP, max 10 MB (auto resized))<input type="file" name="logo" accept="image/png,image/jpeg,image/webp,.png,.jpg,.jpeg,.webp"></label><label class="toggle-card span-2"><span><b>Remove existing logo</b><small>Clears the currently saved logo from future prints.</small></span><input type="checkbox" name="removeLogo"></label><div class="printer-hint span-2">${window.AndroidPOS?'Android Bluetooth Classic / LAN ESC/POS. Fast receipt uses native text and a small logo. Professional raster preserves the original layout; compatibility text omits the logo. Scan, select, then Save device settings to connect. Pair if Android prompts. For PDF use the report print action.':'Choose an installed Windows printer for Driver / USB mode. LAN mode uses the IP address and port above.'} Saved settings apply to future print jobs; retrying failed jobs will use the latest saved printer configuration.</div><div class="printer-actions span-2"><button class="blue">${window.AndroidPOS?'Connect / Save device settings':'Save device settings'}</button>${window.AndroidPOS?`<button type="button" data-printer-local ${s.mode==='lan'?'hidden':''} id="scanBluetooth">Scan Bluetooth devices</button><small id="btScanStatus" class="span-2"></small>`:''}<button data-printer-local ${s.mode==='lan'?'hidden':''} type="button" data-act="printerConfig:${target}">Refresh available printers</button><button type="button" data-act="printerTest:${target}">Test printer</button><button type="button" data-act="printerDrawer">Open cash drawer</button></div></form></section><section class="printer-card printer-queue"><div class="printer-section-title"><div><h3>Persistent print queue</h3><p>Live queue refresh every 2 seconds. Sending times out after 30 seconds. For M58-L ESC/POS printers try USB mode, 58mm, auto cut off. Sent means spooler handoff, not physical output.</p></div><button data-act="printerConfig:${target}">Refresh queue</button></div><div class="management-table"><table><tr><th>Job</th><th>Status</th><th>Detail</th><th>Action</th></tr><tbody id="livePrintRows">${queueRows(jobs)}</tbody></table></div></section>`;
}

export async function savePrinter(form){
 const p=window.posPrinter,f=new FormData(form),target=f.get('target'),old=await p.get(target),file=f.get('logo');
 let logo=f.has('removeLogo')?'':old?.logo||'';
 if(file?.size){
  logo=await prepareReceiptLogo(file);
 }
 if(f.get('mode')!=='lan'){
  const names=await p.list();
  if(!names.some(n=>n.name===f.get('name')))throw Error('Select an available installed printer before saving');
 }
 const payload={mode:f.get('mode'),paper:f.get('paper'),name:f.get('name'),host:f.get('host'),port:Number(f.get('port')),cut:f.has('cut'),autoKot:f.has('autoKot'),autoBill:f.has('autoBill'),rawStyle:f.get('rawStyle'),logo,language:f.get('language')};
 const saved=await p.save(payload,target);
 if(target==='kitchen')saveKitchenPrintingEnabled(!!payload.autoKot);
 return saved;
}

export async function autoKot(order,jobId=order?.id){
 order=kitchenOrder(order);
 if(!window.posPrinter||!order?.items.length)return;
 const s=await window.posPrinter.get('kitchen');
 saveKitchenPrintingEnabled(!!s?.autoKot);
 if(s?.autoKot){
  const result=await window.posPrinter.queue({id:'kot-'+jobId,kind:'kot',target:'kitchen',order});
  if(result?.state==='uncertain')throw Error(result.error||'Check kitchen printer queue');
  return result;
 }
}

export async function autoReceipt(order,parts,printer=globalThis.window?.posPrinter){
 if(!printer)return;
 const settings=await printer.get('billing');
 if(!settings?.autoBill)return;
 return printer.queue(receiptJob(order,parts));
}
