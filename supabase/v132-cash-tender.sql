-- V1.3.2: apply after v119-suppliers.sql; stop older clients and drain offline queues.
begin;
create or replace function public.pos_transaction(command jsonb) returns bigint
language plpgsql security definer set search_path='' as $$
declare
 r text:=public.pos_role(); cid uuid:=(command->>'id')::uuid; oid uuid:=(command->>'orderId')::uuid;
 b jsonb:=command->'body'; s public.pos_shared%rowtype; prior public.pos_commands%rowtype;
 p jsonb; item jsonb; prod jsonb; recipe jsonb; inv jsonb; o jsonb; items jsonb:='[]'; plan jsonb:='[]';
 needed jsonb:='{}'; k text; q numeric; qty numeric; price numeric; subtotal numeric:=0; reduction numeric; service numeric; total numeric; rate numeric; disc numeric; cost numeric:=0; linecost numeric; known boolean; recipe_count integer;
 tbl jsonb; c jsonb; parts jsonb; cash numeric; card numeric; qr numeric; tender numeric; idx integer; n bigint;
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
 if command->>'kind' in ('create','append') then
  if command->>'kind'='append' then
   select x into o from jsonb_array_elements(p->'orders') x where x->>'id'=oid::text;
   if not found or o->>'status' in ('Completed','Canceled','Cancelled') or o->'items' is distinct from b->'previousItems' or (o->>'total')::numeric is distinct from (b->>'previousTotal')::numeric or coalesce((o->>'discount')::numeric,0)<>0 then raise exception 'Order changed or unavailable'; end if;
   b:=b||jsonb_build_object('type',o->>'type','table',o->>'table','customer',o->>'customer','chef',o->>'chef','comment',o->>'comment','discount',0,'noService',coalesce((o->>'service')::numeric,0)=0);
  elsif cid<>oid or exists(select 1 from jsonb_array_elements(p->'orders') x where x->>'id'=oid::text) then raise exception 'Order ID collision'; end if;
  if jsonb_typeof(b->'items') is distinct from 'array' or jsonb_array_length(b->'items') not between 1 and 100 then raise exception 'Invalid items'; end if;
  if coalesce(b->>'type','') not in ('Dine In','Take Away','Delivery') then raise exception 'Invalid order type'; end if;
  if length(coalesce(b->>'comment',''))>1000 then raise exception 'Comment too long'; end if;
  if b->>'type'='Dine In' and coalesce(b->>'table','')<>'' then
   select x into tbl from jsonb_array_elements(p->'tables') x where x->>'id'=b->>'table';
   if not found then raise exception 'Invalid table'; end if;
  elsif coalesce(b->>'table','')<>'' then raise exception 'Unexpected table'; end if;
  if coalesce(b->>'customer','')<>'' and not exists(select 1 from jsonb_array_elements(p->'customers') x where x->>'id'=b->>'customer') then raise exception 'Invalid customer'; end if;
  if coalesce(b->>'chef','')<>'' and not exists(select 1 from jsonb_array_elements(p->'chefs') x where x->>'id'=b->>'chef') then raise exception 'Invalid chef'; end if;
  for item in select value from jsonb_array_elements(b->'items') loop
   qty:=(item->>'qty')::numeric;
   if qty is null or qty<>trunc(qty) or qty not between 1 and 100 or coalesce(item->>'variant','') !~ '^(small|regular|medium|large|family|size_[a-z0-9_]{1,40})$' then raise exception 'Invalid quantity or variant'; end if;
   select x into prod from jsonb_array_elements(p->'products') x where x->>'id'=item->>'id';
   if not found then raise exception 'Product unavailable'; end if;
   if prod->>'productMode'='Single' and item->>'variant'<>'regular' then raise exception 'Invalid single product portion'; end if;
   if prod->>'productType' in ('Pre-made','Resale') and (select count(*) from jsonb_array_elements(p->'recipes') x where x->>'product'=prod->>'id' and x->>'variant'=item->>'variant')<>1 then raise exception 'Finished stock link missing or invalid'; end if;
   price:=(prod->>(item->>'variant'))::numeric;
   if price is null or price<=0 or price is distinct from (item->>'price')::numeric then raise exception 'Price changed'; end if;
   if coalesce(item->'kitchenItem' = 'true'::jsonb,false) is distinct from coalesce(prod->'kitchenItem' = 'true'::jsonb,false) then raise exception 'Kitchen routing changed; review order'; end if;
   subtotal:=subtotal+price*qty;
   linecost:=0; known:=true; recipe_count:=0;
   for recipe in select x from jsonb_array_elements(p->'recipes') x where x->>'product'=prod->>'id' and x->>'variant'=item->>'variant' loop
    k:=recipe->>'inventory'; q:=(recipe->>'quantity')::numeric*qty;
    if k is null or q is null or q<=0 then raise exception 'Invalid recipe'; end if;
    select x into inv from jsonb_array_elements(p->'inventory') x where x->>'id'=k;
    if not found then raise exception 'Missing ingredient'; end if;
    if prod->>'productType' in ('Pre-made','Resale') and (k is distinct from ('fg:'||(prod->>'id')||':'||(item->>'variant')) or q<>qty or inv->'finished' is distinct from 'true'::jsonb) then raise exception 'Invalid finished stock link'; end if;
    if inv->'finished'='true'::jsonb and (coalesce(inv->>'expiry','') !~ '^\d{4}-\d{2}-\d{2}$' or (inv->>'expiry')::date < (now() at time zone 'Asia/Colombo')::date) then raise exception 'Expired finished stock'; end if;
    recipe_count:=recipe_count+1; known:=known and coalesce((inv->>'cost')::numeric,0)>0; linecost:=linecost+q*coalesce((inv->>'cost')::numeric,0);
    needed:=jsonb_set(needed,array[k],to_jsonb(coalesce((needed->>k)::numeric,0)+q));
   end loop;
   items:=items||jsonb_build_array(jsonb_build_object('id',prod->>'id','name',prod->>'name','kitchenItem',coalesce(prod->'kitchenItem' = 'true'::jsonb,false),'variant',item->>'variant','qty',qty,'price',price,'lineCost',round(linecost,2),'costKnown',known and recipe_count>0));
  end loop;
  disc:=coalesce((b->>'discount')::numeric,0); rate:=(p->'settings'->>'service')::numeric;
  if disc not between 0 and 100 or rate is null or rate not between 0 and 100 then raise exception 'Invalid billing rates'; end if;
  if command->>'kind'='create' and r not in ('Admin','Manager') and (disc<>0 or coalesce((b->>'noService')::boolean,false)) then raise exception 'Discount/service override forbidden'; end if;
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
  if command->>'kind'='append' then
   o:=o||jsonb_build_object('items',(o->'items')||items,'stockPlan',coalesce(o->'stockPlan','[]'::jsonb)||plan,'recipeCost',round(coalesce((o->>'recipeCost')::numeric,0)+cost,2),'subtotal',(o->>'subtotal')::numeric+subtotal,'discount',(o->>'discount')::numeric+reduction,'service',(o->>'service')::numeric+service,'total',(o->>'total')::numeric+total,'status',case when exists(select 1 from jsonb_array_elements(items) x where x->'kitchenItem'='true'::jsonb) then 'Pending' else o->>'status' end);
   select ord::integer-1 into idx from jsonb_array_elements(p->'orders') with ordinality a(x,ord) where x->>'id'=oid::text;
   p:=jsonb_set(p,array['orders',idx::text],o);
  else
  o:=jsonb_build_object('id',oid,'number','ORD-'||oid::text,'date',now(),'clientDate',b->>'date','type',b->>'type','table',coalesce(b->>'table',''),'tableName',coalesce(tbl->>'name',''),'customer',coalesce(b->>'customer',''),'chef',coalesce(b->>'chef',''),'comment',coalesce(b->>'comment',''),'items',items,'stockPlan',plan,'recipeCost',round(cost,2),'status','Pending','createdBy',auth.uid())||(b->'expected');
  p:=jsonb_set(p,'{orders}',jsonb_build_array(o)||(p->'orders')); end if;
  if tbl is not null then select ord::integer-1 into idx from jsonb_array_elements(p->'tables') with ordinality a(x,ord) where x->>'id'=tbl->>'id'; p:=jsonb_set(p,array['tables',idx::text,'status'],'"Occupied"'); end if;
 elsif command->>'kind'='pay' then
  if r='Waiter' then raise exception 'Payment forbidden' using errcode='42501'; end if;
  select x,ord::integer-1 into o,idx from jsonb_array_elements(p->'orders') with ordinality a(x,ord) where x->>'id'=oid::text;
  if not found or o->>'status' in ('Completed','Canceled') then raise exception 'Order unavailable or already paid'; end if;
  total:=(o->>'total')::numeric; parts:=b->'parts'; cash:=(parts->>'cash')::numeric; card:=(parts->>'card')::numeric; qr:=(parts->>'qr')::numeric;
  if total is distinct from (b->>'total')::numeric or cash is null or card is null or qr is null or least(cash,card,qr)<0 or cash<>round(cash,2) or card<>round(card,2) or qr<>round(qr,2) or cash+card+qr<>total then raise exception 'Payment mismatch'; end if;
  o:=o||jsonb_build_object('status','Completed','keepOpen',coalesce((b->>'keepOpen')::boolean,false),'paymentParts',jsonb_build_object('cash',cash,'card',card,'qr',qr),'payment',concat_ws('+',case when cash>0 then 'cash' end,case when card>0 then 'card' end,case when qr>0 then 'qr' end),'paidBy',auth.uid(),'paidAt',clock_timestamp());
  if b->>'cashTendered' is not null then
   tender:=(b->>'cashTendered')::numeric;
   if tender<cash or tender>1000000000000 or tender<>round(tender,2) then raise exception 'Invalid cash tendered'; end if;
   o:=o||jsonb_build_object('cashTendered',tender,'changeAmount',tender-cash);
  end if;
  p:=jsonb_set(p,array['orders',idx::text],o);
  select x,ord::integer-1 into c,idx from jsonb_array_elements(p->'customers') with ordinality a(x,ord) where x->>'id'=o->>'customer';
  if found then p:=jsonb_set(p,array['customers',idx::text,'points'],to_jsonb(coalesce((c->>'points')::numeric,0)+floor(total*coalesce((p->'settings'->>'points')::numeric,0)))); end if;
  if not coalesce((o->>'keepOpen')::boolean,false) and coalesce(o->>'table','')<>'' and not exists(select 1 from jsonb_array_elements(p->'orders') x where x->>'table'=o->>'table' and (x->>'status' not in ('Completed','Canceled') or coalesce((x->>'keepOpen')::boolean,false))) then
   select ord::integer-1 into idx from jsonb_array_elements(p->'tables') with ordinality a(x,ord) where x->>'id'=o->>'table'; if found then p:=jsonb_set(p,array['tables',idx::text,'status'],'"Available"'); end if;
  end if;
 elsif command->>'kind'='close' then
  if r='Waiter' then raise exception 'Payment forbidden' using errcode='42501'; end if;
  select x,ord::integer-1 into o,idx from jsonb_array_elements(p->'orders') with ordinality a(x,ord) where x->>'id'=oid::text;
  if not found or o->>'status'<>'Completed' or not coalesce((o->>'keepOpen')::boolean,false) then raise exception 'Paid open order unavailable'; end if;
  p:=jsonb_set(p,array['orders',idx::text,'keepOpen'],'false'::jsonb);
  if coalesce(o->>'table','')<>'' and not exists(select 1 from jsonb_array_elements(p->'orders') x where x->>'table'=o->>'table' and (x->>'status' not in ('Completed','Canceled') or coalesce((x->>'keepOpen')::boolean,false))) then
   select ord::integer-1 into idx from jsonb_array_elements(p->'tables') with ordinality a(x,ord) where x->>'id'=o->>'table'; if found then p:=jsonb_set(p,array['tables',idx::text,'status'],'"Available"'); end if;
  end if;
 else raise exception 'Unknown command'; end if;
 n:=s.revision+1;
 update public.pos_shared set payload=p,revision=n,updated_at=now() where id=s.id;
 insert into public.pos_commands(id,actor,request,revision) values(cid,auth.uid(),command,n);
 insert into public.audit_events(actor,entity,operation,entity_id) values(auth.uid(),'pos_commands',command->>'kind',oid);
 return n;
end $$;


revoke all on function public.pos_transaction(jsonb) from public,anon;
grant execute on function public.pos_transaction(jsonb) to authenticated;
commit;
