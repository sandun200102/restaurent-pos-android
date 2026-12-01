export const round = n => Math.round((n + Number.EPSILON)*100)/100;
export function bill(items, discount, serviceRate){const subtotal=round(items.reduce((s,i)=>s+i.price*i.qty,0));const reduction=round(subtotal*discount/100);const service=round((subtotal-reduction)*serviceRate/100);return {subtotal,discount:reduction,service,total:round(subtotal-reduction+service)};}
export function stockPlan(items, recipes, inventory){const needed=new Map();for(const item of items){for(const r of recipes.filter(r=>r.product===item.id&&r.variant===item.variant)){const q=Number(r.quantity)*item.qty;if(!Number.isFinite(q)||q<=0)throw Error('Invalid recipe quantity');needed.set(r.inventory,(needed.get(r.inventory)||0)+q);}}return [...needed].map(([id,quantity])=>{const stock=inventory.find(i=>i.id===id);if(stock?.finished&&(!stock.expiry||stock.expiry<new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Colombo'}).format(new Date())))throw Error('Expired finished stock: '+stock.name);if(!stock||Number(stock.quantity)+1e-9<quantity)throw Error('Insufficient stock: '+(stock?.name||id));return {id,quantity,cost:Number(stock.cost||0),name:stock.name};});}
export function applyStock(inventory, plan, direction){for(const p of plan){const i=inventory.find(i=>i.id===p.id);if(!i)throw Error('Missing inventory item');}for(const p of plan){const i=inventory.find(i=>i.id===p.id);i.quantity=Math.round((Number(i.quantity)+direction*p.quantity)*1e6)/1e6;}}
export function payment(total,cash,card,qr){const parts=[cash,card,qr].map(Number);if(parts.some(n=>!Number.isFinite(n)||n<0||Math.abs(n-round(n))>1e-9)||round(parts.reduce((a,b)=>a+b,0))!==round(total))throw Error('Payment amounts must equal bill total');return {cash:parts[0],card:parts[1],qr:parts[2]};}

// Tender is separate from allocated payment, so sales and drawer totals remain unchanged.
export function cashDetails(cash,tendered){
 if(tendered===undefined||tendered===null||String(tendered).trim()==='')return {};
 const n=Number(tendered);if(!Number.isFinite(n)||n<cash||Math.abs(n-round(n))>1e-9||n>1e12)throw Error('Cash tendered must cover the cash allocation, with at most two decimal places');
 return {cashTendered:n,changeAmount:round(n-cash)};
}
