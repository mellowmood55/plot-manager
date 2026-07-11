-- Property Manager MVP — initial schema, triggers, RLS, storage
-- Run in Supabase SQL Editor on a fresh project.

-- ---------------------------------------------------------------------------
-- Extensions
-- ---------------------------------------------------------------------------
create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------------------
-- Enums
-- ---------------------------------------------------------------------------
create type public.app_role as enum ('landlord', 'caretaker', 'tenant');
create type public.unit_status as enum ('vacant', 'occupied', 'under_maintenance', 'reserved');
create type public.unit_condition as enum ('excellent', 'good', 'fair', 'poor', 'needs_repair');
create type public.ticket_status as enum ('open', 'assigned', 'in_progress', 'done', 'verified');
create type public.ticket_severity as enum ('low', 'medium', 'high');
create type public.inspection_event as enum ('move_in', 'move_out', 'adhoc');
create type public.invoice_status as enum ('pending', 'partial', 'paid', 'overdue', 'cancelled');

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null default '',
  phone text,
  role public.app_role not null default 'landlord',
  avatar_url text,
  created_at timestamptz not null default now()
);

create table public.properties (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  name text not null,
  address text,
  county text,
  town text,
  floors_count int not null check (floors_count >= 0),
  paybill text,
  till_number text,
  created_at timestamptz not null default now()
);

create table public.property_members (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null references public.properties (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  role public.app_role not null check (role in ('caretaker', 'landlord')),
  created_at timestamptz not null default now(),
  unique (property_id, user_id)
);

create table public.unit_types (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null references public.properties (id) on delete cascade,
  name text not null,
  rent_kes numeric(12, 2) not null check (rent_kes >= 0),
  deposit_months numeric(4, 2) not null default 1,
  notes text,
  created_at timestamptz not null default now(),
  unique (property_id, name)
);

create table public.units (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null references public.properties (id) on delete cascade,
  unit_type_id uuid not null references public.unit_types (id) on delete restrict,
  code text not null,
  floor int not null check (floor >= 0),
  status public.unit_status not null default 'vacant',
  condition public.unit_condition not null default 'good',
  condition_notes text,
  last_inspected_at timestamptz,
  created_at timestamptz not null default now(),
  unique (property_id, code)
);

create table public.tenants (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null references public.properties (id) on delete cascade,
  user_id uuid null references public.profiles (id) on delete set null,
  full_name text not null,
  phone text not null,
  alt_phone text,
  national_id text,
  email text,
  next_of_kin_name text,
  next_of_kin_phone text,
  created_at timestamptz not null default now()
);

create table public.tenancies (
  id uuid primary key default gen_random_uuid(),
  unit_id uuid not null references public.units (id) on delete cascade,
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  start_date date not null,
  end_date date,
  deposit_kes numeric(12, 2),
  deposit_paid boolean not null default false,
  is_active boolean not null default true,
  rent_kes_snapshot numeric(12, 2) not null,
  created_at timestamptz not null default now()
);

create unique index tenancies_one_active_per_unit
  on public.tenancies (unit_id)
  where is_active = true;

create table public.condition_reports (
  id uuid primary key default gen_random_uuid(),
  unit_id uuid not null references public.units (id) on delete cascade,
  tenancy_id uuid null references public.tenancies (id) on delete set null,
  event public.inspection_event not null,
  condition public.unit_condition not null,
  notes text,
  inspected_by uuid references public.profiles (id) on delete set null,
  inspected_at timestamptz not null default now()
);

create table public.condition_photos (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.condition_reports (id) on delete cascade,
  storage_path text not null,
  created_at timestamptz not null default now()
);

create table public.maintenance_tickets (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null references public.properties (id) on delete cascade,
  unit_id uuid not null references public.units (id) on delete cascade,
  tenancy_id uuid null references public.tenancies (id) on delete set null,
  condition_report_id uuid null references public.condition_reports (id) on delete set null,
  category text not null,
  title text not null,
  description text,
  severity public.ticket_severity not null default 'medium',
  status public.ticket_status not null default 'open',
  reported_by uuid references public.profiles (id) on delete set null,
  assigned_to uuid null references public.profiles (id) on delete set null,
  blocks_occupancy boolean not null default false,
  cost_estimate_kes numeric(12, 2),
  cost_actual_kes numeric(12, 2),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.ticket_photos (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.maintenance_tickets (id) on delete cascade,
  storage_path text not null,
  created_at timestamptz not null default now()
);

create table public.rent_invoices (
  id uuid primary key default gen_random_uuid(),
  tenancy_id uuid not null references public.tenancies (id) on delete cascade,
  period_year int not null,
  period_month int not null check (period_month between 1 and 12),
  amount_kes numeric(12, 2) not null,
  amount_paid_kes numeric(12, 2) not null default 0,
  due_date date not null,
  status public.invoice_status not null default 'pending',
  created_at timestamptz not null default now(),
  unique (tenancy_id, period_year, period_month)
);

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  invoice_id uuid not null references public.rent_invoices (id) on delete cascade,
  amount_kes numeric(12, 2) not null check (amount_kes > 0),
  method text not null,
  mpesa_receipt text,
  mpesa_checkout_id text,
  recorded_by uuid references public.profiles (id) on delete set null,
  paid_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Helper functions (RLS)
-- ---------------------------------------------------------------------------
create or replace function public.current_role()
returns public.app_role
language sql
stable
security definer
set search_path = public
as $$
  select role from public.profiles where id = auth.uid();
$$;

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

create or replace function public.is_tenant_of_unit(u_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.tenancies t
    join public.tenants tn on tn.id = t.tenant_id
    where t.unit_id = u_id
      and t.is_active = true
      and tn.user_id = auth.uid()
  );
$$;

create or replace function public.property_id_for_unit(u_id uuid)
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select property_id from public.units where id = u_id;
$$;

grant execute on function public.current_role() to authenticated;
grant execute on function public.owns_property(uuid) to authenticated;
grant execute on function public.is_property_member(uuid) to authenticated;
grant execute on function public.is_tenant_of_unit(uuid) to authenticated;
grant execute on function public.property_id_for_unit(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Triggers: auth profile, floor check, occupancy, condition, tickets, payments
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, role)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1), ''),
    coalesce((new.raw_user_meta_data->>'role')::public.app_role, 'landlord')
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.validate_unit_floor()
returns trigger
language plpgsql
as $$
declare
  max_floors int;
