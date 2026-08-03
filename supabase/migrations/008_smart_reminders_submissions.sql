-- 008: allow settled payment resubmissions; smart balance-aware rent reminders;
-- custom notices RPC for the phone-like reminder composer.

-- ---------------------------------------------------------------------------
-- Landlord can reopen payment submissions after a tenant has cleared the month
-- ---------------------------------------------------------------------------
alter table public.properties
  add column if not exists allow_settled_submissions boolean not null default false;

-- ---------------------------------------------------------------------------
-- Smart send_rent_reminders: skip fully paid; mention full amount or balance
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
  bal numeric;
  msg text;
begin
  if not public.owns_property(p_property_id) then
    raise exception 'Not authorized for this property';
  end if;

  select name into pname from public.properties where id = p_property_id;

  for rec in
    select distinct
      tn.user_id,
      u.code as unit_code,
      ri.amount_kes,
      coalesce(ri.amount_paid_kes, 0) as amount_paid_kes,
      ri.status as invoice_status
    from public.tenancies ty
    join public.tenants tn on tn.id = ty.tenant_id
    join public.units u on u.id = ty.unit_id
    left join public.rent_invoices ri
      on ri.tenancy_id = ty.id
     and ri.period_year = p_year
     and ri.period_month = p_month
    where ty.is_active = true
      and u.property_id = p_property_id
      and tn.user_id is not null
  loop
    -- Skip tenants who have fully paid this month
    if rec.invoice_status = 'paid' then
      continue;
    end if;

    if exists (
      select 1 from public.notifications n
      where n.user_id = rec.user_id
        and n.property_id = p_property_id
        and n.type = 'rent_reminder'
        and n.body like '%' || period || '%'
    ) then
      continue;
    end if;

    bal := greatest(
      coalesce(rec.amount_kes, 0) - coalesce(rec.amount_paid_kes, 0),
      0
    );

    if rec.invoice_status in ('partial', 'overdue')
       and coalesce(rec.amount_paid_kes, 0) > 0 then
      msg := 'Rent reminder for ' || period || ' (unit ' || coalesce(rec.unit_code, '')
        || ' at ' || coalesce(pname, 'your property') || '). '
        || 'You have paid part of your rent. Balance due: KES '
        || to_char(bal, 'FM999,999,999.00') || '. Please clear the balance and submit your M-Pesa message.';
    elsif rec.amount_kes is not null then
      msg := 'Rent reminder for ' || period || ' (unit ' || coalesce(rec.unit_code, '')
        || ' at ' || coalesce(pname, 'your property') || '). '
        || 'Please pay the full amount of KES '
        || to_char(rec.amount_kes, 'FM999,999,999.00')
        || ' and submit your M-Pesa message.';
    else
      msg := 'Rent reminder for ' || period || ' (unit ' || coalesce(rec.unit_code, '')
        || ' at ' || coalesce(pname, 'your property')
        || '). Please pay your rent and submit your M-Pesa message.';
    end if;

    insert into public.notifications (user_id, property_id, type, title, body)
    values (
      rec.user_id,
      p_property_id,
      'rent_reminder',
      'Rent reminder',
      msg
    );
    cnt := cnt + 1;
  end loop;

  return cnt;
end;
$$;

grant execute on function public.send_rent_reminders(uuid, int, int) to authenticated;

-- ---------------------------------------------------------------------------
-- Custom notices to selected tenants (phone-like composer)
-- ---------------------------------------------------------------------------
create or replace function public.send_custom_rent_notices(
  p_property_id uuid,
  p_tenant_user_ids uuid[],
  p_title text,
  p_body text,
  p_due_date date default null
)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  cnt int := 0;
  uid uuid;
  body_text text;
begin
  if not public.owns_property(p_property_id) then
    raise exception 'Not authorized for this property';
  end if;

  if p_tenant_user_ids is null or array_length(p_tenant_user_ids, 1) is null then
    return 0;
  end if;

  body_text := coalesce(p_body, '');
  if p_due_date is not null then
    body_text := body_text || E'\n\nDue date: ' || to_char(p_due_date, 'YYYY-MM-DD');
  end if;

  foreach uid in array p_tenant_user_ids loop
    -- Only notify users who are active tenants of this property
    if not exists (
      select 1
      from public.tenants tn
      join public.tenancies ty on ty.tenant_id = tn.id and ty.is_active = true
      join public.units u on u.id = ty.unit_id
      where tn.user_id = uid
        and u.property_id = p_property_id
    ) then
      continue;
    end if;

    insert into public.notifications (user_id, property_id, type, title, body)
    values (
      uid,
      p_property_id,
      'custom_notice',
      coalesce(nullif(trim(p_title), ''), 'Notice from landlord'),
      body_text
    );
    cnt := cnt + 1;
  end loop;

  return cnt;
end;
$$;

grant execute on function public.send_custom_rent_notices(uuid, uuid[], text, text, date)
  to authenticated;
