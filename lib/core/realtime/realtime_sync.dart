import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Neon Data API has no Supabase-style Realtime channels yet.
/// Providers are kept so hub/portal watch sites compile; pull-to-refresh
/// remains the live-update path until a Neon-compatible sync is added.
final propertyRealtimeProvider =
    Provider.autoDispose.family<void, String>((ref, propertyId) {});

final tenantPortalRealtimeProvider = Provider.autoDispose<void>((ref) {});
