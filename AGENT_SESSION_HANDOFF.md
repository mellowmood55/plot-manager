# Agent Session Handoff — Plot Manager

**Date:** 2026-08-03  
**Branch to continue on:** `feat/maintenance-fsm`  
**Remote:** `https://github.com/mellowmood55/plot-manager.git`  
**Do not use `main` for this work** until you open a PR and merge.

This file is a portable summary of the Cursor agent session so you can resume on another machine.

---

## 1. What this project is

Flutter + Riverpod + Supabase property manager for Kenyan residential buildings:

- Landlord hub (properties, units, tenants, rent, maintenance, reports)
- Tenant portal (M-Pesa paste payments, tickets, notices)
- Supabase Auth, Postgres RLS, Storage (`ticket-photos`), Realtime, Edge Functions

High-level state for agents: see `PROJECT_STATE.md`. Feature list / changelog: `CHANGELOG.md`, `README.md`.

---

## 2. This session’s main deliverable — Maintenance FSM

Landlord-driven ticket lifecycle (no generic “Advance status”):

```
open → assigned → in_progress → done → verified
open → cancelled
assigned → reassign (stays assigned)
done → in_progress (reject / request fix)
```

### Database

| Migration | Purpose |
|-----------|---------|
| `012_maintenance_fsm.sql` | `contractors`, `property_contractors`, FSM columns, `cancelled` status, `ticket_photos.kind`, `ticket_status_history`, audit trigger + tenant `maintenance_update` notices |
| `013_contractor_create_rpc.sql` | `create_contractor_and_link` RPC — fixes RLS when adding a new contractor (`insert().select()` failed until the property link existed) |

Linked Supabase project ref (from local CLI): `wwytqyqivyhkwdonczcj`  
Migrations **012** and **013** were pushed to that remote during the session.

### Flutter

- `lib/features/maintenance/data/contractor_repository.dart` — list / browse / create via RPC / link
- `lib/features/maintenance/data/maintenance_repository.dart` — guarded `assignContractor`, `startWork`, `completeWork`, `verifyTicket`, `rejectWork`, `cancelTicket`, history
- `lib/features/maintenance/presentation/ticket_detail_screen.dart` — state action panel + history timeline
- `lib/features/maintenance/presentation/maintenance_action_dialogs.dart` — Assign / Start / Complete / Verify / Reject / Cancel
- `lib/features/maintenance/presentation/maintenance_board_screen.dart` — opens detail; shows contractor; **no Advance**
- Models/enums: `TicketStatus.cancelled`, `Contractor`, `TicketStatusHistoryEntry`
- Tenant Notices filter includes `maintenance_update`

### Bug fixed in session

Adding a new contractor from Assign dialog hit:

`new row violates row-level security policy for table "contractors"`

Cause: PostgREST `INSERT … RETURNING` needs SELECT; SELECT required an existing `property_contractors` link. Fixed with migration **013** + RPC in `ContractorRepository.createAndLink`.

---

## 3. Other work likely on the same branch (uncommitted / earlier plans)

The working tree also contains earlier features that may ship on this branch (wizard capacity, dual theme, tab search, rent portal enhancements, migrations 004–011, desktop/web/linux/macos scaffolding, etc.). Treat `CHANGELOG.md` + `git log` / `git diff main...HEAD` as the source of truth after push.

Optional follow-ups (not done):

- [ ] Contractors manage screen from property settings
- [ ] SMS for maintenance updates (in-app notices only today)
- [ ] Open PR: `feat/maintenance-fsm` → `main`

---

## 4. Clone this branch and continue (new machine)

### A. Clone only the feature branch

```bash
git clone -b feat/maintenance-fsm --single-branch https://github.com/mellowmood55/plot-manager.git
cd plot-manager
```

### B. Or clone full repo, then check out the branch

```bash
git clone https://github.com/mellowmood55/plot-manager.git
cd plot-manager
git fetch origin
git checkout feat/maintenance-fsm
```

### C. Flutter + env setup

1. Install Flutter (stable) and run `flutter pub get`.
2. Copy env template: `cp .env.example .env` (Windows: copy `.env.example` → `.env`).
3. Fill **hosted** Supabase URL + anon key (never commit `.env`).
4. Link Supabase CLI if you will push more migrations:

   ```bash
   npx supabase login
   npx supabase link --project-ref <your-project-ref>
   npx supabase db push --linked --yes
   ```

5. Run: `flutter run` (device/emulator of choice).
6. In Cursor, open this folder and point the agent at `PROJECT_STATE.md` + this handoff file first.

### D. Keep working off `main`

```bash
# Always start new work from an updated main, then a new branch
git checkout main
git pull origin main
git checkout -b feat/your-next-task

# Or continue on this branch
git checkout feat/maintenance-fsm
git pull origin feat/maintenance-fsm
```

### E. Push and open a PR (when ready)

```bash
git push -u origin feat/maintenance-fsm
gh pr create --base main --head feat/maintenance-fsm --title "feat: maintenance FSM + recent hub/rent work" --body "..."
```

Do **not** merge locally to `main` unless that is your explicit workflow; prefer GitHub PR review.

---

## 5. Quick verification checklist (after clone)

- [ ] Hot restart / full restart after pulling Dart + migrations
- [ ] Landlord: open ticket → Assign contractor (Add new) → Start → Complete (notes + cost + photo) → Verify
- [ ] Reject from `done` returns to `in_progress`; history timeline fills
- [ ] Tenant Notices shows work started / completed (`maintenance_update`)
- [ ] `flutter analyze lib/features/maintenance` is clean

---

## 6. Agent protocol for the next machine

1. Read `PROJECT_STATE.md` before broad codebase scans.
2. Stay on a feature branch (`feat/…`); never commit directly to `main`.
3. After code changes, update `PROJECT_STATE.md` and `CHANGELOG.md`.
4. New Supabase schema → new migration file under `supabase/migrations/`, then `npx supabase db push --linked --yes`.
5. Do not commit `.env` or service-role keys.
