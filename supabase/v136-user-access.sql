-- Run after v134-hr.sql. Null preserves the existing role defaults.
begin;
alter table public.profiles add column if not exists permissions jsonb;
alter table public.profiles drop constraint if exists pos_permissions_array;
alter table public.profiles add constraint pos_permissions_array check (permissions is null or jsonb_typeof(permissions)='array');
-- Existing RLS restricts profile updates to Admin and own-profile reads to the user.
commit;
