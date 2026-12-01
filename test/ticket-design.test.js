import {test} from 'node:test';
import assert from 'node:assert/strict';
import fmt from '../electron/print-format.cjs';
import {orderNumber,dateTime} from '../src/order-display.js';
const order={id:'a75daec1-2089-48b6-8672-c4b9a523b81d',number:'ORD-legacy',date:'2026-11-29T11:15:00Z',type:'Take Away',shopName:'Royal Cafe',shopPhone:'0771234567',designCompany:'Demo POS',items:[{qty:2,name:'Rice',variant:'regular',price:500}],subtotal:1000,total:1000};
test('numeric reference consistent in browser and printer, Colombo date',()=>{assert.match(orderNumber(order),/^\d{8}$/);assert.equal(orderNumber(order),fmt.orderNumber(order));assert.equal(dateTime(order),fmt.dateTime(order));assert.match(dateTime(order),/16:45/)});
test('KOT is compact, without shop details or prices, bold enlarged number',()=>{const job={id:'k',kind:'kot',order};const rows=fmt.lines(job);assert.deepEqual(rows,['KITCHEN ORDER',orderNumber(order),'Take Away',dateTime(order),'2 x Rice regular']);assert.ok(fmt.raw(job,'58mm',false).includes(Buffer.from([29,33,17])))});
test('receipt has branding and totals',()=>{const rows=fmt.lines({id:'b',kind:'receipt',order});assert.equal(rows[0],'Royal Cafe');assert.ok(rows.includes('0771234567'));assert.ok(rows.includes('Total Rs 1000.00'));assert.ok(rows.includes('Thank you! Come again.'));assert.equal(rows.at(-1),'POS Designed by Demo POS')});
