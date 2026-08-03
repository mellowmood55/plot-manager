-- 013: Fix contractor create RLS — insert().select() cannot RETURNING a row
-- that is not yet linked via property_contractors (SELECT policy requires link).

create or replace function public.create_contractor_and_link(
  p_property_id uuid,
  p_name text,
  p_phone text,
  p_skills text[] default '{}'
)
returns public.contractors
language plpgsql
security definer
set search_path = public
as $$
declare
  c public.contractors;
  phone_norm text := lower(trim(p_phone));
  merged text[];
begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;
  if not public.is_property_member(p_property_id) then
    raise exception 'Not a member of this property';
  end if;
  if phone_norm is null or phone_norm = '' then
    raise exception 'Phone is required';
  end if;

  select * into c
  from public.contractors
  where lower(trim(phone)) = phone_norm
  limit 1;

  if c.id is null then
    insert into public.contractors (name, phone, skills)
    values (
      trim(coalesce(p_name, '')),
      trim(p_phone),
      coalesce(p_skills, '{}')
    )
    returning * into c;
  else
    select array_agg(distinct x)
      into merged
    from unnest(coalesce(c.skills, '{}') || coalesce(p_skills, '{}')) as x;

    update public.contractors
    set
      skills = coalesce(merged, c.skills),
      name = case
        when trim(coalesce(p_name, '')) = '' then c.name
        else trim(p_name)
      end
    where id = c.id
    returning * into c;
  end if;

  insert into public.property_contractors (property_id, contractor_id)
  values (p_property_id, c.id)
  on conflict (property_id, contractor_id) do nothing;

  return c;
end;
$$;

revoke all on function public.create_contractor_and_link(uuid, text, text, text[])
  from public;
grant execute on function public.create_contractor_and_link(uuid, text, text, text[])
  to authenticated;

-- Allow SELECT of a contractor immediately after create (created in same session)
-- via link, and keep member-scoped directory reads.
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

-- Tighten INSERT: only property members (any property) may insert directory rows.
drop policy if exists contractors_insert on public.contractors;
create policy contractors_insert on public.contractors
  for insert to authenticated
  with check (
    exists (
      select 1 from public.properties p
      where public.is_property_member(p.id)
    )
  );
