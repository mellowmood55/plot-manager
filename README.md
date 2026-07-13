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

4. (Recommended) Deploy tenant Auth provisioning — see [Deploy create-tenant-account](#deploy-create-tenant-account) below.

5. Run:

```bash
flutter pub get
flutter run
```

## Deploy create-tenant-account

The Edge Function at `supabase/functions/create-tenant-account/` creates a Supabase Auth user when a landlord registers a tenant (email login; initial password = phone digits). Without it, tenant registry still links a vacant unit (fallback) but will not create a login.

### Prerequisites

1. Install the [Supabase CLI](https://supabase.com/docs/guides/cli).
2. From the repo root (`plot-manager`), log in and link your project:

```bash
supabase login
supabase link --project-ref YOUR_PROJECT_REF
```

`YOUR_PROJECT_REF` is in the dashboard URL: `https://supabase.com/dashboard/project/<project-ref>`.

### Deploy

```bash
supabase functions deploy create-tenant-account
```

### Secrets / environment

The function reads `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, and `SUPABASE_ANON_KEY`. On hosted Supabase these are normally injected automatically for Edge Functions.

If something is missing after deploy, set them (values from **Project Settings → API**):

```bash
supabase secrets set SUPABASE_URL=https://YOUR_PROJECT.supabase.co
supabase secrets set SUPABASE_ANON_KEY=your_anon_key
supabase secrets set SUPABASE_SERVICE_ROLE_KEY=your_service_role_key
```

Never put the service role key in the Flutter app or `.env`.

### Verify

1. Confirm the function appears under **Edge Functions** in the Supabase dashboard.
2. In the app: register a tenant on a vacant unit with email + phone (≥6 digits).
3. That should create an Auth user; initial password = digits from the phone.

## Key flows

1. Sign up / sign in (landlord)
2. Property wizard → floors, **units per floor**, unit ID format `LETTER-###`, unit types + rents
3. Add units (smart codes A-001 / B-001…; capacity enforced)
4. Register tenant → vacant unit + email; Auth password = phone digits
5. Maintenance tickets with photos
6. Reports + alerts
7. Tenant portal: view unit, change password
