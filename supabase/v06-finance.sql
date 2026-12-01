-- Apply after v05-offline.sql. Backup first; stop older clients.
begin;
create or replace function public.pos_pull() returns jsonb language plpgsql security definer set search_path='' as $$
declare r text:=public.pos_role(); s public.pos_shared%rowtype; p jsonb;
begin
 if r is null then raise exception 'Access denied'; end if;
 select * into s from public.pos_shared;
 if not found then return null; end if;
 p:=s.payload;
 if r not in ('Admin','Manager') then
   if r='Chef' then p:=jsonb_build_object('orders',p->'orders');
   elsif r='Accountant' then p:=jsonb_build_object('orders',p->'orders','expenses',p->'expenses','settlements',p->'settlements','inventory',p->'inventory');
   else p:=jsonb_build_object('orders',p->'orders','products',p->'products','tables',p->'tables','customers',p->'customers','chefs',p->'chefs','settings',p->'settings','settlements',case when r='Cashier' then coalesce((select jsonb_agg(x) from jsonb_array_elements(p->'settlements') x where x->>'kind'='shift' and x->>'owner'=auth.uid()::text),'[]'::jsonb) else '[]'::jsonb end); end if;
 end if;
 return jsonb_build_object('revision',s.revision,'payload',p);
end $$;
create or replace function public.pos_commit(expected bigint, proposed jsonb) returns bigint language plpgsql security definer set search_path='' as $$
declare r text:=public.pos_role(); s public.pos_shared%rowtype; n bigint; k text; o jsonb; prior jsonb; nextorders jsonb;
begin
 if r is null then raise exception 'Access denied'; end if;
 perform pg_advisory_xact_lock(90404);
 select * into s from public.pos_shared;
 if not found then
  if r<>'Admin' or expected<>0 then raise exception 'Admin initialization required'; end if;
 else
  if s.revision<>expected then raise exception 'Revision conflict' using errcode='40001'; end if;
 end if;
 if jsonb_typeof(proposed) is distinct from 'object' then raise exception 'Invalid payload'; end if;
 if r in ('Admin','Manager') then
  if (proposed - array['products','orders','customers','inventory','suppliers','movements','chefs','staff','expenses','settlements','tables','settings','recipes']) <> '{}'::jsonb then raise exception 'Unknown fields'; end if;
  foreach k in array array['products','orders','customers','inventory','suppliers','movements','chefs','staff','expenses','settlements','tables','recipes'] loop
   if jsonb_typeof(proposed->k) is distinct from 'array' then raise exception 'Invalid collection %',k; end if;
  end loop;
  if jsonb_typeof(proposed->'settings') is distinct from 'object' then raise exception 'Invalid settings'; end if;
 elsif r='Accountant' then
  if (proposed - 'expenses') <> '{}'::jsonb or jsonb_typeof(proposed->'expenses') is distinct from 'array' then raise exception 'Finance role may edit expenses only'; end if;
  proposed:=jsonb_set(s.payload,'{expenses}',proposed->'expenses');
 elsif r='Chef' then
  if (proposed - 'orders') <> '{}'::jsonb or jsonb_typeof(proposed->'orders') is distinct from 'array' then raise exception 'Chef may update order status only'; end if;
  nextorders:=proposed->'orders';
  if jsonb_array_length(nextorders)<>jsonb_array_length(s.payload->'orders') then raise exception 'Order count changed'; end if;
  for o in select value from jsonb_array_elements(nextorders) loop
   select value into prior from jsonb_array_elements(s.payload->'orders') where value->>'id'=o->>'id';
   if not found or (o-'status') is distinct from (prior-'status') then raise exception 'Order content changed'; end if;
   if o->>'status' is distinct from prior->>'status' and not ((prior->>'status'='Pending' and o->>'status'='Preparing') or (prior->>'status'='Preparing' and o->>'status'='Ready') or (prior->>'status'='Ready' and o->>'status'='Served')) then raise exception 'Invalid kitchen transition'; end if;
  end loop;
  if (select count(distinct value->>'id') from jsonb_array_elements(nextorders))<>jsonb_array_length(nextorders) then raise exception 'Duplicate order'; end if;
  proposed:=jsonb_set(s.payload,'{orders}',nextorders);
 else raise exception 'Cloud writes currently limited to Admin, Manager and Chef'; end if;
 if exists(select 1 from jsonb_array_elements(proposed->'expenses') x where coalesce(x->>'name','')='' or coalesce(x->>'date','') !~ '^\d{4}-\d{2}-\d{2}$' or (x->>'amount')::numeric is null or (x->>'amount')::numeric not between 0 and 1000000000 or (x->>'amount')::numeric<>round((x->>'amount')::numeric,2)) then raise exception 'Invalid expense'; end if;
 if (select coalesce(jsonb_agg(x order by x->>'id'),'[]'::jsonb) from jsonb_array_elements(proposed->'settlements') x where x->>'kind'='shift') is distinct from (select coalesce(jsonb_agg(x order by x->>'id'),'[]'::jsonb) from jsonb_array_elements(coalesce(s.payload->'settlements','[]'::jsonb)) x where x->>'kind'='shift') then raise exception 'Shift records can only be changed through pos_shift'; end if;
 n:=expected+1;
 insert into public.pos_shared(id,revision,payload) values('00000000-0000-0000-0000-000000000004',n,proposed) on conflict(id) do update set revision=excluded.revision,payload=excluded.payload,updated_at=now();
 return n;
