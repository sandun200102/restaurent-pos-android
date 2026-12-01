import {test} from 'node:test';import assert from 'node:assert/strict';import layout from '../electron/ticket-layout.cjs';import fmt from '../electron/print-format.cjs';
const order={id:'order-123',number:'ORD-123',date:'2026-11-29T11:15:00Z',type:'Take Away',shopName:'Royal <Cafe>',shopPhone:'0771234567',shopAddress:'Main Street',designCompany:'Example POS',items:[{qty:2,name:'Chicken & Rice',variant:'regular',price:500}],subtotal:1000,total:1000,payment:'cash',paymentParts:{cash:1000,card:0,qr:0}};
const receipt={id:'r',kind:'receipt',order},kot={id:'k',kind:'kot',order};
test('English USB receipts and KOT default to raster even without a logo',()=>{for(const j of [receipt,kot])assert.equal(layout.renderMode(j,{mode:'usb',language:'en'}),'raster');assert.equal(layout.renderMode(receipt,{rawStyle:'text',language:'en'}),'text');assert.equal(layout.renderMode(kot,{rawStyle:'text',language:'si'}),'raster');assert.equal(layout.renderMode({kind:'drawer'},{}),'text');assert.equal(layout.renderMode({kind:'test'},{}),'text')});
test('thermal receipt includes safe logo, aligned items and footer after totals',()=>{const html=layout.ticketHtml(receipt,{paper:'58mm',logo:'data:image/png;base64,AAAA'});assert.match(html,/width:384px/);assert.match(html,/<img src="data:image\/png;base64,AAAA"/);assert.match(html,/Royal &lt;Cafe&gt;/);assert.match(html,/Chicken &amp; Rice/);assert.match(html,new RegExp('<h1>'+fmt.orderNumber(order)+'</h1>'));assert.match(html,/Rs 1000\.00/);assert.match(html,/Thank You!/);assert.match(html,/POS Designed by<br>Example POS/);assert.ok(html.indexOf('Thank You!')>html.indexOf('Payment:'));assert.doesNotMatch(layout.ticketHtml(receipt,{logo:'https://example.org/logo.png'}),/<img src=/)});
test('KOT excludes logo, prices, payment and footer, preserves eight digit number',()=>{const html=layout.ticketHtml(kot,{paper:'80mm',logo:'data:image/png;base64,AAAA'});assert.match(html,/width:576px/);assert.match(html,/KITCHEN ORDER/);assert.match(html,/TAKE AWAY/);assert.match(html,/16:45/);assert.match(html,/2×/);assert.match(html,new RegExp('<h1>'+fmt.orderNumber(order)+'</h1>'));assert.doesNotMatch(html,/<img|1000\.00|Example POS|Thank You!|Royal &lt;Cafe&gt;|Payment:/)});
test('bitmap emits 58mm raster rows and respects cutter setting',()=>{const pixels=Buffer.alloc(384*2*4,255);pixels[0]=pixels[1]=pixels[2]=0;const bytes=fmt.raster(pixels,384,2,false);assert.deepEqual([...bytes.subarray(2,10)],[29,118,48,0,48,0,2,0]);assert.equal(bytes[10],128);assert.ok(!bytes.includes(Buffer.from([29,86,0])))});
test('unconfirmed KOT hides cloud warning in raster and text while receipts retain it',()=>{
 const pending={...order,syncState:'Queued'};
 for(const language of ['en','si']){
  const k={...kot,order:pending},r={...receipt,order:pending};
  assert.doesNotMatch(layout.ticketHtml(k,{language}),/PROVISIONAL/);
  assert.match(layout.ticketHtml(r,{language}),/PROVISIONAL/);
  assert.doesNotMatch(fmt.lines(k,language).join('\n'),/PROVISIONAL|තාවකාලිකයි/);
  assert.match(fmt.lines(r,language).join('\n'),/PROVISIONAL|තාවකාලිකයි/);
 }
 assert.doesNotMatch(fmt.raw({...kot,order:pending}).toString('ascii'),/PROVISIONAL/);
});
test('receipt paper feed is compact at top and one line longer at bottom; KOT unchanged',()=>{
 assert.match(layout.ticketHtml(receipt,{paper:'58mm'}),/body\{padding:1px 10px 5px/);
 assert.doesNotMatch(layout.ticketHtml(kot,{paper:'58mm'}),/body\{padding:1px 10px 5px/);
 const pixels=Buffer.alloc(384*4,255);
 assert.deepEqual(fmt.raster(pixels,384,1,false,'receipt').subarray(-4),Buffer.from('\n\n\n\n'));
 assert.equal(fmt.raster(pixels,384,1,false,'receipt').length,fmt.raster(pixels,384,1,false,'kot').length+1);
 assert.deepEqual(fmt.raw(receipt,'58mm',true).subarray(-7),Buffer.from([10,10,10,10,29,86,0]));
});
