# Changelog

All notable changes to this project will be documented in this file.

## [Unreleased]

### Fixed

- Property create RLS 42501: SELECT policy now allows `owner_id = auth.uid()` directly so INSERT…RETURNING works; added `002_fix_properties_rls.sql` and profile self-upsert before create

### Added

- Flutter app scaffold (`property_manager`) with Riverpod, go_router, supabase_flutter, dotenv, Comic Neue theme
- Supabase migration `001_initial_schema.sql`: enums, properties, unit_types, units, tenants, tenancies, condition reports, maintenance, rent invoices/payments, triggers, RLS, storage buckets
- Auth (email/password signup & login) with landlord profile hook
- Property wizard: building details + fixed unit-type rents
- Units CRUD with floor/type/condition; vacancy board
- Tenant registry and assign/vacate (move-out inspection creates damage tickets)
- Maintenance board with status advancement
- Rent ledger: monthly invoice generation + cash payment stub
- README setup instructions

### Manual test checklist

1. Create Supabase project and run `supabase/migrations/001_initial_schema.sql`
2. Put URL + anon key in `.env`
3. `flutter run` → sign up landlord
4. Add property with ≥2 unit types and rents
5. Add units on different floors; confirm rent is read-only from type
6. Register tenant → assign to vacant unit → unit shows occupied
7. Move-out with a blocking damage → tickets created; unit under_maintenance or vacant
8. Advance ticket to verified → unit returns vacant if no active tenancy
9. Generate month invoices → record cash → status paid