begin
  select floors_count into max_floors from public.properties where id = new.property_id;
  if new.floor > max_floors then
    raise exception 'Unit floor % exceeds property floors_count %', new.floor, max_floors;
  end if;
  return new;
end;
$$;

create trigger units_validate_floor
  before insert or update of floor, property_id on public.units
  for each row execute function public.validate_unit_floor();

create or replace function public.sync_unit_on_tenancy()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  has_blocking boolean;
begin
  if tg_op = 'INSERT' and new.is_active then
    update public.units set status = 'occupied' where id = new.unit_id;
  elsif tg_op = 'UPDATE' and old.is_active and not new.is_active then
    select exists (
      select 1 from public.maintenance_tickets
      where unit_id = new.unit_id
        and blocks_occupancy = true
        and status not in ('done', 'verified')
    ) into has_blocking;
    update public.units
    set status = case when has_blocking then 'under_maintenance'::public.unit_status else 'vacant'::public.unit_status end
    where id = new.unit_id;
  end if;
  return new;
end;
$$;

create trigger tenancies_sync_unit
  after insert or update of is_active on public.tenancies
  for each row execute function public.sync_unit_on_tenancy();

create or replace function public.apply_condition_report()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.units
  set condition = new.condition,
      last_inspected_at = new.inspected_at,
      condition_notes = coalesce(new.notes, condition_notes)
  where id = new.unit_id;
  return new;
end;
$$;

create trigger condition_reports_apply
  after insert on public.condition_reports
  for each row execute function public.apply_condition_report();

create or replace function public.touch_ticket_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger maintenance_tickets_touch
  before update on public.maintenance_tickets
  for each row execute function public.touch_ticket_updated_at();

create or replace function public.release_unit_after_ticket()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  has_active_tenancy boolean;
  has_blocking boolean;
begin
  if new.status in ('done', 'verified') and (old.status is distinct from new.status) then
    select exists (
      select 1 from public.tenancies where unit_id = new.unit_id and is_active = true
    ) into has_active_tenancy;
    if not has_active_tenancy then
      select exists (
        select 1 from public.maintenance_tickets
        where unit_id = new.unit_id
          and blocks_occupancy = true
          and status not in ('done', 'verified')
          and id <> new.id
      ) into has_blocking;
      if not has_blocking then
        update public.units set status = 'vacant' where id = new.unit_id and status = 'under_maintenance';
      end if;
    end if;
  end if;
  return new;
end;
$$;

create trigger tickets_release_unit
  after update of status on public.maintenance_tickets
  for each row execute function public.release_unit_after_ticket();

create or replace function public.apply_payment_to_invoice()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  inv public.rent_invoices%rowtype;
  new_paid numeric(12, 2);
