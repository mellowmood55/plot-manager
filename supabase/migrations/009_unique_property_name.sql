-- 009: unique property name per owner (case-insensitive).
-- First rename any duplicate names so the unique index can be created.

do $$
declare
  rec record;
  n int;
  new_name text;
begin
  for rec in
    select id, owner_id, name,
           row_number() over (
             partition by owner_id, lower(trim(name))
             order by created_at nulls last, id
           ) as rn
    from public.properties
  loop
    if rec.rn > 1 then
      n := rec.rn;
      loop
        new_name := trim(rec.name) || ' ' || n::text;
        exit when not exists (
          select 1 from public.properties p
          where p.owner_id = rec.owner_id
            and lower(trim(p.name)) = lower(new_name)
            and p.id <> rec.id
        );
        n := n + 1;
      end loop;
      update public.properties set name = new_name where id = rec.id;
    end if;
  end loop;
end $$;

create unique index if not exists properties_owner_name_unique
  on public.properties (owner_id, lower(trim(name)));
