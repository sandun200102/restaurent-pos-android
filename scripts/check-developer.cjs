const fs=require('node:fs'),path=require('node:path');
try {const c=JSON.parse(fs.readFileSync(path.join(__dirname,'../electron/developer-build.json'),'utf8'));if(!/^[a-f0-9]{64}$/.test(c.salt)||!/^[a-f0-9]{64}$/.test(c.hash))throw Error();} catch {console.error('Run PowerShell: powershell -ExecutionPolicy Bypass -File .\\Set-DeveloperPassword.ps1');process.exit(1);}