begin
  select * into inv from public.rent_invoices where id = new.invoice_id for update;
  new_paid := inv.amount_paid_kes + new.amount_kes;
  update public.rent_invoices
  set amount_paid_kes = new_paid,
      status = case
        when new_paid >= inv.amount_kes then 'paid'::public.invoice_status
        when new_paid > 0 then 'partial'::public.invoice_status
        else status
      end
  where id = new.invoice_id;
  return new;
end;
$$;

create trigger payments_apply
  after insert on public.payments
  for each row execute function public.apply_payment_to_invoice();

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.properties enable row level security;
alter table public.property_members enable row level security;
alter table public.unit_types enable row level security;
alter table public.units enable row level security;
alter table public.tenants enable row level security;
alter table public.tenancies enable row level security;
alter table public.condition_reports enable row level security;
alter table public.condition_photos enable row level security;
alter table public.maintenance_tickets enable row level security;
alter table public.ticket_photos enable row level security;
alter table public.rent_invoices enable row level security;
alter table public.payments enable row level security;

-- profiles
create policy "profiles_select_own_or_related"
  on public.profiles for select to authenticated
  using (
    id = auth.uid()
    or exists (
      select 1 from public.property_members pm
      where pm.user_id = profiles.id and public.is_property_member(pm.property_id)
    )
    or exists (
      select 1 from public.tenants t
      where t.user_id = profiles.id and public.is_property_member(t.property_id)
    )
    or exists (
      select 1 from public.properties p where p.owner_id = profiles.id and public.is_property_member(p.id)
    )
  );

create policy "profiles_update_own"
  on public.profiles for update to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());

create policy "profiles_insert_own"
  on public.profiles for insert to authenticated
  with check (id = auth.uid());

-- properties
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
      join public.tenancies ty on ty.tenant_id = tn.id
      join public.units u on u.id = ty.unit_id
      where tn.user_id = auth.uid() and ty.is_active and u.property_id = properties.id
    )
  );

create policy "properties_insert_owner"
  on public.properties for insert to authenticated
  with check (owner_id = auth.uid());

create policy "properties_update_owner"
  on public.properties for update to authenticated
  using (owner_id = auth.uid())
  with check (owner_id = auth.uid());

create policy "properties_delete_owner"
  on public.properties for delete to authenticated
  using (owner_id = auth.uid());

-- property_members
create policy "property_members_select"
  on public.property_members for select to authenticated
  using (public.is_property_member(property_id));

create policy "property_members_manage_owner"
  on public.property_members for all to authenticated
  using (public.owns_property(property_id))
  with check (public.owns_property(property_id));

-- unit_types
create policy "unit_types_select"
  on public.unit_types for select to authenticated
  using (public.is_property_member(property_id));

create policy "unit_types_manage_owner"
  on public.unit_types for all to authenticated
  using (public.owns_property(property_id))
  with check (public.owns_property(property_id));

-- units
create policy "units_select"
  on public.units for select to authenticated
  using (
    public.is_property_member(property_id)
    or public.is_tenant_of_unit(id)
  );

create policy "units_insert_owner"
  on public.units for insert to authenticated
  with check (public.owns_property(property_id));

create policy "units_update_members"
  on public.units for update to authenticated
  using (public.is_property_member(property_id))
  with check (public.is_property_member(property_id));

create policy "units_delete_owner"
  on public.units for delete to authenticated
  using (public.owns_property(property_id));

-- tenants
create policy "tenants_select"
  on public.tenants for select to authenticated
  using (
    public.is_property_member(property_id)
    or user_id = auth.uid()
  );

create policy "tenants_insert_members"
  on public.tenants for insert to authenticated
  with check (public.is_property_member(property_id));

create policy "tenants_update_members"
  on public.tenants for update to authenticated
  using (public.is_property_member(property_id))
  with check (public.is_property_member(property_id));

create policy "tenants_delete_owner"
  on public.tenants for delete to authenticated
  using (public.owns_property(property_id));

-- tenancies
create policy "tenancies_select"
  on public.tenancies for select to authenticated
  using (
    public.is_property_member(public.property_id_for_unit(unit_id))
    or exists (
      select 1 from public.tenants tn
      where tn.id = tenancies.tenant_id and tn.user_id = auth.uid()
    )
  );

create policy "tenancies_insert_members"
  on public.tenancies for insert to authenticated
  with check (public.is_property_member(public.property_id_for_unit(unit_id)));

create policy "tenancies_update_members"
  on public.tenancies for update to authenticated
  using (public.is_property_member(public.property_id_for_unit(unit_id)))
  with check (public.is_property_member(public.property_id_for_unit(unit_id)));

-- condition_reports
create policy "condition_reports_select"
  on public.condition_reports for select to authenticated
  using (
    public.is_property_member(public.property_id_for_unit(unit_id))
    or public.is_tenant_of_unit(unit_id)
  );

