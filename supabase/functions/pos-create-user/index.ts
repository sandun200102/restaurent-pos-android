import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.49.4';
const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, x-client-info, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS'};
const response=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...cors,'Content-Type':'application/json'}});
Deno.serve(async (req)=>{
  if(req.method==='OPTIONS')return new Response(null,{headers:cors});
  if(req.method!=='POST')return response({error:'Method not allowed'},405);
  try{
    const url=Deno.env.get('SUPABASE_URL'),key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if(!url||!key)return response({error:'Server configuration missing'},500);
    const token=req.headers.get('Authorization')?.match(/^Bearer\s+(.+)$/i)?.[1];
    if(!token)return response({error:'Sign in required'},401);
    const admin=createClient(url,key,{auth:{autoRefreshToken:false,persistSession:false}});
    const {data:auth,error:authError}=await admin.auth.getUser(token);
    if(authError||!auth.user)return response({error:'Invalid session'},401);
    const {data:caller,error:callerError}=await admin.from('profiles').select('role,active').eq('id',auth.user.id).single();
    if(callerError||caller?.role!=='Admin'||caller.active!==true)return response({error:'Super Admin access required'},403);
    const body=await req.json();
    const email=String(body.email||'').trim().toLowerCase(),password=body.password,role=body.role,active=body.active;
    if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)||email.length>254||typeof password!=='string'||password.length<12||password.length>128||!['Admin','Manager','Cashier','Waiter','Chef','Accountant'].includes(role)||typeof active!=='boolean')return response({error:'Invalid account details'},400);
    const permissions=role==='Admin'?null:body.permissions??null;
    if(permissions!==null&&(!Array.isArray(permissions)||permissions.length>100||permissions.some((p:unknown)=>typeof p!=='string'||p.length>80)))return response({error:'Invalid access permissions'},400);
    const {data:prior,error:priorError}=await admin.from('profiles').select('id').eq('email',email).maybeSingle();
    if(priorError)return response({error:'Unable to check account'},500);
    if(prior)return response({error:'Account already exists. Use Edit.'},409);
    const {data:created,error:createError}=await admin.auth.admin.createUser({email,password,email_confirm:true});
    if(createError||!created.user)return response({error:createError?.message||'Auth account not created'},400);
    const id=created.user.id;
    const {error:profileError}=await admin.from('profiles').insert({id,email,role,active,permissions});
    if(profileError){
      console.error('POS profile insert failed',profileError.code,profileError.message);
      const {error:rollback}=await admin.auth.admin.deleteUser(id);
      const reason=['42703','PGRST204'].includes(profileError.code)
        ? 'The profiles schema is outdated. Apply supabase/v136-user-access.sql in SQL Editor.'
        : 'Profile creation failed. Check the Edge Function logs.';
      return response({error:reason+(rollback?' Check the new Auth account in Supabase before retrying.':' The new Auth account was removed.')},500);
    }
    return response({id});
  }catch{return response({error:'Unable to create account'},500);}
});
