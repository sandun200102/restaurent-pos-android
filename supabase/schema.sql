begin;
-- Run in a NEW Supabase project. Orders belong to the authenticated account.
create table if not exists public.orders (
 id uuid primary key, owner_id uuid not null references auth.users(id),
 payload jsonb not null, updated_at timestamptz not null default now()
);
alter table public.orders enable row level security;
drop policy if exists "owner read" on public.orders;
create policy "owner read" on public.orders for select to authenticated using (auth.uid() = owner_id);
drop policy if exists "owner insert" on public.orders;
create policy "owner insert" on public.orders for insert to authenticated with check (auth.uid() = owner_id);
drop policy if exists "owner update" on public.orders;
create policy "owner update" on public.orders for update to authenticated using (auth.uid() = owner_id) with check (auth.uid() = owner_id);
revoke all on public.orders from anon;
grant select, insert, update on public.orders to authenticated;

-- V0.3: profiles are provisioned by an administrator, never by public signup.
create table if not exists public.profiles (
 id uuid primary key references auth.users(id), email text not null unique,
 role text not null check(role in ('Admin','Manager','Cashier','Waiter','Chef','Accountant')),
 active boolean not null default true
);
alter table public.profiles enable row level security;
create or replace function public.pos_role() returns text language sql stable security definer set search_path = '' as $$
 select role from public.profiles where id=auth.uid() and active;
$$;
revoke all on function public.pos_role() from public;
grant execute on function public.pos_role() to authenticated;
drop policy if exists profile_read on public.profiles;
create policy profile_read on public.profiles for select to authenticated using (id=auth.uid() or public.pos_role()='Admin');
drop policy if exists profile_insert on public.profiles;
create policy profile_insert on public.profiles for insert to authenticated with check (public.pos_role()='Admin');
drop policy if exists profile_update on public.profiles;
create policy profile_update on public.profiles for update to authenticated using (public.pos_role()='Admin') with check (public.pos_role()='Admin' and (id<>auth.uid() or (role='Admin' and active)));
revoke all on public.profiles from anon;
grant select,insert,update on public.profiles to authenticated;
-- Restrict existing owner policies to active POS roles. Order payload is still client-authored.
drop policy if exists "owner read" on public.orders;
drop policy if exists "owner insert" on public.orders;
drop policy if exists "owner update" on public.orders;
drop policy if exists "owner read" on public.orders;
create policy "owner read" on public.orders for select to authenticated using (auth.uid()=owner_id and public.pos_role() is not null);
drop policy if exists "owner insert" on public.orders;
create policy "owner insert" on public.orders for insert to authenticated with check (auth.uid()=owner_id and public.pos_role() in ('Admin','Manager','Cashier','Waiter'));
drop policy if exists "owner update" on public.orders;
create policy "owner update" on public.orders for update to authenticated using (auth.uid()=owner_id and public.pos_role() in ('Admin','Manager','Cashier','Waiter','Chef')) with check (auth.uid()=owner_id and public.pos_role() in ('Admin','Manager','Cashier','Waiter','Chef'));
create table if not exists public.audit_events (
 id bigint generated always as identity primary key, happened_at timestamptz not null default now(), actor uuid, entity text not null, operation text not null, entity_id uuid
);
alter table public.audit_events enable row level security;
revoke all on public.audit_events from anon,authenticated;
grant select on public.audit_events to authenticated;
drop policy if exists audit_read on public.audit_events;
create policy audit_read on public.audit_events for select to authenticated using (public.pos_role() in ('Admin','Manager'));
create or replace function public.pos_audit() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.audit_events(actor,entity,operation,entity_id) values(auth.uid(),TG_TABLE_NAME,TG_OP,new.id);
 return new;
end; $$;
revoke all on function public.pos_audit() from public;
drop trigger if exists audit_profiles on public.profiles;
create trigger audit_profiles after insert or update on public.profiles for each row execute function public.pos_audit();
drop trigger if exists audit_orders on public.orders;
create trigger audit_orders after insert or update on public.orders for each row execute function public.pos_audit();
-- Bootstrap first administrator in SQL Editor, after creating Auth user:
-- insert into public.profiles(id,email,role) values ('AUTH-USER-UUID','admin@example.com','Admin');

commit;
