# Nyumba / Plot Manager - Implemented Features Documentation

This document describes what is currently implemented in the project across Flutter app flows, Supabase backend, data model, and platform setup.

## 1) Project Overview

`plot-manager` is a Flutter + Supabase property management MVP focused on apartment operations:

- Landlord auth and profile handling
- Property onboarding with floor capacity and unit code rules
- Unit lifecycle (vacant/occupied/maintenance)
- Tenant registration and tenancy assignment
- Maintenance ticketing and move-out inspections
- Rent invoicing and cash payment recording
- Alerts/notifications
- Tenant self-service portal (basic)
- Reports/search/filter dashboard

Primary stack:

- Flutter (`flutter_riverpod`, `go_router`)
- Hosted Supabase Auth + Postgres + Storage + Edge Functions (no local Docker stack)
- Feature-first Flutter modules in `lib/features/*`

Deploy Edge Functions to the cloud with `npx supabase functions deploy <name> --use-api`. See `README.md` for setup.

## 2) App Architecture and Routing

### 2.1 App bootstrap

- App starts in `lib/main.dart`, initializes Supabase via `.env` (`SUPABASE_URL`, `SUPABASE_ANON_KEY`).
- If env is missing, app still boots with placeholder keys so UI can load and fail gracefully on API calls.

### 2.2 State and dependency injection

- Riverpod providers are used for repositories and async data:
  - Auth/profile providers
  - Property/unit/tenant/rent/maintenance providers
  - Notifications provider

### 2.3 Navigation and access control

`lib/core/router/app_router.dart` enforces role-aware navigation:

- Unauthenticated users are redirected to `/login`
- Logged-in landlord/caretaker users access landlord app routes
- Logged-in tenant users are redirected to `/tenant-portal`
- Tenant users are blocked from landlord screens; landlords are blocked from tenant portal

Implemented routes include:

- Auth: `/login`, `/signup`
- Home: `/`
- Alerts: `/notifications`
- Tenant portal: `/tenant-portal`
- Property flows:
  - `/properties/new`
  - `/properties/:propertyId`
  - `/properties/:propertyId/units`
  - `/properties/:propertyId/units/new`
  - `/properties/:propertyId/tenants`
  - `/properties/:propertyId/tenants/register`
  - `/properties/:propertyId/maintenance`
  - `/properties/:propertyId/maintenance/new`
  - `/properties/:propertyId/rent`
  - `/properties/:propertyId/units/:unitId/move-out`

## 3) Authentication and Profile Features

### 3.1 Landlord account lifecycle

Implemented in `features/auth`:

- Landlord signup with full name, email, password
- Landlord sign-in with email/password
- Sign-out from app bars/home/tenant portal
- Form validation:
  - Email format check (`contains('@')`)
  - Minimum password length (6)

### 3.2 Profile bootstrap and role usage

- Auth metadata carries `full_name` and `role` at signup.
- `AuthRepository.ensureProfile()` ensures a `profiles` row exists (fallback for missed auth triggers).
- `profileProvider` loads user role and drives router access.

## 4) Home and Property Portfolio

### 4.1 Home dashboard (landlord)

`features/home/presentation/home_shell.dart`:

- Greeting with profile full name
- Property list with key metadata:
  - Name
  - Town/county (if available)
  - Floors count
- Pull-to-refresh for property list
- Fast actions:
  - Add property
  - Alerts
  - Sign out

### 4.2 Property repository capabilities

`PropertyRepository` supports:

- List properties
- Get a single property
- List unit types
- Create property + unit types in one flow (`createPropertyWithUnitTypes`)

## 5) Property Onboarding Wizard

`features/properties/presentation/add_property_wizard.dart` implements a 4-step guided flow.

### 5.1 Step 1 - Building details

- Property name, address
- Town, county
- Top floor index (`0` = ground-only building)
- Optional M-Pesa collection fields:
  - Paybill
  - Till number

### 5.2 Step 2 - Floor capacity and unit code convention

