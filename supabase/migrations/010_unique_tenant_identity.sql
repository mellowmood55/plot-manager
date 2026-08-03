-- 010: unique phone + national ID per property (case-insensitive).

do $$
declare
  rec record;
  n int;
  new_val text;
begin
  -- Dedupe phones within each property (keep earliest by created_at/id).
  for rec in
    select id, property_id, phone,
           row_number() over (
             partition by property_id, lower(trim(phone))
             order by created_at nulls last, id
           ) as rn
    from public.tenants
    where phone is not null and trim(phone) <> ''
  loop
    if rec.rn > 1 then
      n := rec.rn;
      loop
        new_val := trim(rec.phone) || ' ' || n::text;
        exit when not exists (
          select 1 from public.tenants t
          where t.property_id = rec.property_id
            and lower(trim(t.phone)) = lower(new_val)
            and t.id <> rec.id
        );
        n := n + 1;
      end loop;
      update public.tenants set phone = new_val where id = rec.id;
    end if;
  end loop;

  -- Dedupe non-empty national IDs within each property.
  for rec in
    select id, property_id, national_id as phone,
           row_number() over (
             partition by property_id, lower(trim(national_id))
             order by created_at nulls last, id
           ) as rn
    from public.tenants
    where national_id is not null and trim(national_id) <> ''
  loop
    if rec.rn > 1 then
      n := rec.rn;
      loop
        new_val := trim(rec.phone) || ' ' || n::text;
        exit when not exists (
          select 1 from public.tenants t
          where t.property_id = rec.property_id
            and t.national_id is not null
            and lower(trim(t.national_id)) = lower(new_val)
            and t.id <> rec.id
        );
        n := n + 1;
      end loop;
      update public.tenants set national_id = new_val where id = rec.id;
    end if;
  end loop;
end $$;

create unique index if not exists tenants_property_phone_unique
  on public.tenants (property_id, lower(trim(phone)));

create unique index if not exists tenants_property_national_id_unique
  on public.tenants (property_id, lower(trim(national_id)))
  where national_id is not null and trim(national_id) <> '';
