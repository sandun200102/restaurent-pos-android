import {test} from 'node:test';import assert from 'node:assert/strict';import {printerOptions} from '../src/printer-ui.js';
test('printer dropdown stores device name, displays friendly name and restores selection',()=>{const s=printerOptions([{name:'USB001',displayName:'Kitchen',isDefault:true},{name:'Bill',displayName:'Receipt'}],'Bill');assert.match(s,/value="Bill" selected>Receipt/);assert.match(s,/Kitchen \(Default\)/);});
test('missing saved printer visibly unavailable; no silent fallback',()=>{assert.match(printerOptions([{name:'Other'}],'Old'),/value="Old" selected disabled>Old \(not available\)/);assert.match(printerOptions([]),/Select installed printer/);});
test('device names escaped',()=>assert.match(printerOptions([{name:'<test>'}]),/&lt;test&gt;/));