- Per-floor max unit capacity configuration
- Bulk default capacity apply across floors
- Explicit `LETTER-###` code format preview (A-001, B-001, ...)

### 5.3 Step 3 - Unit types and fixed rents

- Add/remove unit types
- Define fixed KES rent per unit type
- Validates at least one type with positive rent

### 5.4 Step 4 - Confirmation and creation

- Shows configured floors/capacity and unit type rent summary
- Creates property and unit types
- Redirects to the property hub

## 6) Property Hub and Overview

`features/properties/presentation/property_hub_screen.dart` is the central per-property workspace.

Tabs implemented:

- Overview
- Units
- Tenants
- Maintain
- Rent
- Reports

Overview computes and displays:

- Occupancy percentage
- Occupied/vacant/unit totals
- Unit type rent cards
- Property address (if present)

## 7) Unit Management

### 7.1 Unit data model and status

Units include:

- Code (`A-001` pattern)
- Floor
- Unit type and inherited rent
- Status (`vacant`, `occupied`, `under_maintenance`, `reserved`)
- Condition (`excellent`, `good`, `fair`, `poor`, `needs_repair`)
- Condition notes / last inspection timestamp
- Active tenant name (derived via tenancies join)

### 7.2 Unit list screen

`features/units/presentation/units_screen.dart`:

- List all units per property
- Visual status chips and color coding
- Shows code, floor, type, rent, tenant name, condition
- Pull-to-refresh
- Context actions:
  - If vacant -> Register tenant
  - If occupied -> Move-out inspection

### 7.3 Add unit flow

`features/units/presentation/add_unit_screen.dart`:

- Select floor constrained by property floors
- Automatic code suggestion based on floor letter and first free sequence
- Manual code normalization (accepts `A1`, `a001`, etc., stores canonical format)
- Select unit type (rent shown from type snapshot)
- Set initial condition + notes
- Enforces floor capacity (cannot exceed configured max)

### 7.4 Unit code helper utilities

`lib/core/utils/unit_code.dart` implements:

- `letterForFloor()` mapping (0 -> A, 1 -> B, ...)
- Code formatting and normalization
- Next free sequence suggestion per floor
- Used unit counts per floor
- Default/per-floor map helpers

## 8) Tenant Registry and Tenancy Assignment

### 8.1 Tenant registry

`features/tenants/presentation/tenant_registry_screen.dart`:

- Lists all tenants in property
- Shows active unit assignment status (`Unit X` or `No active unit`)
- Pull-to-refresh across tenant and active tenancy datasets
- Entry point to tenant registration flow

### 8.2 Register tenant with account provisioning

`features/tenants/presentation/register_tenant_screen.dart`:

- Select vacant unit
- Capture tenant details:
  - Full name, phone, email
  - National ID
  - Alt phone
  - Next-of-kin name and phone
  - Deposit amount and paid toggle
- Calls Edge Function `create-tenant-account` to:
  - Create Supabase Auth tenant user
  - Create/normalize profile as role `tenant`
  - Insert tenant record
  - Create active tenancy using unit rent snapshot
- UX message communicates login credentials:
  - Username: tenant email
  - Initial password: phone digits

### 8.3 Fallback onboarding path

If Edge Function is unavailable (404/network/function missing), fallback logic performs:

- Local tenant row creation
- Local tenancy creation
- Unit occupancy via tenancy trigger behavior
- Warning that login provisioning requires deployed Edge Function

### 8.4 Assign existing tenant to vacant unit

`features/tenants/presentation/assign_tenant_screen.dart` (implemented screen):

- Select vacant unit and existing tenant
- Optional deposit + paid flag
- Creates active tenancy with rent snapshot from selected unit

Note: Router currently does not expose `/properties/:propertyId/assign`, although this screen exists.

## 9) Maintenance and Inspections

### 9.1 Maintenance board

`features/maintenance/presentation/maintenance_board_screen.dart`:

