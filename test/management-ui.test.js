import test from 'node:test';import assert from 'node:assert/strict';import {kitchenClock,configTiles} from '../src/management-ui.js';
test('KOT clock handles remaining, overdue and unknown timestamps',()=>{const d='2026-01-01T00:00:00Z',t=Date.parse(d);assert.deepEqual(kitchenClock(d,t),{label:'00:20:00',late:false});assert.deepEqual(kitchenClock(d,t+1260000),{label:'+00:01:00',late:true});assert.equal(kitchenClock(null,t).label,'—')});
test('config tiles cover reference sections',()=>assert.ok(['Products','Stock','Tables','Customers','Users','Permissions','Reports','HR','Settings'].every(k=>configTiles.some(r=>r[0]===k))));

test('expenses removed from config',()=>assert.ok(!configTiles.some(r=>r[0]==='Expenses')));
