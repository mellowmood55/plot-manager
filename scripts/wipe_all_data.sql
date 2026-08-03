-- ONE-SHOT wipe for fresh testing. Do NOT add to migration history as a
-- deployable migration — run manually against hosted SQL when needed.
-- Clears ALL business data AND Auth users (forces re-signup).

truncate table
  public.ticket_photos,
  public.condition_photos,
  public.condition_reports,
  public.payments,
  public.payment_submissions,
  public.rent_invoices,
  public.maintenance_tickets,
  public.announcements,
  public.notifications,
  public.tenancies,
  public.tenants,
  public.units,
  public.unit_types,
  public.property_members,
  public.properties,
  public.profiles
cascade;

delete from auth.users;