- Lists maintenance tickets
- Filters by ticket status
- Displays unit, category, severity, block-letting flag, description
- Status progression action (`open -> assigned -> in_progress -> done -> verified`)
- Pull-to-refresh

### 9.2 Create maintenance ticket

`features/maintenance/presentation/create_ticket_screen.dart`:

- Select unit
- Choose category (window, plumbing, electrical, door, paint, ceiling, other)
- Choose severity (low/medium/high)
- Enter title/description/access notes/urgency note
- Toggle `blocks re-letting`
- Attach photos from:
  - Camera
  - Gallery
- Uploads photos to Supabase Storage (`ticket-photos` bucket) and links records in `ticket_photos`
- Creates in-app notification after ticket creation

### 9.3 Move-out inspection flow

`features/inspections/presentation/move_out_inspection_screen.dart`:

- Select resulting unit condition
- Capture inspection notes
- Add damage lines with category/title/details and block-letting flag
- On submit:
  - Creates `condition_reports` record
  - Creates one maintenance ticket per damage line
  - Vacates active tenancy (if present)
  - Refreshes units/tickets/tenancies

## 10) Rent and Payment Features

### 10.1 Invoice generation

`features/rent/data/rent_repository.dart`:

- For each active tenancy in a property, generates monthly invoice for current month
- Due date set to day 5 of that month
- Uses `(tenancy_id, year, month)` uniqueness to avoid duplicates

### 10.2 Rent ledger UI

`features/rent/presentation/rent_screen.dart`:

- List invoices with:
  - Unit and tenant
  - Period
  - Paid vs total amount
  - Status chip (`pending/partial/paid/overdue/cancelled`)
- Action to generate current month invoices
- Pull-to-refresh

### 10.3 Cash payment recording

- "Record cash" action posts full remaining amount to `payments`
- DB trigger updates invoice totals/status automatically:
  - `paid` when fully covered
  - `partial` when partially covered

Current scope note:

- M-Pesa STK/C2B callbacks are not yet implemented in app logic.
- Schema includes fields for mpesa references on `payments`.

## 11) Notifications / Alerts

### 11.1 Notification model and policies

Migration 003 adds `notifications` table with RLS:

- Users can read/update/insert their own notifications only
- Indexed by `(user_id, created_at desc)`

### 11.2 Notifications UI

`features/notifications/presentation/notifications_screen.dart`:

- Lists latest notifications
- Marks unread notifications as read on tap
- Pull-to-refresh
- Shows migration hint if table is missing

### 11.3 Notification producers

Implemented notification creation points:

- Tenant registration in Edge Function
- Ticket creation in app flow

## 12) Reports and Operational Analytics

`features/reports/presentation/reports_screen.dart` provides in-app reporting:

- KPI cards:
  - Occupancy %
  - Open tickets count
  - Overdue invoices count
- Search across:
  - Tenants
  - Units
  - Tickets
  - Invoices
- Filters:
  - Unit status
  - Floor
  - Ticket severity
  - Invoice status
- Joined listing sections:
  - Units
  - Tenant-unit mapping
  - Tickets
  - Rent invoices

## 13) Tenant Portal

`features/tenant_portal/presentation/tenant_portal_screen.dart`:

- Tenant profile view (name)
- Active unit display
- Rent snapshot display from active tenancy
- Password change flow for tenant login account
- Tenant sign-out action

## 14) Supabase Backend Implementation

## 14.1 SQL migration 001 (core schema + triggers + RLS + storage)

Implemented database objects include:

- Enums:
  - app roles, unit status/condition
  - ticket status/severity
  - inspection events
  - invoice statuses
- Core tables:
  - `profiles`, `properties`, `property_members`
  - `unit_types`, `units`
  - `tenants`, `tenancies`
  - `condition_reports`, `condition_photos`
  - `maintenance_tickets`, `ticket_photos`
  - `rent_invoices`, `payments`
