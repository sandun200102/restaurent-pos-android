// Normalize decoded images rather than relying on Windows MIME metadata.
export function logoFormat(bytes){
 if(bytes.length>=8&&[137,80,78,71,13,10,26,10].every((v,i)=>bytes[i]===v))return 'image/png';
 if(bytes.length>=3&&bytes[0]===255&&bytes[1]===216&&bytes[2]===255)return 'image/jpeg';
 if(bytes.length>=12&&String.fromCharCode(...bytes.slice(0,4))==='RIFF'&&String.fromCharCode(...bytes.slice(8,12))==='WEBP')return 'image/webp';
 throw Error('Choose a valid PNG, JPEG or WebP image.');
}
export async function prepareReceiptLogo(file){
 if(file.size>10*1024*1024)throw Error('Logo exceeds 10 MB. Choose a smaller image.');
 const mime=logoFormat(new Uint8Array(await file.slice(0,12).arrayBuffer()));
 const url=URL.createObjectURL(new Blob([file],{type:mime}));
 try{
  const img=new Image();img.src=url;
  try{await img.decode()}catch{throw Error('Logo image could not be decoded. Export it as PNG or JPEG.');}
  if(!img.naturalWidth||!img.naturalHeight)throw Error('Logo has invalid dimensions.');
  const canvas=document.createElement('canvas');const ctx=canvas.getContext('2d');
  for(const max of [576,384,256,128]){
   const scale=Math.min(1,max/Math.max(img.naturalWidth,img.naturalHeight));
   canvas.width=Math.max(1,Math.round(img.naturalWidth*scale));canvas.height=Math.max(1,Math.round(img.naturalHeight*scale));
   ctx.fillStyle='white';ctx.fillRect(0,0,canvas.width,canvas.height);ctx.drawImage(img,0,0,canvas.width,canvas.height);
   const data=canvas.toDataURL('image/png');if(data.length<330000)return data;
  }
  throw Error('Logo could not be resized for thermal printing.');
 }finally{URL.revokeObjectURL(url)}
}
