import {existsSync,readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {randomBytes,pbkdf2Sync} from 'node:crypto';
const source='electron/developer-build.json';
const dest='android/app/src/main/assets/developer-build.json';
let c;
if(process.env.POS_DEVELOPER_PASSWORD!==undefined){
 const p=process.env.POS_DEVELOPER_PASSWORD;
 if(p.length<12||p.length>1024)throw Error('POS_DEVELOPER_PASSWORD must contain 12–1024 characters');
 const salt=randomBytes(32).toString('hex');c={salt,hash:pbkdf2Sync(p,salt,600000,32,'sha256').toString('hex')};
}else if(existsSync(source)){c=JSON.parse(readFileSync(source,'utf8'));}
else throw Error('Configure developer password using Set-DeveloperPassword.ps1 or GitHub secret POS_DEVELOPER_PASSWORD');
if(!/^[a-f0-9]{64}$/.test(c.salt)||! /^[a-f0-9]{64}$/.test(c.hash))throw Error('Invalid developer configuration');
mkdirSync('android/app/src/main/assets',{recursive:true});writeFileSync(dest,JSON.stringify({salt:c.salt,hash:c.hash}),{mode:0o600});
console.log('Android developer verifier prepared.');
