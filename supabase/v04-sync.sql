-- Apply after V0.3 fixed schema. Existing owner-only orders are NOT imported.
begin;
create table if not exists public.pos_shared (
 id uuid primary key default '00000000-0000-0000-0000-000000000004',
 revision bigint not null default 1,
 payload jsonb not null,
 updated_at timestamptz not null default now(),
 check(id='00000000-0000-0000-0000-000000000004')
);
alter table public.pos_shared enable row level security;
revoke all on public.pos_shared from anon, authenticated;
grant select on public.pos_shared to authenticated;
drop policy if exists shared_read on public.pos_shared;
create policy shared_read on public.pos_shared for select to authenticated using (public.pos_role() in ('Admin','Manager'));
-- Restricted roles receive only the order/menu projections, not finance or staff data.
create or replace function public.pos_pull() returns jsonb language plpgsql security definer set search_path='' as $$
declare r text:=public.pos_role(); s public.pos_shared%rowtype; p jsonb;
begin
 if r is null then raise exception 'Access denied'; end if;
 select * into s from public.pos_shared;
 if not found then return null; end if;
 p:=s.payload;
 if r not in ('Admin','Manager') then
   if r='Chef' then p:=jsonb_build_object('orders',p->'orders');
   elsif r='Accountant' then p:=jsonb_build_object('orders',p->'orders','expenses',p->'expenses','settlements',p->'settlements');
   else p:=jsonb_build_object('orders',p->'orders','products',p->'products','tables',p->'tables','customers',p->'customers','chefs',p->'chefs','settings',p->'settings'); end if;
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
 n:=expected+1;
 insert into public.pos_shared(id,revision,payload) values('00000000-0000-0000-0000-000000000004',n,proposed) on conflict(id) do update set revision=excluded.revision,payload=excluded.payload,updated_at=now();
 return n;
end $$;
revoke all on function public.pos_pull() from public;
revoke all on function public.pos_commit(bigint,jsonb) from public;
grant execute on function public.pos_pull() to authenticated;
grant execute on function public.pos_commit(bigint,jsonb) to authenticated;
drop trigger if exists audit_shared on public.pos_shared;
create trigger audit_shared after insert or update on public.pos_shared for each row execute function public.pos_audit();
-- Realtime signal contains only revision, not confidential snapshot.
create table if not exists public.pos_signal(id integer primary key check(id=1), revision bigint not null);
alter table public.pos_signal enable row level security;
revoke all on public.pos_signal from anon,authenticated;
grant select on public.pos_signal to authenticated;
drop policy if exists signal_read on public.pos_signal;
create policy signal_read on public.pos_signal for select to authenticated using(public.pos_role() is not null);
create or replace function public.pos_signal_update() returns trigger language plpgsql security definer set search_path='' as $$ begin insert into public.pos_signal values(1,new.revision) on conflict(id) do update set revision=excluded.revision; return new; end $$;
revoke all on function public.pos_signal_update() from public;
drop trigger if exists signal_shared on public.pos_shared;
create trigger signal_shared after insert or update on public.pos_shared for each row execute function public.pos_signal_update();
do $$ begin if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='pos_signal') then alter publication supabase_realtime add table public.pos_signal; end if; end $$;
-- Disable old client write path (old app versions cannot upload).
revoke insert,update on public.orders from authenticated;
commit;
