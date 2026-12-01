begin;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values ('product-images','product-images',true,5242880,array['image/jpeg','image/png','image/webp']) on conflict(id) do update set public=true,file_size_limit=5242880,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists royal_product_upload on storage.objects;
do $$
begin
 if to_regprocedure('public.pos_has(text)') is null then
  create policy royal_product_upload on storage.objects for insert to authenticated
   with check (bucket_id='product-images' and public.pos_role() in ('Admin','Manager'));
 else
  create policy royal_product_upload on storage.objects for insert to authenticated
   with check (bucket_id='product-images' and public.pos_has('edit:Products'));
 end if;
end $$;
commit;
