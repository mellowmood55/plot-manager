# Nyumba — Property Manager MVP

Kenya residential apartment management (Flutter + Neon).

## Stack

- Flutter 3.44 + Riverpod + go_router
- Neon Auth (Managed Better Auth) + Neon Data API (PostgREST) + Postgres RLS
- Photos stored as `bytea` in Postgres (Object Storage needs a `us-east-2` project)
- Comic Neue UI, dual dark-cyan / light-white themes, glow cards

## Rent cycle (product rules)

- Rent is due **by the 5th of every month**. When a new month begins, all portal tenants receive an automatic in-app notice (not only overdue accounts).
- Tenants paste M-Pesa SMS to submit payments. Amount auto-fills from the remaining balance; a **partial** payment requires choosing a “complete balance by” date.
- Landlords confirm submissions on the Rent tab and can **Compose / Send Reminders** above the Pending / Partial / Paid segments.

## Setup

1. Use Neon project **plot-manager** (`aged-mouse-22271101`) or create one and enable **Auth** + **Data API**.
2. Apply schema (SQL Editor or `scripts/apply_neon_migrations.mjs` with `DATABASE_URL`):
   - [`neon/migrations/001_initial_schema.sql`](neon/migrations/001_initial_schema.sql)
   - [`neon/migrations/002_rls_units_tenant_rpc.sql`](neon/migrations/002_rls_units_tenant_rpc.sql)
3. Copy env and fill URLs from the Neon Console (Auth base URL + Data API URL):

```bash
copy .env.example .env
```

```env
NEON_AUTH_URL=https://ep-….neonauth….aws.neon.tech/neondb/auth
NEON_DATA_API_URL=https://ep-….apirest….aws.neon.tech/neondb/rest/v1
```

Never put `DATABASE_URL` in the Flutter `.env`.

4. Run:

```bash
flutter pub get
flutter run
```

## Tenant registration

Registering a tenant:

1. Signs the tenant up on Neon Auth via a **detached** HTTP call (does not replace the landlord session).
2. Calls Postgres RPC `register_tenant_account` to create profile, tenant, and tenancy.

Initial password = digits from the phone (≥6).

## Key flows

1. Sign up / sign in (landlord)
2. Property wizard → floors, units per floor, unit ID format `LETTER-###`, unit types + rents
3. Add units (smart codes A-001 / B-001…; capacity enforced)
4. Register tenant → vacant unit + email; Auth password = phone digits
5. Maintenance tickets with photos
6. Reports + alerts
7. Tenant portal: view unit, change password (current + new)

## Feature docs

See [`IMPLEMENTED_FEATURES.md`](IMPLEMENTED_FEATURES.md) for a full inventory of implemented features (if present).
