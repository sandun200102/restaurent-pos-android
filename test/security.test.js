import test from 'node:test';import assert from 'node:assert/strict';import {allowed,actionPermission} from '../src/security.js';
test('admin access and unknown role denied',()=>{assert.equal(allowed('Admin','Users'),true);assert.equal(allowed('Unknown','Users'),false)});
test('cashier payments but not cancellation or users',()=>{assert.equal(allowed('Cashier','pay'),true);assert.equal(allowed('Cashier','cancel'),false);assert.equal(allowed('Cashier','Users'),false)});
test('chef status but not payment',()=>{assert.equal(allowed('Chef',actionPermission('status','x|Ready')),true);assert.equal(allowed('Chef',actionPermission('status','x|Canceled')),false);assert.equal(allowed('Chef','pay'),false)});
test('manager edit scoped to authorized module',()=>{assert.equal(allowed('Manager','edit:Products'),true);assert.equal(allowed('Manager','edit:Users'),false)});

test('retired stock modules denied even to admin',()=>{for(const r of ['Admin','Manager']){for(const p of ['Suppliers','edit:Suppliers','Goods Received (GRN)','Goods Issued (GIN)','Production'])assert.equal(allowed(r,p),false);assert.equal(allowed(r,'Stock'),true);assert.equal(allowed(r,'edit:Inventory'),true)}});
