import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final tenantRepositoryProvider = Provider<TenantRepository>((ref) {
  return TenantRepository(ref.watch(supabaseClientProvider));
});

final tenantsProvider =
    FutureProvider.autoDispose.family<List<Tenant>, String>((ref, propertyId) {
  return ref.watch(tenantRepositoryProvider).listTenants(propertyId);
});

final activeTenanciesProvider =
    FutureProvider.autoDispose.family<List<Tenancy>, String>((ref, propertyId) {
  return ref.watch(tenantRepositoryProvider).listActiveTenancies(propertyId);
});

class TenantRepository {
  TenantRepository(this._client);

  final SupabaseClient _client;

  Future<List<Tenant>> listTenants(String propertyId) async {
    final rows = await _client
        .from('tenants')
        .select()
        .eq('property_id', propertyId)
        .order('full_name');
    return (rows as List)
        .map((e) => Tenant.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<Tenant> createTenant({
    required String propertyId,
    required String fullName,
    required String phone,
    String? altPhone,
    String? nationalId,
    String? email,
    String? nextOfKinName,
    String? nextOfKinPhone,
  }) async {
    final row = await _client
        .from('tenants')
        .insert({
          'property_id': propertyId,
          'full_name': fullName.trim(),
          'phone': phone.trim(),
          'alt_phone': altPhone?.trim(),
          'national_id': nationalId?.trim(),
          'email': email?.trim(),
          'next_of_kin_name': nextOfKinName?.trim(),
          'next_of_kin_phone': nextOfKinPhone?.trim(),
        })
        .select()
        .single();
    return Tenant.fromJson(row);
  }

  Future<Tenancy> assignTenant({
    required String unitId,
    required String tenantId,
    required DateTime startDate,
    required double rentKesSnapshot,
    double? depositKes,
    bool depositPaid = false,
  }) async {
    final row = await _client
        .from('tenancies')
        .insert({
          'unit_id': unitId,
          'tenant_id': tenantId,
          'start_date': startDate.toIso8601String().split('T').first,
          'rent_kes_snapshot': rentKesSnapshot,
          'deposit_kes': depositKes,
          'deposit_paid': depositPaid,
          'is_active': true,
        })
        .select('*, tenants (*), units ( code )')
        .single();
    return Tenancy.fromJson(row);
  }

  Future<void> vacateTenancy(String tenancyId, {DateTime? endDate}) async {
    await _client.from('tenancies').update({
      'is_active': false,
      'end_date': (endDate ?? DateTime.now()).toIso8601String().split('T').first,
    }).eq('id', tenancyId);
  }

  Future<List<Tenancy>> listActiveTenancies(String propertyId) async {
    final rows = await _client
        .from('tenancies')
        .select('*, tenants (*), units!inner ( code, property_id )')
        .eq('is_active', true)
        .eq('units.property_id', propertyId);
    return (rows as List)
        .map((e) => Tenancy.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<Tenancy?> activeTenancyForUnit(String unitId) async {
    final row = await _client
        .from('tenancies')
        .select('*, tenants (*), units ( code )')
        .eq('unit_id', unitId)
        .eq('is_active', true)
        .maybeSingle();
    if (row == null) return null;
    return Tenancy.fromJson(row);
  }
}