end $$;
create or replace function public.pos_transaction(command jsonb) returns bigint
language plpgsql security definer set search_path='' as $$
declare
 r text:=public.pos_role(); cid uuid:=(command->>'id')::uuid; oid uuid:=(command->>'orderId')::uuid;
 b jsonb:=command->'body'; s public.pos_shared%rowtype; prior public.pos_commands%rowtype;
 p jsonb; item jsonb; prod jsonb; recipe jsonb; inv jsonb; o jsonb; items jsonb:='[]'; plan jsonb:='[]';
 needed jsonb:='{}'; k text; q numeric; qty numeric; price numeric; subtotal numeric:=0; reduction numeric; service numeric; total numeric; rate numeric; disc numeric; cost numeric:=0; linecost numeric; known boolean; recipe_count integer;
 tbl jsonb; c jsonb; parts jsonb; cash numeric; card numeric; qr numeric; idx integer; n bigint;
begin
 if r is null or r not in ('Admin','Manager','Cashier','Waiter') or cid is null or oid is null then raise exception 'Access denied' using errcode='42501'; end if;
 perform pg_catalog.pg_advisory_xact_lock(90404);
 select * into prior from public.pos_commands where id=cid;
 if found then
  if prior.actor<>auth.uid() or prior.request is distinct from command then raise exception 'Command ID collision'; end if;
  return prior.revision;
 end if;
 select * into s from public.pos_shared;
 if not found then raise exception 'Initialize cloud first'; end if;
 p:=s.payload;
 if command->>'kind'='create' then
  if cid<>oid or exists(select 1 from jsonb_array_elements(p->'orders') x where x->>'id'=oid::text) then raise exception 'Order ID collision'; end if;
  if jsonb_typeof(b->'items') is distinct from 'array' or jsonb_array_length(b->'items') not between 1 and 100 then raise exception 'Invalid items'; end if;
  if coalesce(b->>'type','') not in ('Dine In','Take Away','Delivery') then raise exception 'Invalid order type'; end if;
  if length(coalesce(b->>'comment',''))>1000 then raise exception 'Comment too long'; end if;
  if b->>'type'='Dine In' then
   select x into tbl from jsonb_array_elements(p->'tables') x where x->>'id'=b->>'table';
   if not found then raise exception 'Invalid table'; end if;
  elsif coalesce(b->>'table','')<>'' then raise exception 'Unexpected table'; end if;
  if coalesce(b->>'customer','')<>'' and not exists(select 1 from jsonb_array_elements(p->'customers') x where x->>'id'=b->>'customer') then raise exception 'Invalid customer'; end if;
  if coalesce(b->>'chef','')<>'' and not exists(select 1 from jsonb_array_elements(p->'chefs') x where x->>'id'=b->>'chef') then raise exception 'Invalid chef'; end if;
  for item in select value from jsonb_array_elements(b->'items') loop
   qty:=(item->>'qty')::numeric;
   if qty is null or qty<>trunc(qty) or qty not between 1 and 100 or coalesce(item->>'variant','') not in ('regular','large') then raise exception 'Invalid quantity or variant'; end if;
   select x into prod from jsonb_array_elements(p->'products') x where x->>'id'=item->>'id';
   if not found then raise exception 'Product unavailable'; end if;
   price:=(prod->>(item->>'variant'))::numeric;
   if price is null or price<=0 or price is distinct from (item->>'price')::numeric then raise exception 'Price changed'; end if;
   subtotal:=subtotal+price*qty;
   linecost:=0; known:=true; recipe_count:=0;
   for recipe in select x from jsonb_array_elements(p->'recipes') x where x->>'product'=prod->>'id' and x->>'variant'=item->>'variant' loop
    k:=recipe->>'inventory'; q:=(recipe->>'quantity')::numeric*qty;
    if k is null or q is null or q<=0 then raise exception 'Invalid recipe'; end if;
    select x into inv from jsonb_array_elements(p->'inventory') x where x->>'id'=k;
    if not found then raise exception 'Missing ingredient'; end if;
    recipe_count:=recipe_count+1; known:=known and coalesce((inv->>'cost')::numeric,0)>0; linecost:=linecost+q*coalesce((inv->>'cost')::numeric,0);
    needed:=jsonb_set(needed,array[k],to_jsonb(coalesce((needed->>k)::numeric,0)+q));
   end loop;
   items:=items||jsonb_build_array(jsonb_build_object('id',prod->>'id','name',prod->>'name','variant',item->>'variant','qty',qty,'price',price,'lineCost',round(linecost,2),'costKnown',known and recipe_count>0));
  end loop;
  disc:=coalesce((b->>'discount')::numeric,0); rate:=(p->'settings'->>'service')::numeric;
  if disc not between 0 and 100 or rate is null or rate not between 0 and 100 then raise exception 'Invalid billing rates'; end if;
  if r not in ('Admin','Manager') and (disc<>0 or coalesce((b->>'noService')::boolean,false)) then raise exception 'Discount/service override forbidden'; end if;
  if coalesce((b->>'noService')::boolean,false) then rate:=0; end if;
  subtotal:=round(subtotal,2); reduction:=round(subtotal*disc/100,2); service:=round((subtotal-reduction)*rate/100,2); total:=subtotal-reduction+service;
  if jsonb_build_object('subtotal',subtotal,'discount',reduction,'service',service,'total',total) is distinct from b->'expected' then raise exception 'Bill changed'; end if;
  for k,q in select key,value::numeric from jsonb_each_text(needed) loop
   select x, ord::integer-1 into inv,idx from jsonb_array_elements(p->'inventory') with ordinality as a(x,ord) where x->>'id'=k;
   if not found or (inv->>'quantity')::numeric is null or (inv->>'quantity')::numeric<q then raise exception 'Insufficient stock: %',k; end if;
   cost:=cost+q*coalesce((inv->>'cost')::numeric,0);
   plan:=plan||jsonb_build_array(jsonb_build_object('id',k,'quantity',q,'cost',coalesce((inv->>'cost')::numeric,0),'name',inv->>'name'));
   p:=jsonb_set(p,array['inventory',idx::text,'quantity'],to_jsonb(round((inv->>'quantity')::numeric-q,6)));
   p:=jsonb_set(p,'{movements}',jsonb_build_array(jsonb_build_object('id',gen_random_uuid(),'type','SALE','name',inv->>'name','quantity',q,'reference','ORD-'||oid::text))||(p->'movements'));
  end loop;
  o:=jsonb_build_object('id',oid,'number','ORD-'||oid::text,'date',now(),'clientDate',b->>'date','type',b->>'type','table',coalesce(b->>'table',''),'tableName',coalesce(tbl->>'name',''),'customer',coalesce(b->>'customer',''),'chef',coalesce(b->>'chef',''),'comment',coalesce(b->>'comment',''),'items',items,'stockPlan',plan,'recipeCost',round(cost,2),'status','Pending','createdBy',auth.uid())||(b->'expected');
  p:=jsonb_set(p,'{orders}',jsonb_build_array(o)||(p->'orders'));
  if tbl is not null then select ord::integer-1 into idx from jsonb_array_elements(p->'tables') with ordinality a(x,ord) where x->>'id'=tbl->>'id'; p:=jsonb_set(p,array['tables',idx::text,'status'],'"Occupied"'); end if;
 elsif command->>'kind'='pay' then
  if r='Waiter' then raise exception 'Payment forbidden' using errcode='42501'; end if;
  select x,ord::integer-1 into o,idx from jsonb_array_elements(p->'orders') with ordinality a(x,ord) where x->>'id'=oid::text;
  if not found or o->>'status' in ('Completed','Canceled') then raise exception 'Order unavailable or already paid'; end if;
  total:=(o->>'total')::numeric; parts:=b->'parts'; cash:=(parts->>'cash')::numeric; card:=(parts->>'card')::numeric; qr:=(parts->>'qr')::numeric;
  if total is distinct from (b->>'total')::numeric or cash is null or card is null or qr is null or least(cash,card,qr)<0 or cash<>round(cash,2) or card<>round(card,2) or qr<>round(qr,2) or cash+card+qr<>total then raise exception 'Payment mismatch'; end if;
  o:=o||jsonb_build_object('status','Completed','paymentParts',jsonb_build_object('cash',cash,'card',card,'qr',qr),'payment',concat_ws('+',case when cash>0 then 'cash' end,case when card>0 then 'card' end,case when qr>0 then 'qr' end),'paidBy',auth.uid(),'paidAt',clock_timestamp());
  p:=jsonb_set(p,array['orders',idx::text],o);
  select x,ord::integer-1 into c,idx from jsonb_array_elements(p->'customers') with ordinality a(x,ord) where x->>'id'=o->>'customer';
  if found then p:=jsonb_set(p,array['customers',idx::text,'points'],to_jsonb(coalesce((c->>'points')::numeric,0)+floor(total*coalesce((p->'settings'->>'points')::numeric,0)))); end if;
  if coalesce(o->>'table','')<>'' and not exists(select 1 from jsonb_array_elements(p->'orders') x where x->>'table'=o->>'table' and x->>'status' not in ('Completed','Canceled')) then
   select ord::integer-1 into idx from jsonb_array_elements(p->'tables') with ordinality a(x,ord) where x->>'id'=o->>'table'; if found then p:=jsonb_set(p,array['tables',idx::text,'status'],'"Available"'); end if;
  end if;
 else raise exception 'Unknown command'; end if;
 n:=s.revision+1;
 update public.pos_shared set payload=p,revision=n,updated_at=now() where id=s.id;
 insert into public.pos_commands(id,actor,request,revision) values(cid,auth.uid(),command,n);
 insert into public.audit_events(actor,entity,operation,entity_id) values(auth.uid(),'pos_commands',command->>'kind',oid);
 return n;
