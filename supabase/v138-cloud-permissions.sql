-- Apply after v136 and the existing POS migrations, before using the updated client.
begin;
grant select, insert on table public.profiles to service_role;

create or replace function public.pos_has(permission text) returns boolean
language sql stable security definer set search_path='' as $$
 select coalesce((select case when pr.role='Admin' then true
   when pr.permissions is not null then pr.permissions ? permission
   else case pr.role
   when 'Manager' then permission = any(array['My Dashboard','Home','Menu','Orders','KOT Board','Customers','Products','Stock','Tables','Config','Supplier Management','Catalog Management','Inventory','Recipes','Reports','Expenses','Settlements','Audit Logs','Printer Settings','place','pay','print','status','cancel','discount','export','edit:Products','edit:Customers','edit:Tables','edit:Inventory','edit:Expenses'])
   when 'Cashier' then permission = any(array['My Dashboard','Home','Menu','Orders','Customers','Settlements','place','pay','print','edit:Customers'])
   when 'Waiter' then permission = any(array['My Dashboard','Menu','Orders','place','print'])
   when 'Chef' then permission = any(array['My Dashboard','KOT Board','status'])
   when 'Accountant' then permission = any(array['My Dashboard','Home','Reports','Expenses','Settlements','export','edit:Expenses'])
   else false end end
 from public.profiles pr where pr.id=auth.uid() and pr.active),false)
$$;
revoke all on function public.pos_has(text) from public,anon;
grant execute on function public.pos_has(text) to authenticated;

create or replace function public.pos_finished_links_only(old_rows jsonb, new_rows jsonb, products jsonb, collection text)
returns boolean language sql immutable set search_path='' as $$
 select jsonb_typeof(new_rows)='array'
 and new_rows @> coalesce(old_rows,'[]'::jsonb)
 and not exists(
  select 1 from jsonb_array_elements(new_rows) as entry(row)
  where not coalesce(old_rows,'[]'::jsonb) @> jsonb_build_array(row)
    and not exists(
     select 1 from jsonb_array_elements(products) as item(product)
     where product->>'productType' in ('Resale','Pre-made') and (
      (collection='inventory' and row->'finished'='true'::jsonb
       and row->'quantity'='0'::jsonb and row->'cost'='0'::jsonb
       and row->>'id' like ('fg:'||(product->>'id')||':%'))
      or (collection='recipes' and row->'finished'='true'::jsonb
       and row->'quantity'='1'::jsonb and row->>'product'=product->>'id'
       and row->>'inventory'=('fg:'||(product->>'id')||':'||(row->>'variant')))
     )
    )
 )
$$;
revoke all on function public.pos_finished_links_only(jsonb,jsonb,jsonb,text) from public,anon,authenticated;

create or replace function public.pos_pull() returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 worker text:=public.pos_role();
 snapshot public.pos_shared%rowtype;
 payload jsonb;
 visible jsonb;
 has_override boolean;
begin
 if worker is null then raise exception 'Access denied' using errcode='42501'; end if;
 select * into snapshot from public.pos_shared;
 if not found then return null; end if;
 select permissions is not null into has_override from public.profiles where id=auth.uid();
 payload:=snapshot.payload;
 if worker='Admin' or (worker='Manager' and not has_override) then
  return jsonb_build_object('revision',snapshot.revision,'payload',payload);
 end if;
 select coalesce(jsonb_object_agg(key,value),'{}'::jsonb) into visible
 from jsonb_each(payload)
 where case key
  when 'orders' then public.pos_has('Orders') or public.pos_has('Menu') or public.pos_has('KOT Board') or public.pos_has('Reports') or public.pos_has('Home') or public.pos_has('Tables') or public.pos_has('Settlements')
  when 'products' then public.pos_has('Products') or public.pos_has('edit:Products') or public.pos_has('Menu') or public.pos_has('Orders') or public.pos_has('Stock') or public.pos_has('Recipes') or public.pos_has('Catalog Management')
  when 'inventory' then public.pos_has('Inventory') or public.pos_has('edit:Inventory') or public.pos_has('Stock') or public.pos_has('Recipes') or public.pos_has('Reports') or public.pos_has('edit:Products')
  when 'movements' then public.pos_has('Stock') or public.pos_has('Reports') or public.pos_has('Supplier Management')
  when 'recipes' then public.pos_has('Recipes') or public.pos_has('Stock') or public.pos_has('edit:Products')
  when 'customers' then public.pos_has('Customers') or public.pos_has('edit:Customers') or public.pos_has('Menu') or public.pos_has('Orders')
  when 'tables' then public.pos_has('Tables') or public.pos_has('edit:Tables') or public.pos_has('Menu') or public.pos_has('Orders')
  when 'expenses' then public.pos_has('Expenses') or public.pos_has('Reports') or public.pos_has('edit:Expenses') or public.pos_has('Home')
  when 'settlements' then public.pos_has('Settlements') or public.pos_has('Reports')
  when 'settings' then public.pos_has('Settings') or public.pos_has('Printer Settings') or public.pos_has('Menu') or public.pos_has('Orders') or public.pos_has('KOT Board') or public.pos_has('Stock') or public.pos_has('Products') or public.pos_has('edit:Products') or public.pos_has('Catalog Management') or public.pos_has('Supplier Management') or public.pos_has('Reports')
  else false end;
 if visible ? 'settings' and not (public.pos_has('Supplier Management') or public.pos_has('Stock') or public.pos_has('Reports')) then
  visible:=jsonb_set(visible,'{settings}',(visible->'settings')-'supplierDirectory');
 end if;
 if visible ? 'settlements' and not public.pos_has('Reports') then
  visible:=jsonb_set(visible,'{settlements}',coalesce((select jsonb_agg(row)
   from jsonb_array_elements(visible->'settlements') as entry(row)
   where row->>'kind'='shift' and row->>'owner'=auth.uid()::text),'[]'::jsonb));
 end if;
 return jsonb_build_object('revision',snapshot.revision,'payload',visible);
