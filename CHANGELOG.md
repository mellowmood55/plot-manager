# Changelog

All notable changes to this project will be documented in this file.

## [Unreleased]

### Changed

- Migrated backend from Supabase to Neon Auth + Neon Data API
- Removed `supabase_flutter`, `supabase/` tree, and Edge Function deploy docs
- Tenant registration now uses detached Neon Auth sign-up + `register_tenant_account` RPC
- Ticket/condition photos stored in Postgres `bytea` columns (no Supabase Storage)
- Realtime live-sync stubbed (pull-to-refresh until Neon-compatible sync exists)

### Added

- `lib/core/neon/neon_client.dart` — Better Auth HTTP + PostgREST Data API client
- `neon/migrations/` adapted schema (FK to `neon_auth.user`, photo blobs, tenant RPC)

## [Previous]

### Added

- Migration `013_contractor_create_rpc.sql`: `create_contractor_and_link` RPC (fixes RLS on new contractor create)
- Migration `012_maintenance_fsm.sql`: contractors directory, ticket FSM fields, `cancelled` status, `ticket_status_history`, completion photo kind, tenant work notices
- Landlord maintenance FSM: Assign / Start / Complete / Verify / Reject / Cancel dialogs (no Advance button); status history timeline
- Migration `011_partial_promises_month_notice.sql`: `promised_balance_due_on`, invoice `balance_due_on`, `allow_partial_promises`, RPC `notify_month_rent_due` (all tenants, due by the 5th)
- Tenant M-Pesa submit auto-fills remaining balance; partial payments require a promise date (1–2 weeks / day-21 rules)
- Landlord Rent: elevated **Compose / Send Reminders** above Pending/Partial/Paid; Partial cards show balance due-by date
- Phone-style property Settings hub (Appearance, Rent & reminders, Payments, Building profile, Notifications)
- Hub tab search bars (Overview, Units, Tenants, Maintain, Rent) via shared `TabSearchField`
- Units tab grid view (2 columns)
- Add-unit auto-advances to the next floor when the current floor is full
- Migration `010_unique_tenant_identity.sql`: unique phone + non-empty national ID per property
- Password visibility toggle on login, signup, and tenant portal
- Rent ledger: **Pending** (unpaid), **Partial** (balance remaining), **Paid** (full)
- Dual themes: dark cyan (default) and light white, with AppBar / settings / tenant portal toggle (`themeModeProvider` + `shared_preferences`)
- Migration `009_unique_property_name.sql`: unique property name per owner (case-insensitive); wizard suggests `Name 2`, `Name 3`… on conflict
- Property hub: swipe between Overview / Units / Tenants / Maintain / Rent / Reports via PageView
- Reports: CSV + PDF export (share sheet) of full property snapshot
- Migration `008_smart_reminders_submissions.sql`: `allow_settled_submissions`, balance-aware `send_rent_reminders` (skips paid), `send_custom_rent_notices` RPC
- Phone-like reminder composer (All / All except / Selected + due date + placeholders)
- Tenant portal: **My Home** branding; block M-Pesa submit when current month is cleared (unless landlord reopens)
- Settings: toggle “Allow extra payments this month”
- Script `scripts/wipe_all_data.sql` for full Auth + business data wipe

### Fixed

- Add Property wizard no longer skips the units-per-floor capacity step (advance guard + per-step validation)
- Units “Add unit” FAB disabled when total floor capacity is full
- Sign-in requiring a second tap: GoRouter now refreshes when `profileProvider` settles; login unfocuses keyboard on submit

