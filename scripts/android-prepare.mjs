import "./android-developer.mjs";
import {cpSync,rmSync,mkdirSync} from 'node:fs';
const dest='android/app/src/main/assets/web';rmSync(dest,{recursive:true,force:true});mkdirSync(dest,{recursive:true});cpSync('dist',dest,{recursive:true});
