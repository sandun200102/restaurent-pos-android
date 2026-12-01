import {test} from 'node:test';import assert from 'node:assert/strict';import fmt from '../electron/print-format.cjs';
const order={number:'ORD-1',type:'Dine In',items:[{qty:2,name:'Kottu',variant:'regular',price:600}],total:1200,syncState:'Queued'};
test('receipt contains total, provisional marker and QR command',()=>{const b=fmt.raw({id:'1',kind:'receipt',order});assert.match(b.toString('ascii'),/Total Rs 1200.00/);assert.match(b.toString('ascii'),/PROVISIONAL/);assert.ok(b.includes(Buffer.from([29,40,107])))});
test('KOT omits price and receipt QR',()=>{const b=fmt.raw({id:'2',kind:'kot',order},'58mm',false);assert.doesNotMatch(b.toString(),/1200/);assert.ok(!b.includes(Buffer.from([29,86,0])))});
test('drawer pulse and invalid job',()=>{assert.deepEqual([...fmt.raw({id:'3',kind:'drawer'})],[27,112,0,25,250]);assert.throws(()=>fmt.raw({kind:'bad'}))});
test('control characters removed from order text',()=>{assert.ok(!fmt.lines({id:'4',kind:'kot',order:{...order,comment:'\x1b\x00'}}).join('').includes('\x1b'))});
