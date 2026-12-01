import test from 'node:test';import assert from 'node:assert/strict';import {accountEmail,displayAccount,userAllows,cleanPermissions,userManagement,permissionFields} from '../src/user-management.js';
test('username aliases resolve consistently and real emails stay unchanged',()=>{assert.equal(accountEmail('Cashier01',true),'cashier01@royal-pos.example.com');assert.equal(displayAccount(accountEmail('Cashier01',true)),'cashier01');assert.equal(accountEmail('Staff@Example.net',true),'staff@example.net');assert.equal(accountEmail('Cashier01',false),'cashier01');assert.throws(()=>accountEmail('bad user',true))});
test('per-user manual ticks can expand or restrict the role defaults',()=>{const a={role:'Cashier',permissions:['Menu','cancel','My Dashboard']};assert.equal(userAllows(a,'Menu',true),true);assert.equal(userAllows(a,'pay',true),false);assert.equal(userAllows(a,'cancel',true),true);assert.equal(userAllows(a,'My Dashboard',true),true);assert.deepEqual(cleanPermissions(a.permissions,'Cashier',true),['My Dashboard','Menu','cancel']);assert.equal(userAllows({role:'Admin',permissions:[]},'Users',true),true);assert.equal(userAllows({role:'Admin'},'My Dashboard',true),false)});
test('legacy accounts retain role defaults and zero selected permissions are honored',()=>{assert.equal(userAllows({role:'Cashier'},'pay',true),true);assert.equal(userAllows({role:'Cashier',permissions:[]},'Menu',true),false);assert.equal(userAllows({role:'Custom',permissions:['HR']},'HR',false,{Custom:['HR']}),true)});
test('creation has no UUID field, account edit preserves selected checks and escapes names',()=>{const actor={email:'admin@example.com',role:'Admin'};const users=[actor,{email:'<staff>',role:'Cashier',active:true,permissions:['Menu']}];const create=userManagement({users,actor,cloud:true,custom:{},editing:''});assert.ok(!create.includes('Auth UUID'));assert.ok(create.includes('name="password"'));assert.ok(create.includes('Total accounts'));assert.ok(create.includes('&lt;staff&gt;'));const edit=userManagement({users,actor,cloud:true,custom:{},editing:'<staff>'});assert.ok(!edit.includes('name="password"'));assert.ok(!edit.includes('name="grant"'));const fields=permissionFields("Cashier",true,{},["Menu"]);assert.match(fields,/value="Menu"\s+checked/);assert.doesNotMatch(fields,/value="pay"\s+checked/)});

test("local manual access overrides role defaults without granting administration",()=>{const a={role:"Cashier",permissions:["Reports","HR"]};assert.equal(userAllows(a,"Reports",false),true);assert.equal(userAllows(a,"HR",false),true);assert.equal(userAllows(a,"Users",false),false);assert.equal(userAllows(a,"Menu",false),false);assert.equal(userAllows({role:"Cashier"},"Reports",false,{Cashier:["Reports"]}),true);assert.equal(userAllows(a,"Reports",true),true)});

test('cloud Select all can grant every listed module without granting account administration',()=>{
 const html=permissionFields('Cashier',true,{});
 assert.doesNotMatch(html,/disabled/);
 const all=[...html.matchAll(/name="grant" value="([^"]+)"/g)].map(match=>match[1]);
 const permissions=cleanPermissions([...all,'Users','Permissions'],'Cashier',true);
 assert.deepEqual(permissions,all);
 assert.equal(userAllows({role:'Cashier',permissions},'Users',true),false);
 assert.equal(userAllows({role:'Cashier',permissions},'HR',true),true);
});
