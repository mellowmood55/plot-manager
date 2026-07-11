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
