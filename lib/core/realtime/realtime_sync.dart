import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/features/announcements/data/announcement_repository.dart';
import 'package:property_manager/features/maintenance/data/maintenance_repository.dart';
import 'package:property_manager/features/rent/data/rent_repository.dart';
import 'package:property_manager/features/tenant_portal/data/tenant_portal_repository.dart';
import 'package:property_manager/features/tenants/data/tenant_repository.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Tables whose changes should refresh a landlord's property views.
const _propertyTables = <String>[
  'units',
  'tenancies',
  'tenants',
  'rent_invoices',
  'payments',
  'payment_submissions',
  'maintenance_tickets',
  'announcements',
];

/// Tables whose changes should refresh a tenant's portal.
const _tenantTables = <String>[
  'rent_invoices',
  'payments',
  'payment_submissions',
  'maintenance_tickets',
  'announcements',
  'tenancies',
  'notifications',
];

/// Opens a Supabase Realtime channel for a property and invalidates the
/// property-scoped providers whenever a relevant row changes. Watch this in the
/// property hub so partial/paid changes and new tickets appear live.
final propertyRealtimeProvider =
    Provider.autoDispose.family<void, String>((ref, propertyId) {
  final client = ref.watch(supabaseClientProvider);

  void invalidateAll() {
    ref.invalidate(unitsProvider(propertyId));
    ref.invalidate(propertyRevenueProvider(propertyId));
    ref.invalidate(tenantsProvider(propertyId));
    ref.invalidate(activeTenanciesProvider(propertyId));
    ref.invalidate(ticketsProvider(propertyId));
    ref.invalidate(invoicesProvider(propertyId));
    ref.invalidate(pendingSubmissionsProvider(propertyId));
    ref.invalidate(announcementsProvider(propertyId));
  }

  final channel = client.channel('rt-property-$propertyId');
  for (final table in _propertyTables) {
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: table,
      callback: (_) => invalidateAll(),
    );
  }
  channel.subscribe();

  ref.onDispose(() {
    client.removeChannel(channel);
  });
});

/// Opens a Realtime channel for the signed-in tenant and refreshes the portal
/// data on any relevant change (payment confirmations, new notices, etc.).
final tenantPortalRealtimeProvider = Provider.autoDispose<void>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final uid = client.auth.currentUser?.id;

  final channel = client.channel('rt-tenant-portal-${uid ?? 'anon'}');
  for (final table in _tenantTables) {
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: table,
      callback: (_) => ref.invalidate(tenantPortalDataProvider),
    );
  }
  channel.subscribe();

  ref.onDispose(() {
    client.removeChannel(channel);
  });
});
