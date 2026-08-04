# Project State & Context Log

## 1. High-Level Architecture & Stack
- **Framework/Tech:** Flutter (Riverpod) + Neon Auth (Better Auth) + Neon Data API (PostgREST) + Postgres RLS
- **Key Patterns:** Feature-first folders (`lib/features/<name>/{data,presentation}`), repository providers, GoRouter, Kenyan landlord/tenant property ops (M-Pesa paste, in-app notices)
- **Branch:** `feat/maintenance-fsm`
- **Photos:** Stored as Postgres `bytea` (`content` column), not Supabase Storage

## 2. Core File Map
- `lib/core/neon/neon_client.dart` — Neon Auth HTTP + PostgREST Data API client (`initNeon`, `neonClientProvider`)
- `neon/migrations/001_initial_schema.sql` / `002_rls_units_tenant_rpc.sql` — Neon-adapted schema + tenant RPC
- `scripts/apply_neon_migrations.mjs` — apply Neon SQL via `DATABASE_URL`
- `lib/features/maintenance/data/maintenance_repository.dart` — FSM transitions + bytea photo upload/detail
- `lib/features/maintenance/data/contractor_repository.dart` — list/create/link contractors per property
- `lib/features/maintenance/presentation/ticket_detail_screen.dart` — action panel + history; data-URI photo strip
- `lib/features/maintenance/presentation/maintenance_action_dialogs.dart` — Assign/Start/Complete/Verify/Reject/Cancel
- `lib/features/tenants/data/tenant_onboarding_repository.dart` — detached Neon Auth sign-up + `register_tenant_account` RPC
- `.env.example` — `NEON_AUTH_URL`, `NEON_DATA_API_URL` (never `DATABASE_URL` in Flutter env)

## 3. Recently Implemented (Log)
- **[2026-08-04]:** Finished Supabase→Neon call-site cleanup (contractor, announcements, tenant portal bytea photos, Realtime stubbed). Resolved stash conflicts; removed Edge Function + `supabase_flutter`.
- **[2026-07-31]:** Fix contractor create RLS via migration `013` + `create_contractor_and_link` RPC (Supabase-era; port to Neon schema still pending).
- **[2026-07-31]:** Maintenance FSM (landlord-driven): Flutter action dialogs + history; tenant `maintenance_update` notices.

## 4. Current Working State & Pending Tasks
- [x] Resolve merge conflicts from Neon stash onto `feat/maintenance-fsm`
- [x] Neon client + env + README directed at Neon Auth/Data API
- [x] Finish remaining Supabase→Neon call-site cleanup (`_client.auth`, Realtime stubs, Storage uploads)
- [ ] Port maintenance FSM schema (contractors, `ticket_status_history`, photo `kind`, cancelled status) into `neon/migrations/`
- [ ] Optional later: contractors manage entry from property settings
- [ ] Optional later: SMS gateway for maintenance updates / Neon Realtime equivalent
- [ ] Do not commit accidental nested `web/` Flutter scaffold (untracked)
