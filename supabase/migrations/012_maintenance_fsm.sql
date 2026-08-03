-- 012: Maintenance FSM — contractors, ticket fields, cancelled status, history.

-- ---------------------------------------------------------------------------
-- Enum: cancelled
-- ---------------------------------------------------------------------------
do $$
begin
  alter type public.ticket_status add value if not exists 'cancelled';
exception
  when duplicate_object then null;
end $$;

-- ---------------------------------------------------------------------------
-- Contractors directory
-- ---------------------------------------------------------------------------
create table if not exists public.contractors (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  phone text not null,
  skills text[] not null default '{}',
  created_at timestamptz not null default now()
);

create unique index if not exists contractors_phone_unique
  on public.contractors (lower(trim(phone)));

create table if not exists public.property_contractors (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null references public.properties (id) on delete cascade,
  contractor_id uuid not null references public.contractors (id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (property_id, contractor_id)
);

create index if not exists property_contractors_property_idx
  on public.property_contractors (property_id);

-- ---------------------------------------------------------------------------
-- Ticket FSM columns
-- ---------------------------------------------------------------------------
alter table public.maintenance_tickets
  add column if not exists contractor_id uuid references public.contractors (id) on delete set null,
  add column if not exists scheduled_at timestamptz,
  add column if not exists started_at timestamptz,
  add column if not exists completion_notes text,
  add column if not exists rating integer,
  add column if not exists verification_feedback text;

do $$
begin
  alter table public.maintenance_tickets
    add constraint maintenance_tickets_rating_check
    check (rating is null or (rating >= 1 and rating <= 5));
exception
  when duplicate_object then null;
end $$;

alter table public.ticket_photos
  add column if not exists kind text not null default 'report';

do $$
begin
  alter table public.ticket_photos
    add constraint ticket_photos_kind_check
    check (kind in ('report', 'completion'));
exception
  when duplicate_object then null;
end $$;

-- ---------------------------------------------------------------------------
-- Status history audit
-- ---------------------------------------------------------------------------
create table if not exists public.ticket_status_history (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.maintenance_tickets (id) on delete cascade,
  previous_status text,
  new_status text not null,
  changed_by uuid references public.profiles (id) on delete set null,
  notes text,
  created_at timestamptz not null default now()
);

create index if not exists ticket_status_history_ticket_idx
  on public.ticket_status_history (ticket_id, created_at desc);

-- ---------------------------------------------------------------------------
-- History + tenant notify trigger
-- ---------------------------------------------------------------------------
create or replace function public.maintenance_ticket_status_audit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  tenant_uid uuid;
  note_body text;
begin
  if tg_op = 'UPDATE' and old.status is distinct from new.status then
    insert into public.ticket_status_history (
      ticket_id, previous_status, new_status, changed_by, notes
    ) values (
      new.id,
      old.status::text,
      new.status::text,
      auth.uid(),
      coalesce(new.verification_feedback, new.completion_notes)
    );

    -- Notify tenant of unit ticket when work starts or completes
    if new.unit_id is not null
       and new.status::text in ('in_progress', 'done') then
      select tn.user_id into tenant_uid
      from public.tenancies ty
      join public.tenants tn on tn.id = ty.tenant_id
      where ty.unit_id = new.unit_id
        and ty.is_active = true
      limit 1;

      if tenant_uid is not null then
        if new.status::text = 'in_progress' then
          note_body := 'Work has begun on your maintenance request: ' || new.title;
        else
          note_body := 'Work marked complete on your maintenance request: ' || new.title
            || '. Your landlord will verify shortly.';
        end if;

        insert into public.notifications (user_id, property_id, type, title, body)
        values (
          tenant_uid,
          new.property_id,
          'maintenance_update',
          case when new.status::text = 'in_progress'
            then 'Work started'
            else 'Work completed'
          end,
          note_body
        );
      end if;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_maintenance_ticket_status_audit on public.maintenance_tickets;
create trigger trg_maintenance_ticket_status_audit
  after update of status on public.maintenance_tickets
  for each row
  execute function public.maintenance_ticket_status_audit();

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------
alter table public.contractors enable row level security;
alter table public.property_contractors enable row level security;
alter table public.ticket_status_history enable row level security;

drop policy if exists contractors_select on public.contractors;
create policy contractors_select on public.contractors
  for select to authenticated
  using (
    exists (
      select 1 from public.property_contractors pc
      where pc.contractor_id = contractors.id
        and public.is_property_member(pc.property_id)
    )
  );

drop policy if exists contractors_insert on public.contractors;
create policy contractors_insert on public.contractors
  for insert to authenticated
  with check (true);

drop policy if exists contractors_update on public.contractors;
create policy contractors_update on public.contractors
  for update to authenticated
  using (
    exists (
      select 1 from public.property_contractors pc
      where pc.contractor_id = contractors.id
        and public.is_property_member(pc.property_id)
    )
  );

drop policy if exists property_contractors_select on public.property_contractors;
create policy property_contractors_select on public.property_contractors
  for select to authenticated
  using (public.is_property_member(property_id));

drop policy if exists property_contractors_insert on public.property_contractors;
create policy property_contractors_insert on public.property_contractors
  for insert to authenticated
  with check (public.is_property_member(property_id));

drop policy if exists property_contractors_delete on public.property_contractors;
create policy property_contractors_delete on public.property_contractors
  for delete to authenticated
  using (public.is_property_member(property_id));

drop policy if exists ticket_status_history_select on public.ticket_status_history;
create policy ticket_status_history_select on public.ticket_status_history
  for select to authenticated
  using (
    exists (
      select 1 from public.maintenance_tickets t
      where t.id = ticket_status_history.ticket_id
        and (
          public.is_property_member(t.property_id)
          or (t.unit_id is not null and public.is_tenant_of_unit(t.unit_id))
        )
    )
  );

drop policy if exists ticket_status_history_insert on public.ticket_status_history;
create policy ticket_status_history_insert on public.ticket_status_history
  for insert to authenticated
  with check (
    exists (
      select 1 from public.maintenance_tickets t
      where t.id = ticket_status_history.ticket_id
        and public.is_property_member(t.property_id)
    )
  );
