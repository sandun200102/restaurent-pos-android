// Desktop SQLite is authoritative. Import the legacy browser values once, if present.
const disk=globalThis.royalLocal;
if(disk&&!disk.getItem('royal-sqlite-migrated')){
 for(let i=0;i<globalThis.localStorage.length;i++){
  const k=globalThis.localStorage.key(i);
  if(k?.startsWith('royal-')&&disk.getItem(k)===null)disk.setItem(k,globalThis.localStorage.getItem(k));
 }
 disk.setItem('royal-sqlite-migrated','1');
}
export const localStore=disk||globalThis.localStorage;
