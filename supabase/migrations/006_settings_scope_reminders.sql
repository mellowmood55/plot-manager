-- 006: property rent-reminder settings, maintenance ticket scope (unit vs common),
-- and an owner-triggered in-app rent reminder function.

-- ---------------------------------------------------------------------------
-- Property settings: which day of the month to remind tenants
-- ---------------------------------------------------------------------------
alter table public.properties
  add column if not exists rent_reminder_day int not null default 5;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'properties_reminder_day_check'
  ) then
    alter table public.properties
      add constraint properties_reminder_day_check
      check (rent_reminder_day between 1 and 28);
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Maintenance scope: 'unit' (default) or 'common' (property/common area).
-- Common-area tickets have no unit, so unit_id becomes nullable.
-- ---------------------------------------------------------------------------
alter table public.maintenance_tickets
  add column if not exists scope text not null default 'unit';

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'maintenance_tickets_scope_check'
  ) then
    alter table public.maintenance_tickets
      add constraint maintenance_tickets_scope_check
      check (scope in ('unit', 'common'));
  end if;
end $$;

alter table public.maintenance_tickets
  alter column unit_id drop not null;

-- Tenants may only create unit-scoped tickets for their own unit; common-area
-- tickets are landlord/member only.
drop policy if exists "tickets_insert" on public.maintenance_tickets;
create policy "tickets_insert"
  on public.maintenance_tickets for insert to authenticated
  with check (
    (scope = 'common' and public.is_property_member(property_id))
    or (
      scope = 'unit'
      and unit_id is not null
      and (
        public.is_property_member(property_id)
        or public.is_tenant_of_unit(unit_id)
      )
    )
  );

-- ---------------------------------------------------------------------------
-- Owner-triggered rent reminders -> in-app notifications for active tenants.
-- Dedupes per (tenant, property, YYYY-MM) via the encoded period in the body.
-- ---------------------------------------------------------------------------
create or replace function public.send_rent_reminders(
  p_property_id uuid,
  p_year int,
  p_month int
)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  cnt int := 0;
  rec record;
  pname text;
  period text := p_year::text || '-' || lpad(p_month::text, 2, '0');
begin
  if not public.owns_property(p_property_id) then
    raise exception 'Not authorized for this property';
  end if;

  select name into pname from public.properties where id = p_property_id;

  for rec in
    select distinct tn.user_id, u.code as unit_code
    from public.tenancies ty
    join public.tenants tn on tn.id = ty.tenant_id
    join public.units u on u.id = ty.unit_id
    where ty.is_active = true
      and u.property_id = p_property_id
      and tn.user_id is not null
  loop
    if exists (
      select 1 from public.notifications n
      where n.user_id = rec.user_id
        and n.property_id = p_property_id
        and n.type = 'rent_reminder'
        and n.body like '%' || period || '%'
    ) then
      continue;
    end if;

    insert into public.notifications (user_id, property_id, type, title, body)
    values (
      rec.user_id,
      p_property_id,
      'rent_reminder',
      'Rent reminder',
      'Rent for ' || period || ' is due for unit ' || coalesce(rec.unit_code, '')
        || ' at ' || coalesce(pname, 'your property') || '. Please pay and submit your M-Pesa message.'
    );
    cnt := cnt + 1;
  end loop;

  return cnt;
end;
$$;

grant execute on function public.send_rent_reminders(uuid, int, int) to authenticated;
