export const collections=['products','orders','customers','inventory','movements','chefs','staff','expenses','settlements','tables','settings','recipes'];
export function cleanStockState(state){const {suppliers,...rest}=state;return {...rest,...(Array.isArray(rest.movements)?{movements:rest.movements.filter(m=>m.type!=='GIN')}: {})};}
export function projection(state,role){state=cleanStockState(state);return Object.fromEntries((role==='Chef'?['orders']:role==='Accountant'?['expenses']:collections).map(k=>[k,state[k]]));}
export function mergeSnapshot(base,payload){return cleanStockState({...base,...Object.fromEntries(collections.filter(k=>Object.hasOwn(payload,k)).map(k=>[k,payload[k]]))});}
export function cloudWriteAllowed(role,online,ready){return online&&ready&&['Admin','Manager','Chef','Accountant'].includes(role);}
