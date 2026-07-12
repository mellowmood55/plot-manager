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
