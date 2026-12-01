export const supplierRecords=state=>state.settings?.supplierDirectory||[];
export function saveSupplier(state,values,id='',newId=()=>crypto.randomUUID()){
 const rows=supplierRecords(state),old=rows.find(r=>r.id===id);if(id&&!old)throw Error('Supplier no longer exists');
 const name=String(values.name||'').trim(),limit=Number(values.creditLimit||0);
 if(!name||name.length>150||!Number.isFinite(limit)||limit<0)throw Error('Enter valid supplier name and credit limit');
 if(rows.some(r=>r.id!==id&&r.name.toLowerCase()===name.toLowerCase()))throw Error('Supplier name already exists');
 if(old&&old.name!==name&&supplierPurchases(state,old).some(m=>!m.purchase.supplierId))throw Error('Name is linked to legacy purchases; retain name');
 const record={id:old?.id||newId(),name,creditLimit:limit,active:values.active!=='false'};
 for(const k of ['company','phone','email','address','notes'])record[k]=String(values[k]||'').trim().slice(0,500);
 return rows.filter(r=>r.id!==id).concat(record);
}
export function supplierPurchases(state,s){return (state.movements||[]).filter(m=>m.type==='FINISHED_GRN'&&m.purchase&&(m.purchase.supplierId?m.purchase.supplierId===s.id:m.purchase.supplier===s.name));}
export function supplierTotals(state,s){const rows=supplierPurchases(state,s);return Object.fromEntries(['cost','cash','card','credit'].map(k=>[k,Math.round(rows.reduce((a,m)=>a+Number(k==='cost'?m.cost:m.purchase[k]||0),0)*100)/100]));}
export function removeSupplier(state,id){const s=supplierRecords(state).find(r=>r.id===id);if(!s)throw Error('Supplier not found');if(supplierPurchases(state,s).length)throw Error('Supplier has purchase history; deactivate instead');return supplierRecords(state).filter(r=>r.id!==id);}
