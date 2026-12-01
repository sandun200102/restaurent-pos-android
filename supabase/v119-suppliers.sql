begin;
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
  if (proposed - array['products','orders','customers','inventory','movements','chefs','staff','expenses','settlements','tables','settings','recipes']) <> '{}'::jsonb then raise exception 'Unknown fields'; end if;
  foreach k in array array['products','orders','customers','inventory','movements','chefs','staff','expenses','settlements','tables','recipes'] loop
   if jsonb_typeof(proposed->k) is distinct from 'array' then raise exception 'Invalid collection %',k; end if;
  end loop;
  if jsonb_typeof(proposed->'settings') is distinct from 'object' then raise exception 'Invalid settings'; end if;
  if s.payload->'settings' ? 'supplierDirectory' and not (proposed->'settings' ? 'supplierDirectory') then raise exception 'Supplier directory upgrade required'; end if;
  if proposed->'settings' ? 'supplierDirectory' then
   if jsonb_typeof(proposed->'settings'->'supplierDirectory') is distinct from 'array' then raise exception 'Invalid supplier directory'; end if;
   if exists(select 1 from jsonb_array_elements(proposed->'settings'->'supplierDirectory') x where jsonb_typeof(x) is distinct from 'object' or coalesce(x->>'id','')='' or coalesce(trim(x->>'name'),'')='' or length(x->>'name')>150 or jsonb_typeof(x->'active') is distinct from 'boolean' or jsonb_typeof(x->'creditLimit') is distinct from 'number' or (x->>'creditLimit')::numeric<0) then raise exception 'Invalid supplier record'; end if;
   if exists(select 1 from jsonb_array_elements(proposed->'settings'->'supplierDirectory') x group by x->>'id' having count(*)>1) or exists(select 1 from jsonb_array_elements(proposed->'settings'->'supplierDirectory') x group by lower(trim(x->>'name')) having count(*)>1) then raise exception 'Duplicate supplier'; end if;
  end if;
  if exists(select 1 from jsonb_array_elements(proposed->'movements') m where m->'purchase' ? 'supplierId' and not exists(select 1 from jsonb_array_elements(coalesce(proposed->'settings'->'supplierDirectory','[]'::jsonb)) x where x->>'id'=m->'purchase'->>'supplierId')) then raise exception 'Missing linked supplier'; end if;
  if s.payload->'settings' ? 'masters' and not (proposed->'settings' ? 'masters') then raise exception 'Catalog upgrade required'; end if;
  if proposed->'settings' ? 'masters' then
   if jsonb_typeof(proposed->'settings'->'masters') is distinct from 'array' then raise exception 'Invalid catalog records'; end if;
   if exists(select 1 from jsonb_array_elements(proposed->'settings'->'masters') x where jsonb_typeof(x) <> 'object' or coalesce(x->>'kind','') not in ('category','subcategory','brand','uom') or coalesce(trim(x->>'name'),'')='' or length(x->>'name')>100 or coalesce(x->>'id','')='' or jsonb_typeof(x->'active') is distinct from 'boolean' or coalesce(x->>'order','') !~ '^[0-9]{1,4}$') then raise exception 'Invalid catalog record'; end if;
   if exists(select 1 from jsonb_array_elements(proposed->'settings'->'masters') x where x ? 'productTypes' and (jsonb_typeof(x->'productTypes') is distinct from 'array' or x->'productTypes' = '[]'::jsonb or not ('["Made to Order","Pre-made","Resale"]'::jsonb @> (x->'productTypes')))) then raise exception 'Invalid catalog product types'; end if;
   if exists(select 1 from jsonb_array_elements(proposed->'settings'->'masters') x group by x->>'id' having count(*)>1) or exists(select 1 from jsonb_array_elements(proposed->'settings'->'masters') x group by x->>'kind',lower(trim(x->>'name')),lower(coalesce(x->>'parent','')) having count(*)>1) then raise exception 'Duplicate catalog record'; end if;
   if exists(select 1 from jsonb_array_elements(proposed->'settings'->'masters') x where x->>'kind'='subcategory' and not exists(select 1 from jsonb_array_elements(proposed->'settings'->'masters') y where y->>'kind'='category' and y->>'name'=x->>'parent')) then raise exception 'Invalid parent category'; end if;
  end if;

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
 -- Preserve paid and canceled orders and prevent snapshot-created orders.
 if exists(select 1 from jsonb_array_elements(proposed->'orders') x where coalesce(x->>'id','')='') or (select count(distinct x->>'id') from jsonb_array_elements(proposed->'orders') x)<>jsonb_array_length(proposed->'orders') then raise exception 'Duplicate or invalid order ID'; end if;
 if s.id is null then
  if jsonb_array_length(proposed->'orders')<>0 then raise exception 'Initialize with no orders'; end if;
 else
  if jsonb_array_length(proposed->'orders')<>jsonb_array_length(s.payload->'orders') then raise exception 'Use transaction RPC for new orders'; end if;
  for o in select value from jsonb_array_elements(proposed->'orders') loop
   select value into prior from jsonb_array_elements(s.payload->'orders') where value->>'id'=o->>'id';
   if not found then raise exception 'Unknown order'; end if;
   if prior->>'status' in ('Completed','Canceled') then
    if o is distinct from prior then raise exception 'Finalized order is immutable'; end if;
   else
    if (o-'status') is distinct from (prior-'status') then raise exception 'Order content is immutable'; end if;
    if o->>'status' is distinct from prior->>'status' and not ((prior->>'status'='Pending' and o->>'status'='Preparing') or (prior->>'status'='Preparing' and o->>'status'='Ready') or (prior->>'status'='Ready' and o->>'status'='Served') or (r in ('Admin','Manager') and o->>'status'='Canceled')) then raise exception 'Invalid status transition'; end if;
   end if;
  end loop;
 end if;
 if exists(select 1 from jsonb_array_elements(proposed->'products') x where coalesce(x->>'id','')='' or coalesce(trim(x->>'sku'),'')='') then raise exception 'Product ID and SKU required'; end if;
 if exists(select 1 from jsonb_array_elements(proposed->'products') x group by x->>'id' having count(*)>1) or exists(select 1 from jsonb_array_elements(proposed->'products') x group by lower(trim(x->>'sku')) having count(*)>1) or exists(select 1 from jsonb_array_elements(proposed->'products') x where coalesce(trim(x->>'barcode'),'')<>'' group by lower(trim(x->>'barcode')) having count(*)>1) then raise exception 'Duplicate catalog ID, SKU or barcode'; end if;
 if exists(select 1 from jsonb_array_elements(proposed->'movements') x where x->>'type'='GIN') then raise exception 'Retired stock operation'; end if;
 if exists(select 1 from jsonb_array_elements(proposed->'movements') x where x ? 'purchase' and (
  x->>'type' is distinct from 'FINISHED_GRN' or jsonb_typeof(x->'purchase') is distinct from 'object' or
  coalesce(trim(x->'purchase'->>'supplier'),'')='' or length(x->'purchase'->>'supplier')>150 or
  coalesce(x->'purchase'->>'method','') not in ('Cash','Credit','Cash + Credit','Card') or
  jsonb_typeof(x->'purchase'->'cash') is distinct from 'number' or jsonb_typeof(x->'purchase'->'card') is distinct from 'number' or jsonb_typeof(x->'purchase'->'credit') is distinct from 'number' or jsonb_typeof(x->'cost') is distinct from 'number' or
  (x->'purchase'->>'cash')::numeric<0 or (x->'purchase'->>'card')::numeric<0 or (x->'purchase'->>'credit')::numeric<0 or
  (x->'purchase'->>'cash')::numeric+(x->'purchase'->>'card')::numeric+(x->'purchase'->>'credit')::numeric<>(x->>'cost')::numeric or
  case x->'purchase'->>'method' when 'Cash' then (x->'purchase'->>'cash')::numeric<>(x->>'cost')::numeric when 'Card' then (x->'purchase'->>'card')::numeric<>(x->>'cost')::numeric when 'Credit' then (x->'purchase'->>'credit')::numeric<>(x->>'cost')::numeric else (x->'purchase'->>'cash')::numeric<=0 or (x->'purchase'->>'credit')::numeric<=0 or (x->'purchase'->>'card')::numeric<>0 end
 )) then raise exception 'Invalid supplier purchase payment'; end if;
 n:=expected+1;
 insert into public.pos_shared(id,revision,payload) values('00000000-0000-0000-0000-000000000004',n,proposed) on conflict(id) do update set revision=excluded.revision,payload=excluded.payload,updated_at=now();
 return n;
end $$;
revoke all on function public.pos_commit(bigint,jsonb) from public,anon;
grant execute on function public.pos_commit(bigint,jsonb) to authenticated;
commit;
