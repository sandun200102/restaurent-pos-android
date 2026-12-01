// Kitchen routing is opt-in; a sale retains its routing decision.
export const isKitchenItem = p => p?.kitchenItem === true;
export function kitchenItems(items=[]){return items.filter(isKitchenItem)}
export function kitchenOrder(order){return order?{...order,items:kitchenItems(order.items)}:null}
export function snapshotKitchen(item,products){return {...item,kitchenItem:isKitchenItem(products.find(p=>p.id===item.id))}}