end $$;
create or replace function public.pos_shift(cash_amount numeric, expected_shift uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare r text:=public.pos_role(); s public.pos_shared%rowtype; p jsonb; a jsonb; idx integer; ts timestamptz; cash numeric; card numeric; qr numeric; expected numeric; email text;
begin
 if r is null or r not in ('Admin','Manager','Cashier') then raise exception 'Access denied' using errcode='42501'; end if;
 if cash_amount is null or cash_amount not between 0 and 1000000000 or cash_amount<>round(cash_amount,2) then raise exception 'Invalid amount'; end if;
 perform pg_catalog.pg_advisory_xact_lock(90404);
 ts:=clock_timestamp();
 select * into s from public.pos_shared; if not found then raise exception 'Initialize cloud first'; end if;
 p:=s.payload;
 select x, ord::integer-1 into a,idx from jsonb_array_elements(p->'settlements') with ordinality z(x,ord) where x->>'kind'='shift' and x->>'owner'=auth.uid()::text and x->>'closedAt' is null;
 if not found then
  if expected_shift is not null then raise exception 'Shift already closed or changed'; end if;
  select pr.email into email from public.profiles pr where pr.id=auth.uid();
  a:=jsonb_build_object('id',gen_random_uuid(),'kind','shift','owner',auth.uid(),'email',email,'opening',cash_amount,'openedAt',ts);
  p:=jsonb_set(p,'{settlements}',(p->'settlements')||jsonb_build_array(a));
 else
  if expected_shift is distinct from (a->>'id')::uuid then raise exception 'Shift already open or changed'; end if;
  select coalesce(sum((x->'paymentParts'->>'cash')::numeric),0),coalesce(sum((x->'paymentParts'->>'card')::numeric),0),coalesce(sum((x->'paymentParts'->>'qr')::numeric),0) into cash,card,qr from jsonb_array_elements(p->'orders') x where x->>'status'='Completed' and x->>'paidBy'=auth.uid()::text and (x->>'paidAt')::timestamptz >= (a->>'openedAt')::timestamptz and (x->>'paidAt')::timestamptz <= ts;
  expected:=(a->>'opening')::numeric+cash;
  a:=a||jsonb_build_object('closedAt',ts,'cash',cash,'card',card,'qr',qr,'expected',expected,'counted',cash_amount,'variance',cash_amount-expected);
  p:=jsonb_set(p,array['settlements',idx::text],a);
 end if;
 update public.pos_shared set payload=p,revision=s.revision+1,updated_at=ts where id=s.id;
 insert into public.audit_events(actor,entity,operation,entity_id) values(auth.uid(),'settlements',case when idx is null then 'open' else 'close' end,(a->>'id')::uuid);
 return a;
end $$;
revoke all on function public.pos_shift(numeric,uuid) from public,anon,authenticated;
grant execute on function public.pos_shift(numeric,uuid) to authenticated;
commit;
