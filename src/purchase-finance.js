import {amount,day,report} from './finance.js';
import {round} from './business.js';
export function purchasePayment(total,{supplier,purchaseMethod,cashPaid,reference}){
 total=amount(total);supplier=String(supplier||'').trim();if(!supplier||supplier.length>150)throw Error('Enter supplier name');
 if(!['Cash','Credit','Cash + Credit','Card'].includes(purchaseMethod))throw Error('Select purchase payment method');
 const cash=purchaseMethod==='Cash'?total:purchaseMethod==='Cash + Credit'?amount(cashPaid):0;
 if(purchaseMethod==='Cash + Credit'&&!(cash>0&&cash<total))throw Error('Split cash must be greater than zero and less than total');
 const card=purchaseMethod==='Card'?total:0;
 return {supplier,method:purchaseMethod,cash,card,credit:round(total-cash-card),reference:String(reference||'').trim()};
}
export const methods=['Cash','Credit','Card','QR','Unclassified'];
export function dateRange(period,from='',to='',today=day(new Date().toISOString())){
 if(period==='custom'){if(!from||!to||from>to)throw Error('Choose valid start and end dates');return {period,from,to};}
 const start=new Date(today+'T00:00:00Z');if(period==='week')start.setUTCDate(start.getUTCDate()-6);else if(period==='month')start.setUTCDate(1);else if(period!=='day')throw Error('Invalid period');return {period,from:start.toISOString().slice(0,10),to:today};
}
export function financeBreakdown(state,range){
 const r=report(state,range.from,range.to);const inside=x=>{const d=day(x);return d&&d>=range.from&&d<=range.to;};
 const purchases=(state.movements||[]).filter(m=>m.type==='FINISHED_GRN'&&inside(m.date));const waste=(state.movements||[]).filter(m=>m.type==='WASTAGE'&&inside(m.date));
 const rows=methods.map(method=>({method,income:0,expenses:0,purchases:0,cost:0}));const add=(method,key,v)=>{const row=rows.find(x=>x.method===method)||rows.at(-1);row[key]=round(row[key]+Number(v||0));};
 for(const o of r.paid){const total=Number(o.total)||0;let assigned=0;let assignedCost=0;for(const method of methods.slice(0,4)){const value=Number(o.paymentParts?.[method.toLowerCase()]||0);assigned+=value;const cost=total?round(Number(o.recipeCost||0)*value/total):0;assignedCost+=cost;add(method,'income',value);add(method,'cost',cost);}add('Unclassified','income',round(total-assigned));add('Unclassified','cost',round(Number(o.recipeCost||0)-assignedCost));}
 for(const e of r.expenses){const method=methods.find(m=>m.toLowerCase()===String(e.method||'').toLowerCase());add(method,'expenses',e.amount);}
 for(const m of purchases){if(m.purchase){for(const method of ['Cash','Card','Credit'])add(method,'purchases',m.purchase[method.toLowerCase()]);}else add('Unclassified','purchases',m.cost);}
 const wastage=round(waste.reduce((s,m)=>s+Number(m.cost||0),0));add('Unclassified','expenses',wastage);
 return {...r,rows:rows.map(x=>({...x,profit:round(x.income-x.cost-x.expenses)})),purchases,waste,wastage,purchaseTotal:round(purchases.reduce((s,m)=>s+Number(m.cost||0),0)),net:round(r.net-wastage)};
}