end $$;
revoke all on function public.pos_pull() from public,anon;
grant execute on function public.pos_pull() to authenticated;

-- Direct table reads must follow the same authorization as the snapshot RPC.
drop policy if exists shared_read on public.pos_shared;
create policy shared_read on public.pos_shared for select to authenticated using (public.pos_role()='Admin');
drop policy if exists audit_read on public.audit_events;
create policy audit_read on public.audit_events for select to authenticated using (public.pos_has('Audit Logs'));

drop policy if exists royal_product_upload on storage.objects;
create policy royal_product_upload on storage.objects for insert to authenticated
with check (bucket_id='product-images' and public.pos_has('edit:Products'));

create or replace function public.pos_hr_directory() returns table(id uuid,email text)
language sql stable security definer set search_path='' as $$
 select p.id,p.email from public.profiles p where public.pos_has('HR')
$$;
revoke all on function public.pos_hr_directory() from public,anon;
grant execute on function public.pos_hr_directory() to authenticated;

drop policy if exists hr_profile_read on public.pos_hr_profiles;
create policy hr_profile_read on public.pos_hr_profiles for select to authenticated
using (public.pos_has('HR') or (public.pos_has('My Dashboard') and owner=auth.uid()));
drop policy if exists hr_profile_write on public.pos_hr_profiles;
create policy hr_profile_write on public.pos_hr_profiles for all to authenticated
using (public.pos_has('HR')) with check (public.pos_has('HR'));
drop policy if exists hr_record_read on public.pos_hr_records;
create policy hr_record_read on public.pos_hr_records for select to authenticated
using (public.pos_has('HR') or (public.pos_has('My Dashboard') and owner=auth.uid()));
drop policy if exists hr_record_insert on public.pos_hr_records;
create policy hr_record_insert on public.pos_hr_records for insert to authenticated
with check (public.pos_has('HR') or (public.pos_has('My Dashboard') and owner=auth.uid()
 and not approved and kind in ('attendance','overtime') and date=(now() at time zone 'Asia/Colombo')::date));
