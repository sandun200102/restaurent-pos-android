export const isActiveOrder=o=>(o.status==='Completed'&&o.keepOpen===true)||!['Completed','Canceled','Cancelled'].includes(o.status);
export function activeOrders(orders,type='Dine In',tableId=''){
 return orders.filter(o=>isActiveOrder(o)&&o.type===type&&(!tableId||String(o.table)===String(tableId)));
}
export function occupiedTables(tables,orders){
 return tables.map(t=>({...t,count:activeOrders(orders,'Dine In',t.id).length})).filter(t=>t.count>0);
}
