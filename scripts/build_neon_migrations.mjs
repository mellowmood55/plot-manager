import fs from 'fs';

const src = fs.readFileSync('supabase/migrations/001_initial_schema.sql', 'utf8');

let out = src
  .replace(
    /Property Manager MVP[\s\S]*?fresh project\./,
    'Nyumba / Property Manager — Neon schema (Auth + Data API + RLS)',
  )
  .replace(
    /references auth\.users \(id\) on delete cascade/g,
    'references neon_auth."user" (id) on delete cascade',
  );

out = out.replace(
  /create or replace function public\.handle_new_user\(\)[\s\S]*?\$\$;/,
  [
    'create or replace function public.handle_new_user()',
    'returns trigger',
    'language plpgsql',
    'security definer',
    'set search_path = public',
    'as $fn$',
    'begin',
    '  insert into public.profiles (id, full_name, role)',
    '  values (',
    '    new.id,',
    "    coalesce(nullif(new.name, ''), split_part(new.email, '@', 1), ''),",
    "    'landlord'",
    '  )',
    '  on conflict (id) do nothing;',
    '  return new;',
    'end;',
    '$fn$;',
  ].join('\n'),
);

out = out.replace(
  /create trigger on_auth_user_created\s+after insert on auth\.users\s+for each row execute function public\.handle_new_user\(\);/,
  `create trigger on_auth_user_created
  after insert on neon_auth."user"
  for each row execute function public.handle_new_user();`,
);

out = out.replace(
  /-- -+[\r\n]+-- Storage buckets[\r\n]+-- -+[\s\S]*$/,
  `-- ---------------------------------------------------------------------------
-- Photo blobs (store in Postgres; Object Storage requires us-east-2)
-- ---------------------------------------------------------------------------
alter table public.condition_photos
  add column if not exists content bytea;

alter table public.ticket_photos
  add column if not exists content bytea;

-- Data API table privileges
grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
alter default privileges in schema public
  grant select, insert, update, delete on tables to authenticated;
grant usage, select on all sequences in schema public to authenticated;
`,
);

fs.mkdirSync('neon/migrations', { recursive: true });
fs.writeFileSync('neon/migrations/001_initial_schema.sql', out);

const tenantRpc = [
  '-- Tenant registration RPC (after notifications exist)',
  'create or replace function public.register_tenant_account(',
  '  p_property_id uuid,',
  '  p_unit_id uuid,',
  '  p_user_id uuid,',
  '  p_full_name text,',
  '  p_phone text,',
  '  p_email text,',
  '  p_alt_phone text default null,',
  '  p_national_id text default null,',
  '  p_next_of_kin_name text default null,',
  '  p_next_of_kin_phone text default null,',
  '  p_deposit_kes numeric default null,',
  '  p_deposit_paid boolean default false',
  ')',
  'returns jsonb',
  'language plpgsql',
  'security definer',
  'set search_path = public',
  'as $fn$',
  'declare',
  '  caller uuid := auth.uid();',
  '  unit_row public.units%rowtype;',
  '  rent numeric(12,2);',
  '  tenant_row public.tenants%rowtype;',
  'begin',
  '  if caller is null then',
  "    raise exception 'Not authenticated';",
  '  end if;',
  '  if not public.is_property_member(p_property_id) then',
  "    raise exception 'Forbidden';",
  '  end if;',
  '  select * into unit_row from public.units where id = p_unit_id;',
  '  if unit_row.id is null or unit_row.property_id <> p_property_id then',
  "    raise exception 'Unit not found';",
  '  end if;',
  "  if unit_row.status <> 'vacant' then",
  "    raise exception 'Unit is not vacant';",
  '  end if;',
  '  select rent_kes into rent from public.unit_types where id = unit_row.unit_type_id;',
  '  insert into public.profiles (id, full_name, phone, role)',
  "  values (p_user_id, p_full_name, p_phone, 'tenant')",
  '  on conflict (id) do update',
  '    set full_name = excluded.full_name,',
  '        phone = excluded.phone,',
  "        role = 'tenant';",
  '  insert into public.tenants (',
  '    property_id, user_id, full_name, phone, email,',
  '    alt_phone, national_id, next_of_kin_name, next_of_kin_phone',
  '  ) values (',
  '    p_property_id, p_user_id, p_full_name, p_phone, lower(p_email),',
  '    p_alt_phone, p_national_id, p_next_of_kin_name, p_next_of_kin_phone',
  '  )',
  '  returning * into tenant_row;',
  '  insert into public.tenancies (',
  '    unit_id, tenant_id, start_date, rent_kes_snapshot,',
  '    deposit_kes, deposit_paid, is_active',
  '  ) values (',
  '    p_unit_id, tenant_row.id, current_date, coalesce(rent, 0),',
  '    p_deposit_kes, coalesce(p_deposit_paid, false), true',
  '  );',
  '  insert into public.notifications (user_id, property_id, type, title, body)',
  '  values (',
  '    caller,',
  '    p_property_id,',
  "    'tenancy_created',",
  "    'Tenant registered',",
  "    p_full_name || ' assigned — login ' || lower(p_email) || ' (initial password = phone digits)'",
  '  );',
  '  return jsonb_build_object(',
  "    'ok', true,",
  "    'tenant_id', tenant_row.id,",
  "    'user_id', p_user_id",
  '  );',
  'end;',
  '$fn$;',
  '',
  'grant execute on function public.register_tenant_account(',
  '  uuid, uuid, uuid, text, text, text, text, text, text, text, numeric, boolean',
  ') to authenticated;',
  '',
  'grant select, insert, update, delete on all tables in schema public to authenticated;',
].join('\n');

const extras = [
  fs.readFileSync('supabase/migrations/002_fix_properties_rls.sql', 'utf8'),
  fs.readFileSync(
    'supabase/migrations/003_unit_capacity_format_notifications.sql',
    'utf8',
  ),
  tenantRpc,
].join('\n\n');

fs.writeFileSync('neon/migrations/002_rls_units_tenant_rpc.sql', extras);
console.log('ok', out.includes('as $$'), out.includes('neon_auth'), !out.includes('storage.buckets'));
