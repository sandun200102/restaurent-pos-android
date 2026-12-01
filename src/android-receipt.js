import {orderNumber,dateTime} from './order-display.js';
const money=v=>Number(v||0).toFixed(2);
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
export function receiptRows(o){
 const rows=[];const add=(text,style='normal',right)=>rows.push({text:String(text),style,right});
 add(o.shopName||'Aurevix Restaurant POS','shop');if(o.shopPhone)add(o.shopPhone,'center');if(o.shopAddress)add(o.shopAddress,'center');add('RECEIPT','center');add('','rule');add(orderNumber(o),'number');add('','rule');add(dateTime(o),'center');add('SALES RECEIPT','heading');add('','rule');add('ITEM / QTY','bold','AMOUNT');
 for(const i of o.items||[]){add(i.name,'bold');add([i.variant,`${i.qty} × ${money(i.price)}`].filter(Boolean).join(' · '),'normal',money(i.qty*i.price))}
 add('','rule');add('Subtotal','normal',money(o.subtotal));add('Discount','normal',money(o.discount));if(Number(o.service))add('Service','normal',money(o.service));add('','solid');add('TOTAL Rs. '+money(o.total),'total');add('','solid');add('Payment: '+String(o.payment||'Unpaid').replace(/\b\w/g,c=>c.toUpperCase()),'bold');for(const [k,v] of Object.entries(o.paymentParts||{}))if(['cash','card','qr'].includes(k)&&Number(v)>0)add(({cash:'Cash',card:'Card',qr:'QR'})[k]+' payment','normal',money(v));if(o.cashTendered!=null){add('Cash tendered','normal',money(o.cashTendered));add('Change','bold',money(o.changeAmount))}if(o.syncState)add('PROVISIONAL - NOT CLOUD CONFIRMED','bold');add('','rule');add('Thank You!','heading');add('Come Again','center');add('POS Designed by','center');add(o.designCompany||'Aurevix Solutions','shop');return rows;
}
export function receiptMarkup(o,s={}){const logo=s.logo||o.receiptLogo||'';return `<div class="receipt ticket-preview compact-receipt" style="width:${s.paper==='58mm'?'48mm':'72mm'}">${logo?`<img src="${esc(logo)}" alt="Shop logo">`:''}${receiptRows(o).map(r=>r.style==='rule'||r.style==='solid'?`<div class="r-${r.style}"></div>`:`<div class="r-${r.style}${r.right!==undefined?' r-pair':''}"><span>${esc(r.text)}</span>${r.right!==undefined?`<b>${esc(r.right)}</b>`:''}</div>`).join('')}</div>`}
export async function receiptBitmap(o,s={}){
 const width=s.paper==='58mm'?384:576,scale=width/384,pad=Math.round(18*scale),inner=width-2*pad;
 const canvas=document.createElement('canvas');canvas.width=width;const ctx=canvas.getContext('2d',{willReadFrequently:true});let y=8*scale;const ops=[];const logo=s.logo||o.receiptLogo;
 if(logo){const im=new Image();im.src=logo;await im.decode().catch(()=>{});if(im.naturalWidth&&im.naturalHeight){const ratio=Math.min(86*scale/im.width,86*scale/im.height);const w=im.width*ratio,h=im.height*ratio;const y0=y;ops.push(c=>c.drawImage(im,(width-w)/2,y0,w,h));y+=h+5*scale;}}
 const specs={normal:[21,400],bold:[21,700],center:[20,400],shop:[24,800],number:[48,900],heading:[29,900],total:[29,900]};
 for(const r of receiptRows(o)){if(['rule','solid'].includes(r.style)){const yy=y+3*scale;ops.push(c=>{c.lineWidth=1.5*scale;c.setLineDash(r.style==='rule'?[5*scale,4*scale]:[]);c.beginPath();c.moveTo(pad,yy);c.lineTo(width-pad,yy);c.stroke();c.setLineDash([])});y+=8*scale;continue;}
 const [size,weight]=specs[r.style],font=`${weight} ${size*scale}px Arial, sans-serif`,center=['center','shop','number','heading'].includes(r.style);ctx.font=font;const rightFont=`700 ${size*scale}px Arial, sans-serif`;ctx.font=rightFont;const rightW=r.right!==undefined?ctx.measureText(r.right).width+8*scale:0;ctx.font=font;const max=inner-rightW;let line='',lines=[];for(const ch of r.text){if(line&&ctx.measureText(line+ch).width>max){lines.push(line);line=ch}else line+=ch}lines.push(line);for(let i=0;i<lines.length;i++){const yy=y,txt=lines[i];ops.push(c=>{c.font=font;c.textAlign=center?'center':'left';c.fillText(txt,center?width/2:pad,yy,max);if(i===0&&r.right!==undefined){c.font=rightFont;c.textAlign='right';c.fillText(r.right,width-pad,yy,inner)}});y+=(size+3)*scale;}}
 canvas.height=Math.ceil(y+8*scale);ctx.fillStyle='#fff';ctx.fillRect(0,0,width,canvas.height);ctx.fillStyle='#000';ctx.strokeStyle='#000';ctx.textBaseline='top';for(const op of ops)op(ctx);
 return receiptRaster(ctx.getImageData(0,0,width,canvas.height).data,width,canvas.height,s.cut);
}
export function receiptRaster(pixels,width,height,cut=false){
 if(![384,576].includes(width)||!Number.isInteger(height)||height<1||pixels.length!==width*height*4)throw Error('Invalid receipt bitmap');
 const stride=width/8,chunks=[27,64,27,97,0];for(let start=0;start<height;start+=16){const h=Math.min(16,height-start);chunks.push(29,118,48,0,stride&255,stride>>8,h&255,h>>8);for(let row=0;row<h;row++)for(let x=0;x<width;x+=8){let byte=0;for(let bit=0;bit<8;bit++){const p=((start+row)*width+x+bit)*4;if((pixels[p]+pixels[p+1]+pixels[p+2])/3<160)byte|=128>>bit}chunks.push(byte)}}chunks.push(10,10,10,10);if(cut)chunks.push(29,86,0);return Uint8Array.from(chunks);
}