drop policy if exists hr_record_update on public.pos_hr_records;
create policy hr_record_update on public.pos_hr_records for update to authenticated
using (public.pos_has('HR')) with check (public.pos_has('HR'));
create or replace function public.pos_commit(expected bigint, proposed jsonb) returns bigint language plpgsql security definer set search_path='' as $$
declare r text:=public.pos_role(); s public.pos_shared%rowtype; n bigint; k text; o jsonb; prior jsonb; line jsonb; stock_index integer;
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
 if s.id is not null then
  if (proposed - array['products','orders','customers','inventory','movements','chefs','staff','expenses','settlements','tables','settings','recipes']) <> '{}'::jsonb then raise exception 'Unknown fields'; end if;
  if proposed ? 'settings' then
   if jsonb_typeof(proposed->'settings') is distinct from 'object' then raise exception 'Invalid settings'; end if;
   proposed:=jsonb_set(proposed,'{settings}',(s.payload->'settings')||(proposed->'settings'));
  end if;
  proposed:=s.payload||proposed;
  if r<>'Admin' then
   for k in select key from jsonb_each(proposed) loop
    if proposed->k is not distinct from s.payload->k then continue; end if;
    if not (case k
      when 'orders' then public.pos_has('status') or public.pos_has('cancel')
      when 'products' then public.pos_has('edit:Products')
      when 'customers' then public.pos_has('edit:Customers')
      when 'inventory' then public.pos_has('Stock') or public.pos_has('edit:Inventory')
      when 'movements' then public.pos_has('Stock')
      when 'recipes' then public.pos_has('Recipes')
      when 'expenses' then public.pos_has('edit:Expenses')
      when 'tables' then public.pos_has('edit:Tables')
      when 'settings' then true
      else false end) then
      -- The product editor creates finished-product inventory and recipe links.
      if not (k in ('inventory','recipes') and public.pos_has('edit:Products')
          and public.pos_finished_links_only(s.payload->k,proposed->k,proposed->'products',k)) then
        raise exception 'Permission required to change %',k using errcode='42501';
      end if;
    end if;
   end loop;
   for k in select key from jsonb_each(proposed->'settings') loop
    if proposed->'settings'->k is not distinct from s.payload->'settings'->k then continue; end if;
    if not (case k when 'masters' then public.pos_has('Catalog Management') or public.pos_has('edit:Products')
      when 'supplierDirectory' then public.pos_has('Supplier Management')
      when 'shopName' then public.pos_has('Settings') or public.pos_has('Printer Settings')
      when 'shopPhone' then public.pos_has('Printer Settings')
      when 'shopAddress' then public.pos_has('Printer Settings')
      when 'designCompany' then public.pos_has('Printer Settings')
      else public.pos_has('Settings') end) then
      raise exception 'Permission required to change setting %',k using errcode='42501';
    end if;
   end loop;
  end if;
 end if;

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
    if o->>'status' is distinct from prior->>'status' and not ((public.pos_has('status') and ((prior->>'status'='Pending' and o->>'status'='Preparing') or (prior->>'status'='Preparing' and o->>'status'='Ready') or (prior->>'status'='Ready' and o->>'status'='Served'))) or (public.pos_has('cancel') and o->>'status'='Canceled')) then raise exception 'Invalid status transition'; end if;
    if o->>'status'='Canceled' and prior->>'status'<>'Canceled' then
     for line in select value from jsonb_array_elements(coalesce(prior->'stockPlan','[]'::jsonb)) loop
      select ord::integer-1 into stock_index from jsonb_array_elements(proposed->'inventory') with ordinality a(entry,ord)
       where entry->>'id'=line->>'id';
      if not found then raise exception 'Missing inventory item'; end if;
      proposed:=jsonb_set(proposed,array['inventory',stock_index::text,'quantity'],
       to_jsonb(round((proposed->'inventory'->stock_index->>'quantity')::numeric+(line->>'quantity')::numeric,6)));
      proposed:=jsonb_set(proposed,'{movements}',jsonb_build_array(jsonb_build_object(
       'id',gen_random_uuid(),'type','RETURN','name',line->>'name','quantity',line->'quantity','reference',prior->>'number'))||(proposed->'movements'));
     end loop;
     if coalesce(prior->>'table','')<>'' and not exists(
      select 1 from jsonb_array_elements(proposed->'orders') as entry(row)
       where row->>'table'=prior->>'table' and
        (row->>'status' not in ('Completed','Canceled') or coalesce((row->>'keepOpen')::boolean,false))
     ) then
      select ord::integer-1 into stock_index from jsonb_array_elements(proposed->'tables') with ordinality a(entry,ord)
        where entry->>'id'=prior->>'table';
      if found then proposed:=jsonb_set(proposed,array['tables',stock_index::text,'status'],'"Available"'); end if;
     end if;
    end if;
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
create or replace function public.pos_transaction(command jsonb) returns bigint
language plpgsql security definer set search_path='' as $$
declare
 r text:=public.pos_role(); cid uuid:=(command->>'id')::uuid; oid uuid:=(command->>'orderId')::uuid;
 b jsonb:=command->'body'; s public.pos_shared%rowtype; prior public.pos_commands%rowtype;
 p jsonb; item jsonb; prod jsonb; recipe jsonb; inv jsonb; o jsonb; items jsonb:='[]'; plan jsonb:='[]';
 needed jsonb:='{}'; k text; q numeric; qty numeric; price numeric; subtotal numeric:=0; reduction numeric; service numeric; total numeric; rate numeric; disc numeric; cost numeric:=0; linecost numeric; known boolean; recipe_count integer;
 tbl jsonb; c jsonb; parts jsonb; cash numeric; card numeric; qr numeric; tender numeric; idx integer; n bigint;
begin
 if r is null or cid is null or oid is null or not (case command->>'kind' when 'create' then public.pos_has('place') when 'append' then public.pos_has('place') when 'pay' then public.pos_has('pay') when 'close' then public.pos_has('pay') else false end) then raise exception 'Access denied' using errcode='42501'; end if;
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
  if command->>'kind'='create' and not public.pos_has('discount') and (disc<>0 or coalesce((b->>'noService')::boolean,false)) then raise exception 'Discount/service override forbidden'; end if;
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
create or replace function public.pos_shift(cash_amount numeric, expected_shift uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare r text:=public.pos_role(); s public.pos_shared%rowtype; p jsonb; a jsonb; idx integer; ts timestamptz; cash numeric; card numeric; qr numeric; expected numeric; email text;
begin
 if not public.pos_has('Settlements') or (r not in ('Admin','Manager','Cashier') and not exists (select 1 from public.profiles where id=auth.uid() and permissions is not null)) then raise exception 'Access denied' using errcode='42501'; end if;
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
