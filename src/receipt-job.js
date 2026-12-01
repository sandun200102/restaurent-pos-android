// Only call after successful payment persistence/confirmation. Stable order ID prevents automatic reprints.
export function receiptJob(order,parts){
 if(!order?.id||!Array.isArray(order.items)||!parts)throw Error('Paid order details unavailable');
 const payment=Object.entries(parts).filter(([,v])=>Number(v)>0).map(([k])=>k).join('+');
 const {syncState,...confirmed}=order;
 return {id:'auto-receipt-'+order.id,kind:'receipt',target:'billing',order:{...confirmed,status:'Completed',payment,paymentParts:parts}};
}
