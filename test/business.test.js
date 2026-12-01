import {test} from 'node:test';import assert from 'node:assert/strict';import {bill,stockPlan,applyStock,payment} from '../src/business.js';
test('discount before service',()=>assert.deepEqual(bill([{price:1000,qty:2}],10,10),{subtotal:2000,discount:200,service:180,total:1980}));
test('stock deduction and cancellation restore',()=>{let inv=[{id:'i',quantity:5,cost:20}];let plan=stockPlan([{id:'p',variant:'regular',qty:2}],[{product:'p',variant:'regular',inventory:'i',quantity:0.5}],inv);applyStock(inv,plan,-1);assert.equal(inv[0].quantity,4);applyStock(inv,plan,1);assert.equal(inv[0].quantity,5)});
test('aggregate shortage',()=>assert.throws(()=>stockPlan([{id:'p',variant:'regular',qty:2}],[{product:'p',variant:'regular',inventory:'i',quantity:3}],[{id:'i',quantity:5}]),/Insufficient/));
test('split payment',()=>{assert.deepEqual(payment(100,30,70,0),{cash:30,card:70,qr:0});assert.throws(()=>payment(100,20,20,0));assert.throws(()=>payment(100,-1,101,0))});
