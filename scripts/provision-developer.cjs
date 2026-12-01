const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const p=fs.readFileSync(0,'utf8');if(p.length<12||p.length>1024)throw Error('Invalid password length');
const salt=crypto.randomBytes(32).toString('hex');const hash=crypto.pbkdf2Sync(p,salt,600000,32,'sha256').toString('hex');
fs.writeFileSync(path.join(__dirname,'../electron/developer-build.json'),JSON.stringify({salt,hash}),{flag:'wx',mode:0o600});console.log('Developer password configured successfully.');
