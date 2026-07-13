# Changelog

All notable changes to this project will be documented in this file.

## [Unreleased]

### Added

- README: full deploy steps for `create-tenant-account` Edge Function (CLI link, secrets, verify)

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

1. Run SQL: `001`, `002`, `003` (or only `003` if prior already applied)
2. Optionally deploy `supabase/functions/create-tenant-account`
3. New property: set 4 units/floor → add A-001…A-004 then B-001 on floor 1; reject 5th on floor 0
4. Type `a1` on floor 0 → stores `A-001`
5. Units list: no yellow overflow stripes
6. Register tenant on vacant unit (with or without Edge Function)
7. Maintenance: open create → cancel → no red screen; create with photo
8. Reports filters + notifications bell
9. Tenant login → portal → change password
