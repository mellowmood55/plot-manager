-- 011: partial promise dates, month-start notices to all tenants (due by the 5th).

alter table public.payment_submissions
  add column if not exists promised_balance_due_on date;

alter table public.rent_invoices
  add column if not exists balance_due_on date;

alter table public.properties
  add column if not exists allow_partial_promises boolean not null default true;

-- ---------------------------------------------------------------------------
-- Month-start: notify ALL active portal tenants that rent is due by the 5th.
-- Deduped per tenant per YYYY-MM via type month_rent_notice + period in body.
-- ---------------------------------------------------------------------------
create or replace function public.notify_month_rent_due(
  p_property_id uuid,
  p_year int default null,
  p_month int default null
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
  y int := coalesce(p_year, extract(year from current_date)::int);
  m int := coalesce(p_month, extract(month from current_date)::int);
  period text;
  month_name text;
  msg text;
begin
  if not public.owns_property(p_property_id) then
    raise exception 'Not authorized for this property';
  end if;

  period := y::text || '-' || lpad(m::text, 2, '0');
  month_name := to_char(make_date(y, m, 1), 'FMMonth YYYY');

  select name into pname from public.properties where id = p_property_id;

  for rec in
    select distinct
      tn.user_id,
      tn.full_name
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
        and n.type = 'month_rent_notice'
        and n.body like '%' || period || '%'
    ) then
      continue;
    end if;

    msg := 'Habari ' || coalesce(rec.full_name, 'tenant') || ','
      || E'\n\n'
      || 'A new rent period for ' || month_name || ' (' || period || ') has started. '
      || 'This automatic notice goes to all tenants when the month begins.'
      || E'\n\n'
      || 'Please pay this month''s rent by the 5th of the month. Asanteni.';

    insert into public.notifications (user_id, property_id, type, title, body)
    values (
      rec.user_id,
      p_property_id,
      'month_rent_notice',
      'New month rent due',
      msg
    );
    cnt := cnt + 1;
  end loop;

  return cnt;
end;
$$;

grant execute on function public.notify_month_rent_due(uuid, int, int) to authenticated;
