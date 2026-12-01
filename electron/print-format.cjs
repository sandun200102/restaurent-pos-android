const clean=v=>String(v??'').replace(/[\x00-\x1f\x7f-\uffff]/g,'?');
const money=v=>Number(v||0).toFixed(2);
function validate(job){if(!job||!['receipt','kot','test','drawer'].includes(job.kind)||!job.id||String(job.id).length>180)throw Error('Invalid print job');if(job.kind==='receipt'||job.kind==='kot'){if(!Array.isArray(job.order?.items)||job.order.items.length>200)throw Error('Invalid order');}return job;}
function orderNumber(o){const key=String(o.id||o.number||'');if(/^\d{8}$/.test(key))return key;let h=2166136261;for(const c of key){h=Math.imul(h^c.charCodeAt(0),16777619)}return String((h>>>0)%100000000).padStart(8,'0')}
function dateTime(o){const d=new Date(o.date);return Number.isFinite(+d)?new Intl.DateTimeFormat('en-GB',{timeZone:'Asia/Colombo',dateStyle:'short',timeStyle:'short'}).format(d):''}
function headerLines(o,cleaner=clean){return [o.shopName||'New Royal Cafe',...(o.shopPhone?[o.shopPhone]:[]),...(o.shopAddress?[o.shopAddress]:[])].map(cleaner)}
function footerLines(o,cleaner=clean){return o.designCompany?[cleaner('POS Designed by '+o.designCompany)]:[]}
function lines(job,lang='en'){
 if(lang==='si')return sinhalaLines(job);
 validate(job);
 const o=job.order||{};
 if(job.kind==='test')return ['New Royal Cafe','PRINTER TEST','0123456789'];
 if(job.kind==='drawer')return [];
 return [
  ...(job.kind==='receipt'?headerLines(o):[]),
  job.kind==='kot'?'KITCHEN ORDER':'RECEIPT',
  orderNumber(o),
  o.type,
  dateTime(o),
  ...(job.kind==='receipt'&&o.syncState?['PROVISIONAL - NOT CLOUD CONFIRMED']:[]),
  ...o.items.map(i=>`${i.qty} x ${i.name} ${i.variant}${job.kind==='receipt'?'  Rs '+money(i.qty*i.price):''}`),
  ...(job.kind==='kot'?[]:[
   'Subtotal Rs '+money(o.subtotal),
   'Discount Rs '+money(o.discount),
   'Service Rs '+money(o.service),
   'Total Rs '+money(o.total),
   o.payment||'Unpaid',
   ...(o.cashTendered!=null?['Cash tendered Rs '+money(o.cashTendered),'Change Rs '+money(o.changeAmount)]:[]),
   'Thank you! Come again.',
   ...footerLines(o)
  ])
 ].map(clean);
}
function raw(job,paper='80mm',cut=true){
 const b=(...v)=>Buffer.from(v);
 if(job.kind==='drawer')return b(27,112,0,25,250);
 const width=paper==='58mm'?32:48;
 validate(job);
 const chunks=[b(27,64)];const separator='-'.repeat(width);const rows=lines(job);
 for(const l of rows){const number=job.order&&l===orderNumber(job.order), heading=job.kind==='receipt'&&l===clean(job.order.shopName||'New Royal Cafe'),total=l.startsWith('Total Rs '),center=number||heading||l==='KITCHEN ORDER'||l==='RECEIPT'||l.startsWith('Thank you')||l.startsWith('POS Designed by');
 if(total)chunks.push(Buffer.from(separator+'\n','ascii'));
 chunks.push(b(27,97,center?1:0),b(27,69,number||heading||total?1:0),b(29,33,number?17:0));
 const n=number?Math.floor(width/2):width;chunks.push(Buffer.from((l.match(new RegExp('.{1,'+n+'}','g'))||['']).join('\n')+'\n','ascii'),b(29,33,0),b(27,69,0),b(27,97,0));
 if(number||l===dateTime(job.order||{}))chunks.push(Buffer.from(separator+'\n','ascii'));
 }

 if(job.kind==='receipt'){
  const q=Buffer.from(clean(job.order.number).slice(0,120));
  if(q.length){
   const n=q.length+3;
   chunks.push(b(29,40,107,4,0,49,65,50,0),b(29,40,107,3,0,49,67,4),b(29,40,107,3,0,49,69,48),b(29,40,107,n%256,Math.floor(n/256),49,80,48),q,b(29,40,107,3,0,49,81,48));
  }
 }
 chunks.push(Buffer.from(job.kind==='receipt'?'\n\n\n\n':'\n\n\n'));
 if(cut)chunks.push(b(29,86,0));
 return Buffer.concat(chunks);
}
const dict=require('./sinhala.json');
const unicode=v=>String(v??'').replace(/[\x00-\x1f\x7f]/g,' ');
const si=v=>dict[v]||unicode(v);
function sinhalaLines(job){
 validate(job);
 const o=job.order||{};
 if(job.kind==='test')return ['New Royal Cafe','මුද්‍රණ පරීක්ෂාව','0123456789'];
 if(job.kind==='drawer')return [];
 return [
  ...(job.kind==='receipt'?headerLines(o,unicode):[]),
  job.kind==='kot'?'මුළුතැන්ගෙයි ඇණවුම':'බිල්පත',
  orderNumber(o),
  si(o.type),
  dateTime(o),
  ...(job.kind==='receipt'&&o.syncState?['තාවකාලිකයි - ක්ලවුඩ් තහවුරු කර නැත']:[]),
  ...o.items.map(i=>`${i.qty} x ${i.nameSi||si(i.name)} ${si(i.variant)}${job.kind==='receipt'?'  Rs '+money(i.qty*i.price):''}`),
  ...(job.kind==='kot'?[]:[
   'උප එකතුව Rs '+money(o.subtotal),
   'වට්ටම Rs '+money(o.discount),
   'සේවා ගාස්තුව Rs '+money(o.service),
   'මුළු මුදල Rs '+money(o.total),
   si(o.payment||'Unpaid'),
   ...(o.cashTendered!=null?['Cash tendered Rs '+money(o.cashTendered),'Change Rs '+money(o.changeAmount)]:[]),
   'Thank you! Come again.',
   ...footerLines(o,unicode)
  ])
 ].map(unicode);
}
function raster(bitmap,width,height,cut=true,kind='kot'){if(!Number.isInteger(width)||width<8||width>576||!Number.isInteger(height)||height<1||height>20000||bitmap.length!==width*height*4)throw Error('Invalid raster');const stride=Math.ceil(width/8),chunks=[Buffer.from([27,64])];for(let y=0;y<height;y+=128){const h=Math.min(128,height-y),data=Buffer.alloc(stride*h);for(let r=0;r<h;r++)for(let x=0;x<width;x++){const i=((y+r)*width+x)*4; // Electron bitmap is BGRA
if(bitmap[i+3]>127&&(bitmap[i]+bitmap[i+1]+bitmap[i+2])/3<160)data[r*stride+(x>>3)]|=128>>(x%8);}chunks.push(Buffer.from([29,118,48,0,stride%256,stride>>8,h%256,h>>8]),data);}chunks.push(Buffer.from(kind==='receipt'?'\n\n\n\n':'\n\n\n'));if(cut)chunks.push(Buffer.from([29,86,0]));return Buffer.concat(chunks);}
module.exports={validate,lines,raw,raster,orderNumber,dateTime};
