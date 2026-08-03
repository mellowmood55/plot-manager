# Nyumba — Property Manager MVP

Kenya residential apartment management (Flutter + Supabase).

## Stack

- Flutter 3.44 + Riverpod + go_router
- Supabase (Auth, Postgres, Storage, RLS, Edge Functions) — **hosted only**
- Comic Neue UI, dual dark-cyan / light-white themes, glow cards

**Docker is not required.** The app talks to your cloud Supabase project. Edge Functions are deployed with the CLI `--use-api` flag (no local containers).

## Rent cycle (product rules)

- Rent is due **by the 5th of every month**. When a new month begins, all portal tenants receive an automatic in-app notice (not only overdue accounts).
- Tenants paste M-Pesa SMS to submit payments. Amount auto-fills from the remaining balance; a **partial** payment requires choosing a “complete balance by” date.
- Landlords confirm submissions on the Rent tab and can **Compose / Send Reminders** above the Pending / Partial / Paid segments.

## Setup

1. Create a free [Supabase](https://supabase.com) project.
2. Apply schema on the **hosted** project (SQL Editor), in order through the latest migration under [`supabase/migrations/`](supabase/migrations/), including `011_partial_promises_month_notice.sql`.

   Or, after linking the CLI (below): `npx supabase db push`
3. Copy env and fill keys:

```bash
copy .env.example .env
```

Set `SUPABASE_URL` and `SUPABASE_ANON_KEY` from **Project Settings → API**.

- URL looks like: `https://<PROJECT_REF>.supabase.co`
- Project ref is only the id (e.g. `wwytqyqivyhkwdonczcj`), not the full URL
- Dashboard: `https://supabase.com/dashboard/project/<PROJECT_REF>`

4. Deploy tenant Auth provisioning — see [Deploy create-tenant-account](#deploy-create-tenant-account) below.

5. Run:

```bash
flutter pub get
flutter run
```

## Deploy create-tenant-account

The Edge Function at `supabase/functions/create-tenant-account/` creates a Supabase Auth user when a landlord registers a tenant (email login; initial password = phone digits). Without it, tenant registry still links a vacant unit (fallback) but will not create a login.

### Prerequisites

1. Install the [Supabase CLI](https://supabase.com/docs/guides/cli) (or use `npx supabase`).
2. From the repo root (`plot-manager`), log in and link your project:

```bash
npx supabase login
npx supabase link --project-ref YOUR_PROJECT_REF
```

`YOUR_PROJECT_REF` is the id in the dashboard URL: `https://supabase.com/dashboard/project/<project-ref>`.

Do **not** pass the full `https://….supabase.co` URL to `--project-ref`.

### Deploy (no Docker)

```bash
npx supabase functions deploy create-tenant-account --use-api
```

`--use-api` deploys to the hosted project without starting a local Docker stack. Do not use `supabase start` or `supabase functions serve` for day-to-day development.

### Secrets / environment

The function reads `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, and `SUPABASE_ANON_KEY`. On hosted Supabase these are normally injected automatically for Edge Functions.

If something is missing after deploy, set them (values from **Project Settings → API**):

```bash
npx supabase secrets set SUPABASE_URL=https://YOUR_PROJECT.supabase.co
npx supabase secrets set SUPABASE_ANON_KEY=your_anon_key
npx supabase secrets set SUPABASE_SERVICE_ROLE_KEY=your_service_role_key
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

## Feature docs

See [`IMPLEMENTED_FEATURES.md`](IMPLEMENTED_FEATURES.md) for a full inventory of implemented features.
