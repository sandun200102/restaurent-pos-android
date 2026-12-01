import {validVariant} from './production.js';
import {bill,payment,cashDetails} from './business.js';
export function createCommand(cart,context,settings,role,canDiscount=['Admin','Manager'].includes(role)){
 const items=Object.values(cart).map(i=>({id:i.id,variant:i.variant,qty:i.qty,price:i.price,name:i.name,kitchenItem:i.kitchenItem===true}));
 if(!items.length||items.some(i=>!Number.isInteger(i.qty)||i.qty<1||i.qty>100||!validVariant(i.variant)||!Number.isFinite(i.price)||i.price<=0))throw Error('Invalid items');
 if(!['Dine In','Take Away','Delivery'].includes(context.type)||context.type!=='Dine In'&&!!context.table)throw Error('Invalid order type or table');
 const discount=canDiscount?context.discount:0, service=canDiscount&&context.noService?0:Number(settings.service);
 if(!Number.isFinite(service)||service<0||service>100||!Number.isFinite(discount)||discount<0||discount>100)throw Error('Invalid rates');
 const id=crypto.randomUUID();return {id,kind:'create',orderId:id,body:{...context,discount,noService:service===0&&Number(settings.service)!==0,items,expected:bill(items,discount,service),date:new Date().toISOString()}};
}
export function payCommand(order,parts){return {id:crypto.randomUUID(),kind:'pay',orderId:order.id,body:{parts:payment(order.total,parts.cash,parts.card,parts.qr),total:order.total,...cashDetails(Number(parts.cash),parts.tendered)}}}
export function overlay(state,queue){const d=structuredClone(state);for(const c of queue){if(c.kind==='create'&&!d.orders.some(o=>o.id===c.orderId)){const b=c.body;d.orders.unshift({id:c.orderId,number:'ORD-'+c.orderId,date:b.date,type:b.type,table:b.table,tableName:d.tables.find(t=>t.id===b.table)?.name||'',customer:b.customer,chef:b.chef,comment:b.comment,items:b.items,...b.expected,status:'Pending',syncState:c.error?'Conflict':'Queued'});}if(c.kind==='pay'){const o=d.orders.find(o=>o.id===c.orderId);if(o&&o.status!=='Completed'){o.status='Completed';o.keepOpen=c.body.keepOpen===true;o.payment='Recorded locally';o.paymentParts=c.body.parts;Object.assign(o,cashDetails(Number(c.body.parts.cash),c.body.cashTendered));o.syncState=c.error?'Conflict':'Queued';}}}return d;}
export function storage(owner,disk=globalThis.posDisk,local=globalThis.localStorage){const key='pos-v05-outbox:'+owner;return {async read(){return JSON.parse(disk?await disk.read(owner):local.getItem(key)||'[]')},async write(q){const body=JSON.stringify(q);if(disk)await disk.write(owner,body);else local.setItem(key,body)}}}
export function isConflict(error){return ['P0001','22023','22P02','23514','42501'].includes(error?.code)}