- Migration `006_settings_scope_reminders.sql`: `properties.rent_reminder_day`, maintenance ticket `scope` (unit/common) with nullable `unit_id` + updated insert RLS, and `send_rent_reminders()` security-definer RPC (in-app, per-period deduped)
- Migration `007_realtime.sql`: relevant tables added to the `supabase_realtime` publication (idempotent)
- Live auto-refresh via Supabase Realtime: property hub and tenant portal invalidate their providers on any relevant DB change (`lib/core/realtime/realtime_sync.dart`)
- Overview: per-unit-type cards showing occupied/vacant counts, tap-through to the Units tab filtered by type
- Units tab: optional type filter (clearable chip); wizard now seeds Bedsitter / 1 Bedroom / 2 Bedroom
- Maintenance: unit vs common-area scope — tenants raise unit tickets only; landlords can raise common-area tickets (no unit)
- Rent: prorated first-month invoice (full if registered on/before the 15th, otherwise remaining days), auto-generated on app open (client catch-up) — the Generate button is removed; Pending/Paid tabs with partial highlighted
- Property settings screen: configurable monthly rent-reminder day + "Send reminders now"; reminders also auto-fire on/after the configured day; tenant portal surfaces rent reminders in Notices
- Migration `004_payments_notices_submissions.sql`: `payment_submissions` (tenant→landlord, owner-notify trigger, RLS) and `announcements` (landlord→tenants, RLS)
- Migration `005_tenant_ticket_photos.sql`: tenants can attach/view photos on tickets for their own unit
- M-Pesa SMS parser (`lib/core/utils/mpesa_parser.dart`) extracting amount + receipt
- Property wizard: Uniform (default) vs Custom units-per-floor toggle
- Units tab: tap-through unit detail (tenant, rent due/paid, invoice history) + separate Total revenue card
- Tenants tab: tap-through tenant detail (contacts, current unit, rent snapshot, invoices, tickets)
- Rent tab: partial + M-Pesa paste payment dialog; Pending confirmations section (confirm/reject tenant submissions)
- Maintenance tab: tap-through ticket detail (creator, apartment, issue, photo gallery, status timeline) with advance/set-status
- Reports tab: segmented, independently scrollable sections (Units/Tenants/Tickets/Invoices) with per-section filters + revenue/KPI strip
- Tenant portal (tabbed): lease/home, rent view + M-Pesa submission, own-unit maintenance requests with photos, notices, profile
- Landlord announcements composer on the property hub
- README: full deploy steps for `create-tenant-account` Edge Function (CLI link, secrets, verify)

### Fixed

- Property hub now has an explicit back-to-properties button; creating a property uses `pushReplacement` so Home stays reachable

### Fixed

- Units list overflow (ListTile trailing) replaced with GlowCard rows
- Maintenance create cancel crash: dedicated CreateTicketScreen (no disposed controllers in sheet)
- Property create RLS 42501: SELECT policy now allows `owner_id = auth.uid()` directly; `002_fix_properties_rls.sql`

### Added

- Migration `003_unit_capacity_format_notifications.sql`: `units_per_floor`, `unit_code_format`, notifications, capacity/code triggers, ticket access/urgency fields
- Unit code engine (`LETTER-###`, floor letter A/B/…, normalize A1→A-001, suggest next, capacity)
- Property wizard step for per-floor unit capacity + format preview
- Register tenant flow (vacant unit required) + Edge Function `create-tenant-account` (email + password = phone digits)
- Tenant portal (unit summary + change password)
- Property hub tabs: Overview | Units | Tenants | Maintain | Rent | Reports
- Reports with smart filters + relationship rows
- Notifications / alerts screen + bell on home/property
- Maintenance tickets with camera/gallery photos, severity, access notes
- GlowCard UI system across lists

### Manual test checklist

1. Apply `neon/migrations/001` then `002`
2. Copy `.env.example` → `.env` with Neon Auth + Data API URLs
3. New property: set 4 units/floor → add A-001…A-004 then B-001 on floor 1; reject 5th on floor 0
4. Type `a1` on floor 0 → stores `A-001`
5. Units list: no yellow overflow stripes
6. Register tenant on vacant unit (Neon Auth + RPC)
7. Maintenance: open create → cancel → no red screen; create with photo
8. Reports filters + notifications bell
9. Tenant login → portal → change password (current + new)
