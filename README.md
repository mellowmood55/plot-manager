# Nyumba — Property Manager MVP

Kenya residential apartment management (Flutter + Supabase).

## Stack

- Flutter 3.44 + Riverpod + go_router
- Supabase (Auth, Postgres, Storage, RLS, Edge Functions)
- Comic Neue UI, dark forest / gold theme, glow cards

## Setup

1. Create a free [Supabase](https://supabase.com) project.
2. In the SQL Editor, run in order:
   - [`supabase/migrations/001_initial_schema.sql`](supabase/migrations/001_initial_schema.sql)
   - [`supabase/migrations/002_fix_properties_rls.sql`](supabase/migrations/002_fix_properties_rls.sql)
   - [`supabase/migrations/003_unit_capacity_format_notifications.sql`](supabase/migrations/003_unit_capacity_format_notifications.sql)
3. Copy env and fill keys:

```bash
copy .env.example .env
```

Set `SUPABASE_URL` and `SUPABASE_ANON_KEY` from Project Settings → API.

4. (Recommended) Deploy tenant Auth provisioning:

```bash
supabase functions deploy create-tenant-account
```

Without this, tenant registry still links a vacant unit (fallback) but will not create a login until the function is deployed.

5. Run:

```bash
flutter pub get
flutter run
```

## Key flows

1. Sign up / sign in (landlord)
2. Property wizard → floors, **units per floor**, unit ID format `LETTER-###`, unit types + rents
3. Add units (smart codes A-001 / B-001…; capacity enforced)
4. Register tenant → vacant unit + email; Auth password = phone digits
5. Maintenance tickets with photos
6. Reports + alerts
7. Tenant portal: view unit, change password
