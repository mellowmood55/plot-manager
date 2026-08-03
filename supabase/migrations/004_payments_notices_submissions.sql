-- 004: tenant payment submissions (tenant -> landlord confirm) + announcements (landlord -> tenants)

-- ---------------------------------------------------------------------------
-- Helper functions
-- ---------------------------------------------------------------------------
create or replace function public.property_id_for_tenancy(t_id uuid)
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select u.property_id
  from public.tenancies t
  join public.units u on u.id = t.unit_id
  where t.id = t_id;
$$;

create or replace function public.is_tenant_of_tenancy(t_id uuid)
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
    where t.id = t_id and tn.user_id = auth.uid()
  );
$$;

grant execute on function public.property_id_for_tenancy(uuid) to authenticated;
grant execute on function public.is_tenant_of_tenancy(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- payment_submissions: tenant pastes an M-Pesa message; landlord confirms.
-- Never touches invoice balances directly (landlord confirmation inserts a
-- row into public.payments, which the existing trigger applies).
-- ---------------------------------------------------------------------------
create table if not exists public.payment_submissions (
  id uuid primary key default gen_random_uuid(),
  tenancy_id uuid not null references public.tenancies (id) on delete cascade,
  submitted_by uuid references public.profiles (id) on delete set null,
  raw_message text,
  parsed_amount_kes numeric(12, 2),
  parsed_receipt text,
  note text,
  status text not null default 'pending' check (status in ('pending', 'confirmed', 'rejected')),
  created_at timestamptz not null default now(),
  resolved_by uuid references public.profiles (id) on delete set null,
  resolved_at timestamptz
);

create index if not exists payment_submissions_tenancy_idx
  on public.payment_submissions (tenancy_id, created_at desc);

alter table public.payment_submissions enable row level security;

drop policy if exists "psub_select" on public.payment_submissions;
create policy "psub_select"
  on public.payment_submissions for select to authenticated
  using (
    public.is_property_member(public.property_id_for_tenancy(tenancy_id))
    or public.is_tenant_of_tenancy(tenancy_id)
  );

drop policy if exists "psub_insert" on public.payment_submissions;
create policy "psub_insert"
  on public.payment_submissions for insert to authenticated
  with check (
    public.is_tenant_of_tenancy(tenancy_id)
    or public.is_property_member(public.property_id_for_tenancy(tenancy_id))
  );

drop policy if exists "psub_update_members" on public.payment_submissions;
create policy "psub_update_members"
  on public.payment_submissions for update to authenticated
  using (public.is_property_member(public.property_id_for_tenancy(tenancy_id)))
  with check (public.is_property_member(public.property_id_for_tenancy(tenancy_id)));

-- Notify the property owner when a tenant submits a payment (bypasses the
-- self-only insert policy on notifications via security definer).
create or replace function public.notify_owner_on_submission()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  pid uuid;
  owner_id uuid;
  tenant_name text;
  unit_code text;
begin
  select u.property_id, p.owner_id, tn.full_name, u.code
    into pid, owner_id, tenant_name, unit_code
  from public.tenancies t
  join public.units u on u.id = t.unit_id
  join public.properties p on p.id = u.property_id
  join public.tenants tn on tn.id = t.tenant_id
  where t.id = new.tenancy_id;

  if owner_id is not null then
    insert into public.notifications (user_id, property_id, type, title, body)
    values (
      owner_id,
      pid,
      'payment_submitted',
      'Rent payment submitted',
      coalesce(tenant_name, 'Tenant') || ' (' || coalesce(unit_code, 'unit') || ') submitted '
        || coalesce('KES ' || new.parsed_amount_kes::text, 'a payment')
        || coalesce(' · ' || new.parsed_receipt, '')
    );
  end if;
  return new;
end;
$$;

drop trigger if exists payment_submissions_notify on public.payment_submissions;
create trigger payment_submissions_notify
  after insert on public.payment_submissions
  for each row execute function public.notify_owner_on_submission();

-- ---------------------------------------------------------------------------
-- announcements: landlord broadcast to tenants of a property
-- ---------------------------------------------------------------------------
create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null references public.properties (id) on delete cascade,
  created_by uuid references public.profiles (id) on delete set null,
  title text not null,
  body text,
  created_at timestamptz not null default now()
);

create index if not exists announcements_property_idx
  on public.announcements (property_id, created_at desc);

alter table public.announcements enable row level security;

drop policy if exists "ann_select" on public.announcements;
create policy "ann_select"
  on public.announcements for select to authenticated
  using (
    public.is_property_member(property_id)
    or exists (
      select 1
      from public.tenants tn
      join public.tenancies ty on ty.tenant_id = tn.id and ty.is_active = true
      join public.units u on u.id = ty.unit_id
      where tn.user_id = auth.uid() and u.property_id = announcements.property_id
    )
  );

drop policy if exists "ann_manage_members" on public.announcements;
create policy "ann_manage_members"
  on public.announcements for all to authenticated
  using (public.is_property_member(property_id))
  with check (public.is_property_member(property_id));
