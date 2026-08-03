# Project State & Context Log

## 1. High-Level Architecture & Stack
- **Framework/Tech:** Flutter (Riverpod) + Supabase (Postgres, Auth, Storage, Realtime, Edge Functions)
- **Key Patterns:** Feature-first folders (`lib/features/<name>/{data,presentation}`), repository providers, GoRouter, Kenyan landlord/tenant property ops (M-Pesa paste, in-app notices)
- **Branch:** `feat/maintenance-fsm`

## 2. Core File Map
- `AGENT_SESSION_HANDOFF.md` — portable agent chat summary + clone/continue guide for transferring machines
- `supabase/migrations/012_maintenance_fsm.sql` — contractors, property_contractors, ticket FSM columns, `cancelled` enum, ticket_photos.kind, ticket_status_history + audit/notify trigger
- `supabase/migrations/013_contractor_create_rpc.sql` — `create_contractor_and_link` RPC (contractor create RLS fix)
- `lib/features/maintenance/data/maintenance_repository.dart` — guarded transitions (assign/start/complete/verify/reject/cancel), history list, completion photo upload
- `lib/features/maintenance/data/contractor_repository.dart` — list/create/link contractors per property
- `lib/features/maintenance/presentation/ticket_detail_screen.dart` — action panel + history timeline (no Advance)
- `lib/features/maintenance/presentation/maintenance_action_dialogs.dart` — Assign/Start/Complete/Verify/Reject/Cancel dialogs
- `lib/features/maintenance/presentation/maintenance_board_screen.dart` — board opens detail; shows contractor; no Advance
- `lib/shared/models/enums.dart` / `models.dart` — `TicketStatus.cancelled`, `Contractor`, `TicketStatusHistoryEntry`, extended `MaintenanceTicket`
- `lib/features/tenant_portal/presentation/tenant_portal_screen.dart` — Notices includes `maintenance_update`

## 3. Recently Implemented (Log)
- **[2026-07-31]:** Fix contractor create RLS via migration `013` + `create_contractor_and_link` RPC (insert+select was blocked until property link existed).
- **[2026-07-31]:** Maintenance FSM (landlord-driven): migration 012 pushed to linked project `wwytqyqivyhkwdonczcj`; Flutter action dialogs + history; tenant `maintenance_update` notices; CHANGELOG updated. Advance status removed from board/detail.

## 4. Current Working State & Pending Tasks
- [x] Migration 012 (contractors, FSM fields, history, cancelled, photo kind)
- [x] ContractorRepository + guarded MaintenanceRepository transitions + models
- [x] Replace Advance with state action panel + dialogs + history timeline
- [x] Tenant maintenance_update notices + CHANGELOG + push migration 012
- [x] Fix new-contractor RLS (`013` RPC)
- [ ] Optional later: contractors manage entry from property settings
- [ ] Optional later: SMS gateway for maintenance updates