// Native font receipt, with only the optional logo sent as raster data.
const asciiReceipt=v=>String(v??'').replace(/×/g,'x').replace(/·/g,'-').replace(/[–—]/g,'-').replace(/[‘’]/g,"'").replace(/[“”]/g,'"').replace(/[\x00-\x1f\x7f]/g,' ');
export function canUseNativeReceipt(o){return receiptRows(o).every(r=>[r.text,r.right].every(v=>/^[\x20-\x7e]*$/.test(asciiReceipt(v))))}
export function nativeReceipt(o,s={},logoBytes=new Uint8Array()){
 if(!canUseNativeReceipt(o))throw Error('Receipt contains text requiring raster printing');
 const width=s.paper==='58mm'?32:48, out=[27,64,27,77,0,27,97,0];
 const text=v=>{for(const c of v)out.push(c.charCodeAt(0))};
 const wrap=(v,n)=>{const a=[];for(let i=0;i<v.length;i+=n)a.push(v.slice(i,i+n));return a.length?a:['']};
 if(logoBytes.length){out.push(27,97,1);for(const b of logoBytes)out.push(b);out.push(27,97,0)}
 for(const r of receiptRows(o)){
  if(r.style==='rule'||r.style==='solid'){text((r.style==='rule'?'-':'=').repeat(width)+'\n');continue}
  const center=['center','shop','number','heading'].includes(r.style),big=r.style==='number',bold=['shop','number','heading','total','bold'].includes(r.style),n=big?Math.floor(width/2):width;
  out.push(27,97,center?1:0,27,69,bold?1:0,29,33,big?17:0);
  const left=asciiReceipt(r.text),right=asciiReceipt(r.right);
  if(r.right!==undefined&&right.length<n-2){const lines=wrap(left,n-right.length-1);text(lines[0].padEnd(n-right.length)+right+'\n');for(const line of lines.slice(1))text(line+'\n')}
  else {for(const line of wrap(left,n))text(line+'\n');if(r.right!==undefined)for(const line of wrap(right,n))text(line.padStart(n)+'\n')}
  out.push(29,33,0,27,69,0,27,97,0);
 }
 out.push(10,10,10,10);if(s.cut)out.push(29,86,0);return Uint8Array.from(out);
}
async function nativeLogo(o,s){
 const logo=s.logo||o.receiptLogo;if(!logo)return new Uint8Array();
 const im=new Image();im.src=logo;await im.decode();if(!im.naturalWidth||!im.naturalHeight)throw Error('Invalid receipt logo');
 const max=s.paper==='58mm'?88:128,ratio=Math.min(max/im.naturalWidth,max/im.naturalHeight),w=Math.max(1,Math.round(im.naturalWidth*ratio)),h=Math.max(1,Math.round(im.naturalHeight*ratio)),stride=Math.ceil(w/8),width=stride*8;
 const c=document.createElement('canvas');c.width=width;c.height=h;const ctx=c.getContext('2d',{willReadFrequently:true});ctx.fillStyle='#fff';ctx.fillRect(0,0,width,h);ctx.drawImage(im,(width-w)/2,0,w,h);const p=ctx.getImageData(0,0,width,h).data,out=[];
 for(let start=0;start<h;start+=16){const rows=Math.min(16,h-start);out.push(29,118,48,0,stride,0,rows,0);for(let y=start;y<start+rows;y++)for(let x=0;x<width;x+=8){let b=0;for(let bit=0;bit<8;bit++){const i=(y*width+x+bit)*4;if((p[i]+p[i+1]+p[i+2])/3<160)b|=128>>bit}out.push(b)}}return Uint8Array.from(out);
}
export async function fastReceipt(o,s){if(!canUseNativeReceipt(o))return receiptBitmap(o,s);let logo;try{logo=await nativeLogo(o,s)}catch{return receiptBitmap(o,s)}return nativeReceipt(o,s,logo)}
