-- 005: allow tenants to attach and view photos on tickets for their own unit.
-- Ticket photo storage paths are '<property_id>/<unit_id>/<uuid>.<ext>', so
-- foldername[1] = property_id and foldername[2] = unit_id.

drop policy if exists "ticket_photos_storage_select" on storage.objects;
create policy "ticket_photos_storage_select"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'ticket-photos'
    and (
      public.is_property_member((storage.foldername(name))[1]::uuid)
      or public.is_tenant_of_unit((storage.foldername(name))[2]::uuid)
    )
  );

drop policy if exists "ticket_photos_storage_insert" on storage.objects;
create policy "ticket_photos_storage_insert"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'ticket-photos'
    and (
      public.is_property_member((storage.foldername(name))[1]::uuid)
      or public.is_tenant_of_unit((storage.foldername(name))[2]::uuid)
    )
  );
