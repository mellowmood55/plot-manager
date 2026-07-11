# Nyumba — Property Manager MVP

Kenya residential apartment management (Flutter + Supabase).

## Stack

- Flutter 3.44 + Riverpod + go_router
- Supabase (Auth, Postgres, Storage, RLS)
- Comic Neue UI (Comic Sans–style), dark forest / gold theme

## Setup

1. Create a free [Supabase](https://supabase.com) project.
2. In the SQL Editor, run [`supabase/migrations/001_initial_schema.sql`](supabase/migrations/001_initial_schema.sql).
3. Copy env and fill keys:

```bash
copy .env.example .env
```

Set `SUPABASE_URL` and `SUPABASE_ANON_KEY` from Project Settings → API.

4. Ensure `.env` is listed under `flutter.assets` in `pubspec.yaml` (already configured).

5. Run:

```bash
flutter pub get
flutter run
```

## MVP flows

1. Sign up / sign in (landlord)
2. Add property wizard → register **unit types + fixed KES rents**
3. Add units (floor + type → rent from type; vacant)
4. Tenant registry → assign to vacant unit (occupied)
5. Move-out inspection → condition + damages → maintenance tickets
6. Maintenance board (advance status)
7. Rent ledger → generate month invoices → record cash (M-Pesa later)

## Branch

Work happens on `feat/mvp-core`. Do not commit to `main` directly.