- Business triggers:
  - Auto profile creation on new auth user
  - Unit floor validation
  - Unit status sync on tenancy create/vacate
  - Unit condition sync from condition reports
  - Ticket timestamp touch on update
  - Unit release when blocking tickets are resolved
  - Invoice paid/partial status update on payment insert
- Storage buckets:
  - `unit-conditions`
  - `ticket-photos`
- RLS policies:
  - Owner/member/tenant-scoped access across all modules

### 14.2 SQL migration 002 (RLS fix)

Improvements:

- Fixes property select policy behavior for owner visibility after insert
- Reaffirms function grants and security definer configuration
- Keeps self profile insert path open for trigger-miss fallback

### 14.3 SQL migration 003 (capacity/codes/notifications)

Adds:

- `properties.units_per_floor`
- `properties.unit_code_format`
- `maintenance_tickets.access_notes`
- `maintenance_tickets.urgency_note`
- `notifications` table + RLS
- DB function and trigger to validate:
  - Per-floor unit capacity
  - Floor-letter code correctness
  - Sequence range within floor capacity
  - Canonical unit code formatting

## 15) Edge Function: create-tenant-account

`supabase/functions/create-tenant-account/index.ts` implements secure tenant provisioning (deployed to **hosted** Supabase; Docker not required):

```bash
npx supabase functions deploy create-tenant-account --use-api
```

Behaviour:

- Authenticates caller from bearer token
- Confirms caller is property owner/member
- Validates unit belongs to property and is vacant
- Creates tenant auth user (email confirmed)
- Ensures profile is role `tenant`
- Inserts tenant + active tenancy with rent snapshot
- Creates notification back to caller
- Returns created IDs for app use

## 16) UI System and UX Infrastructure

Shared UX components:

- `PulseBackground` radial dark gradient
- `GlowCard` reusable elevated content card
- `SectionHeader`, `StatusChip`, `PrimaryCtaBar`
- Snackbar helper for success/error messaging

Theme system:

- Centralized color tokens (`AppColors`)
- Material 3 dark theme
- Consistent input/button/chip styles
- Comic Neue typography via Google Fonts

## 17) Platform Support in Repository

The repository currently includes platform scaffolding for:

- Android (existing Flutter default)
- iOS (existing Flutter default)
- Web (added files in `web/`)
- Windows desktop (added files in `windows/`)

No platform-specific business logic differences are implemented yet; features are implemented at shared Flutter layer.

## 18) Current Scope Boundaries (Implemented vs Not Yet)

Implemented now:

- End-to-end landlord workflows for onboarding property, units, tenants, maintenance, rent ledger, reports
- Tenant auth account creation via Edge Function
- Tenant portal basics
- Notifications and read/unread handling
- Data integrity via DB triggers and RLS

Not yet implemented (or explicitly marked later):

- In-app M-Pesa STK push and callback orchestration
- SMS/USSD fallback channel flows
- Advanced caretaker workflows in UI (role exists in model/policies)
- Full media retrieval viewers for uploaded photos
- Automated background invoice overdues/escalation jobs

## 19) Module Map (Quick Reference)

- App shell and routing:
  - `lib/main.dart`
  - `lib/app.dart`
  - `lib/core/router/app_router.dart`
- Auth:
  - `lib/features/auth/*`
- Properties:
  - `lib/features/properties/*`
- Units:
  - `lib/features/units/*`
- Tenants:
  - `lib/features/tenants/*`
- Maintenance/inspections:
  - `lib/features/maintenance/*`
  - `lib/features/inspections/*`
- Rent:
  - `lib/features/rent/*`
- Reports:
  - `lib/features/reports/*`
- Notifications:
  - `lib/features/notifications/*`
- Tenant portal:
  - `lib/features/tenant_portal/*`
- Shared models/widgets:
  - `lib/shared/models/*`
  - `lib/shared/widgets/*`
- Supabase:
  - `supabase/migrations/*`
  - `supabase/functions/create-tenant-account/index.ts`

