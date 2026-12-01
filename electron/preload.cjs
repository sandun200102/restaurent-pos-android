const {contextBridge,ipcRenderer}=require('electron');contextBridge.exposeInMainWorld('posDisk',{backup:()=>ipcRenderer.invoke('pos:backup'),read:owner=>ipcRenderer.invoke('pos:read',owner),write:(owner,body)=>ipcRenderer.invoke('pos:write',owner,body)});

contextBridge.exposeInMainWorld('posPrinter',Object.fromEntries(['list','get','save','jobs','queue','retry','cancel'].map(n=>[n,(...args)=>ipcRenderer.invoke('printer:'+n,...args)])));

contextBridge.exposeInMainWorld('posShare',url=>ipcRenderer.invoke('pos:share',url));

function localCall(channel,...args){const result=ipcRenderer.sendSync(channel,...args);if(result.error)throw Error(result.error);return result.value;}
contextBridge.exposeInMainWorld('royalLocal',{getItem:key=>localCall('local:read',key),setItem:(key,value)=>localCall('local:write',key,String(value)),initialBackup:()=>ipcRenderer.send('local:initial-backup'),manage:(...args)=>ipcRenderer.invoke('local:manage',...args)});

contextBridge.exposeInMainWorld('posDeveloper',(action,arg)=>ipcRenderer.invoke('developer:call',action,arg));

contextBridge.exposeInMainWorld('posReport',name=>ipcRenderer.invoke('pos:report-pdf',name));