create policy "condition_reports_insert_members"
  on public.condition_reports for insert to authenticated
  with check (public.is_property_member(public.property_id_for_unit(unit_id)));

create policy "condition_photos_select"
  on public.condition_photos for select to authenticated
  using (
    exists (
      select 1 from public.condition_reports cr
      where cr.id = report_id
        and (
          public.is_property_member(public.property_id_for_unit(cr.unit_id))
          or public.is_tenant_of_unit(cr.unit_id)
        )
    )
  );

create policy "condition_photos_insert_members"
  on public.condition_photos for insert to authenticated
  with check (
    exists (
      select 1 from public.condition_reports cr
      where cr.id = report_id
        and public.is_property_member(public.property_id_for_unit(cr.unit_id))
    )
  );

-- maintenance_tickets
create policy "tickets_select"
  on public.maintenance_tickets for select to authenticated
  using (
    public.is_property_member(property_id)
    or public.is_tenant_of_unit(unit_id)
  );

create policy "tickets_insert"
  on public.maintenance_tickets for insert to authenticated
  with check (
    public.is_property_member(property_id)
    or public.is_tenant_of_unit(unit_id)
  );

create policy "tickets_update_members"
  on public.maintenance_tickets for update to authenticated
  using (public.is_property_member(property_id))
  with check (public.is_property_member(property_id));

create policy "ticket_photos_select"
  on public.ticket_photos for select to authenticated
  using (
    exists (
      select 1 from public.maintenance_tickets mt
      where mt.id = ticket_id
        and (
          public.is_property_member(mt.property_id)
          or public.is_tenant_of_unit(mt.unit_id)
        )
    )
  );

create policy "ticket_photos_insert"
  on public.ticket_photos for insert to authenticated
  with check (
    exists (
      select 1 from public.maintenance_tickets mt
      where mt.id = ticket_id
        and (
          public.is_property_member(mt.property_id)
          or public.is_tenant_of_unit(mt.unit_id)
        )
    )
  );

-- rent_invoices / payments
create policy "invoices_select"
  on public.rent_invoices for select to authenticated
  using (
    exists (
      select 1 from public.tenancies ty
      join public.tenants tn on tn.id = ty.tenant_id
      where ty.id = tenancy_id
        and (
          tn.user_id = auth.uid()
          or public.is_property_member(public.property_id_for_unit(ty.unit_id))
        )
    )
  );

create policy "invoices_insert_members"
  on public.rent_invoices for insert to authenticated
  with check (
    exists (
      select 1 from public.tenancies ty
      where ty.id = tenancy_id
        and public.is_property_member(public.property_id_for_unit(ty.unit_id))
    )
  );

create policy "invoices_update_members"
  on public.rent_invoices for update to authenticated
  using (
    exists (
      select 1 from public.tenancies ty
      where ty.id = tenancy_id
        and public.is_property_member(public.property_id_for_unit(ty.unit_id))
    )
  )
  with check (
    exists (
      select 1 from public.tenancies ty
      where ty.id = tenancy_id
        and public.is_property_member(public.property_id_for_unit(ty.unit_id))
    )
  );

create policy "payments_select"
  on public.payments for select to authenticated
  using (
    exists (
      select 1 from public.rent_invoices ri
      join public.tenancies ty on ty.id = ri.tenancy_id
      join public.tenants tn on tn.id = ty.tenant_id
      where ri.id = invoice_id
        and (
          tn.user_id = auth.uid()
          or public.is_property_member(public.property_id_for_unit(ty.unit_id))
        )
    )
  );

create policy "payments_insert_members"
  on public.payments for insert to authenticated
  with check (
    exists (
      select 1 from public.rent_invoices ri
      join public.tenancies ty on ty.id = ri.tenancy_id
      where ri.id = invoice_id
        and public.is_property_member(public.property_id_for_unit(ty.unit_id))
    )
  );

-- ---------------------------------------------------------------------------
-- Storage buckets
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values
  ('unit-conditions', 'unit-conditions', false),
  ('ticket-photos', 'ticket-photos', false)
on conflict (id) do nothing;

create policy "unit_conditions_select"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'unit-conditions'
    and public.is_property_member((storage.foldername(name))[1]::uuid)
  );

create policy "unit_conditions_insert"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'unit-conditions'
    and public.is_property_member((storage.foldername(name))[1]::uuid)
  );

create policy "ticket_photos_storage_select"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'ticket-photos'
    and public.is_property_member((storage.foldername(name))[1]::uuid)
  );

create policy "ticket_photos_storage_insert"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'ticket-photos'
    and (
      public.is_property_member((storage.foldername(name))[1]::uuid)
    )
  );
