-- Fix: property create failed with RLS 42501 on INSERT...RETURNING
-- Cause: properties SELECT used is_property_member → owns_property → re-query
-- properties under RLS, so the returned row was invisible after insert.
-- Also allow clients to upsert their own profile if the auth trigger missed.

-- ---------------------------------------------------------------------------
-- Helper functions: reaffirm SECURITY DEFINER + grants
-- ---------------------------------------------------------------------------
create or replace function public.owns_property(p_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.properties where id = p_id and owner_id = auth.uid()
  );
$$;

create or replace function public.is_property_member(p_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.owns_property(p_id)
      or exists (
        select 1 from public.property_members
        where property_id = p_id and user_id = auth.uid()
      );
$$;

grant execute on function public.owns_property(uuid) to authenticated;
grant execute on function public.is_property_member(uuid) to authenticated;
grant execute on function public.is_tenant_of_unit(uuid) to authenticated;
grant execute on function public.property_id_for_unit(uuid) to authenticated;
grant execute on function public.current_role() to authenticated;

-- ---------------------------------------------------------------------------
-- properties: allow owners to SELECT their own rows directly
-- ---------------------------------------------------------------------------
drop policy if exists "properties_select" on public.properties;

create policy "properties_select"
  on public.properties for select to authenticated
  using (
    owner_id = auth.uid()
    or exists (
      select 1 from public.property_members pm
      where pm.property_id = properties.id and pm.user_id = auth.uid()
    )
    or exists (
      select 1 from public.tenants tn
      join public.tenancies ty on ty.tenant_id = tn.id and ty.is_active = true
      join public.units u on u.id = ty.unit_id
      where tn.user_id = auth.uid() and u.property_id = properties.id
    )
  );

-- Reaffirm insert policy (owner must match JWT subject)
drop policy if exists "properties_insert_owner" on public.properties;

create policy "properties_insert_owner"
  on public.properties for insert to authenticated
  with check (owner_id = auth.uid());

-- ---------------------------------------------------------------------------
-- profiles: allow self-insert/upsert when trigger did not create a row
-- ---------------------------------------------------------------------------
drop policy if exists "profiles_insert_own" on public.profiles;

create policy "profiles_insert_own"
  on public.profiles for insert to authenticated
  with check (id = auth.uid());


-- Unit capacity, code format, notifications, ticket extras

alter table public.properties
  add column if not exists units_per_floor jsonb not null default '{}'::jsonb;

alter table public.properties
  add column if not exists unit_code_format text not null default 'LETTER-###';

alter table public.maintenance_tickets
  add column if not exists access_notes text;

alter table public.maintenance_tickets
  add column if not exists urgency_note text;

-- ---------------------------------------------------------------------------
-- notifications
-- ---------------------------------------------------------------------------
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  property_id uuid null references public.properties (id) on delete cascade,
  type text not null,
  title text not null,
  body text,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists notifications_user_created_idx
  on public.notifications (user_id, created_at desc);

alter table public.notifications enable row level security;

drop policy if exists "notifications_select_own" on public.notifications;
create policy "notifications_select_own"
  on public.notifications for select to authenticated
  using (user_id = auth.uid());

drop policy if exists "notifications_update_own" on public.notifications;
create policy "notifications_update_own"
  on public.notifications for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists "notifications_insert_own" on public.notifications;
create policy "notifications_insert_own"
  on public.notifications for insert to authenticated
  with check (user_id = auth.uid());

-- ---------------------------------------------------------------------------
-- Floor letter helper (0 -> A, 1 -> B, ...)
-- ---------------------------------------------------------------------------
create or replace function public.letter_for_floor(p_floor int)
returns text
language sql
immutable
as $$
  select chr(65 + greatest(p_floor, 0));
$$;

create or replace function public.format_unit_code(p_letter text, p_seq int)
returns text
language sql
immutable
as $$
  select upper(p_letter) || '-' || lpad(p_seq::text, 3, '0');
$$;

-- ---------------------------------------------------------------------------
-- Validate unit capacity + code letter matches floor
-- ---------------------------------------------------------------------------
create or replace function public.validate_unit_capacity_and_code()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  cap int;
  existing_count int;
  expected_letter text;
  code_letter text;
  code_seq int;
begin
  select coalesce((units_per_floor ->> new.floor::text)::int, 9999)
  into cap
  from public.properties
  where id = new.property_id;

  select count(*)::int into existing_count
  from public.units
  where property_id = new.property_id
    and floor = new.floor
    and (tg_op = 'INSERT' or id <> new.id);

  if existing_count >= cap then
    raise exception 'Floor % is full (max % units)', new.floor, cap;
  end if;

  expected_letter := public.letter_for_floor(new.floor);
  code_letter := upper(substring(new.code from '^[A-Za-z]'));
  code_seq := nullif(regexp_replace(new.code, '[^0-9]', '', 'g'), '')::int;

  if code_letter is null or code_seq is null then
    raise exception 'Unit code % must match format like A-001', new.code;
  end if;

  if code_letter <> expected_letter then
    raise exception 'Unit code letter must be % for floor % (got %)',
      expected_letter, new.floor, code_letter;
  end if;

  if code_seq < 1 or code_seq > cap then
    raise exception 'Unit sequence % out of range for floor capacity %', code_seq, cap;
  end if;

  -- Canonicalize stored code
  new.code := public.format_unit_code(code_letter, code_seq);
  return new;
end;
$$;

drop trigger if exists units_validate_capacity_code on public.units;
create trigger units_validate_capacity_code
  before insert or update of floor, code, property_id on public.units
  for each row execute function public.validate_unit_capacity_and_code();

grant execute on function public.letter_for_floor(int) to authenticated;
grant execute on function public.format_unit_code(text, int) to authenticated;


-- Tenant registration RPC (after notifications exist)
create or replace function public.register_tenant_account(
  p_property_id uuid,
  p_unit_id uuid,
  p_user_id uuid,
  p_full_name text,
  p_phone text,
  p_email text,
  p_alt_phone text default null,
  p_national_id text default null,
  p_next_of_kin_name text default null,
  p_next_of_kin_phone text default null,
  p_deposit_kes numeric default null,
  p_deposit_paid boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $fn$
declare
  caller uuid := auth.uid();
  unit_row public.units%rowtype;
  rent numeric(12,2);
  tenant_row public.tenants%rowtype;
begin
  if caller is null then
    raise exception 'Not authenticated';
  end if;
  if not public.is_property_member(p_property_id) then
    raise exception 'Forbidden';
  end if;
  select * into unit_row from public.units where id = p_unit_id;
  if unit_row.id is null or unit_row.property_id <> p_property_id then
    raise exception 'Unit not found';
  end if;
  if unit_row.status <> 'vacant' then
    raise exception 'Unit is not vacant';
  end if;
  select rent_kes into rent from public.unit_types where id = unit_row.unit_type_id;
  insert into public.profiles (id, full_name, phone, role)
  values (p_user_id, p_full_name, p_phone, 'tenant')
  on conflict (id) do update
    set full_name = excluded.full_name,
        phone = excluded.phone,
        role = 'tenant';
  insert into public.tenants (
    property_id, user_id, full_name, phone, email,
    alt_phone, national_id, next_of_kin_name, next_of_kin_phone
  ) values (
    p_property_id, p_user_id, p_full_name, p_phone, lower(p_email),
    p_alt_phone, p_national_id, p_next_of_kin_name, p_next_of_kin_phone
  )
  returning * into tenant_row;
  insert into public.tenancies (
    unit_id, tenant_id, start_date, rent_kes_snapshot,
    deposit_kes, deposit_paid, is_active
  ) values (
    p_unit_id, tenant_row.id, current_date, coalesce(rent, 0),
    p_deposit_kes, coalesce(p_deposit_paid, false), true
  );
  insert into public.notifications (user_id, property_id, type, title, body)
  values (
    caller,
    p_property_id,
    'tenancy_created',
    'Tenant registered',
    p_full_name || ' assigned — login ' || lower(p_email) || ' (initial password = phone digits)'
  );
  return jsonb_build_object(
    'ok', true,
    'tenant_id', tenant_row.id,
    'user_id', p_user_id
  );
end;
$fn$;

grant execute on function public.register_tenant_account(
  uuid, uuid, uuid, text, text, text, text, text, text, text, numeric, boolean
) to authenticated;

grant select, insert, update, delete on all tables in schema public to authenticated;