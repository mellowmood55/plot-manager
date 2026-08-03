-- 007: enable Supabase Realtime for the tables the app subscribes to.
-- Idempotent: skips tables already in the publication.

do $$
declare
  t text;
  tables text[] := array[
    'units',
    'tenancies',
    'tenants',
    'rent_invoices',
    'payments',
    'payment_submissions',
    'maintenance_tickets',
    'announcements',
    'notifications'
  ];
begin
  foreach t in array tables loop
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception
      when duplicate_object then null;
      when undefined_object then null;
    end;
  end loop;
end $$;
