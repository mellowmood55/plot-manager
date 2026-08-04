import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:postgrest/postgrest.dart';
import 'package:property_manager/core/neon/neon_client.dart';
import 'package:property_manager/features/rent/data/rent_repository.dart';
import 'package:property_manager/shared/models/models.dart';

final tenantRepositoryProvider = Provider<TenantRepository>((ref) {
  return TenantRepository(ref.watch(neonClientProvider));
});

final tenantsProvider =
    FutureProvider.autoDispose.family<List<Tenant>, String>((ref, propertyId) {
  return ref.watch(tenantRepositoryProvider).listTenants(propertyId);
});

final activeTenanciesProvider =
    FutureProvider.autoDispose.family<List<Tenancy>, String>((ref, propertyId) {
  return ref.watch(tenantRepositoryProvider).listActiveTenancies(propertyId);
});

final tenantDetailProvider =
    FutureProvider.autoDispose.family<TenantDetail, String>((ref, tenantId) {
  return ref.watch(tenantRepositoryProvider).getTenantDetail(tenantId);
});

/// Full snapshot for one tenant's detail screen.
class TenantDetail {
  const TenantDetail({
    required this.tenant,
    required this.invoices,
    required this.tickets,
    this.tenancy,
  });

  final Tenant tenant;
  final Tenancy? tenancy;
  final List<RentInvoice> invoices;
  final List<MaintenanceTicket> tickets;

  double get rentPaidKes =>
      invoices.fold(0, (sum, i) => sum + i.amountPaidKes);

  double get rentDueKes => invoices.fold(0, (sum, i) => sum + i.balanceKes);
}

class TenantRepository {
  TenantRepository(this._client);

  final NeonClient _client;

  Future<List<Tenant>> listTenants(String propertyId) async {
    final db = await _client.db();
    final rows = await db
        .from('tenants')
        .select()
        .eq('property_id', propertyId)
        .order('full_name');
    return (rows as List)
        .map((e) => Tenant.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<bool> isPhoneAvailable(
    String propertyId,
    String phone, {
    String? excludeTenantId,
  }) async {
    final normalized = phone.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    final db = await _client.db();
    final rows = await db
        .from('tenants')
        .select('id, phone')
        .eq('property_id', propertyId);
    for (final row in rows as List) {
      final map = Map<String, dynamic>.from(row as Map);
      final id = map['id'] as String?;
      if (excludeTenantId != null && id == excludeTenantId) continue;
      final existing = (map['phone'] as String? ?? '').trim().toLowerCase();
      if (existing == normalized) return false;
    }
    return true;
  }

  Future<bool> isNationalIdAvailable(
    String propertyId,
    String nationalId, {
    String? excludeTenantId,
  }) async {
    final normalized = nationalId.trim().toLowerCase();
    if (normalized.isEmpty) return true;
    final db = await _client.db();
    final rows = await db
        .from('tenants')
        .select('id, national_id')
        .eq('property_id', propertyId);
    for (final row in rows as List) {
      final map = Map<String, dynamic>.from(row as Map);
      final id = map['id'] as String?;
      if (excludeTenantId != null && id == excludeTenantId) continue;
      final existing =
          (map['national_id'] as String? ?? '').trim().toLowerCase();
      if (existing.isEmpty) continue;
      if (existing == normalized) return false;
    }
    return true;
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
    if (!await isPhoneAvailable(propertyId, phone)) {
      throw Exception('That phone number is already registered');
    }
    final nid = nationalId?.trim() ?? '';
    if (nid.isNotEmpty && !await isNationalIdAvailable(propertyId, nid)) {
      throw Exception('That national ID is already registered');
    }

    try {
      final db = await _client.db();
      final row = await db
          .from('tenants')
          .insert({
            'property_id': propertyId,
            'full_name': fullName.trim(),
            'phone': phone.trim(),
            'alt_phone': altPhone?.trim(),
            'national_id': nid.isEmpty ? null : nid,
            'email': email?.trim(),
            'next_of_kin_name': nextOfKinName?.trim(),
            'next_of_kin_phone': nextOfKinPhone?.trim(),
          })
          .select()
          .single();
      return Tenant.fromJson(Map<String, dynamic>.from(row));
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        final msg = e.message.toLowerCase();
        if (msg.contains('national')) {
          throw Exception('That national ID is already registered');
        }
        throw Exception('That phone number is already registered');
      }
      rethrow;
    }
  }

  Future<Tenancy> assignTenant({
    required String unitId,
    required String tenantId,
    required DateTime startDate,
    required double rentKesSnapshot,
    double? depositKes,
    bool depositPaid = false,
  }) async {
    final db = await _client.db();
    final row = await db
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
    final tenancy = Tenancy.fromJson(Map<String, dynamic>.from(row));

    // Create the first invoice immediately (prorated if past mid-month) so the
    // tenant sees a balance without waiting for the landlord's catch-up run.
    try {
      final amount = proratedFirstMonthRent(rentKesSnapshot, startDate);
      final dueDate = DateTime(startDate.year, startDate.month, 5);
      await db.from('rent_invoices').insert({
        'tenancy_id': tenancy.id,
        'period_year': startDate.year,
        'period_month': startDate.month,
        'amount_kes': amount,
        'due_date': dueDate.toIso8601String().split('T').first,
        'status': 'pending',
      });
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;
    }

    return tenancy;
  }

  Future<void> vacateTenancy(String tenancyId, {DateTime? endDate}) async {
    final db = await _client.db();
    await db.from('tenancies').update({
      'is_active': false,
      'end_date': (endDate ?? DateTime.now()).toIso8601String().split('T').first,
    }).eq('id', tenancyId);
  }

  Future<List<Tenancy>> listActiveTenancies(String propertyId) async {
    final db = await _client.db();
    final rows = await db
        .from('tenancies')
        .select('*, tenants (*), units!inner ( code, property_id )')
        .eq('is_active', true)
        .eq('units.property_id', propertyId);
    return (rows as List)
        .map((e) => Tenancy.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<TenantDetail> getTenantDetail(String tenantId) async {
    final db = await _client.db();
    final tenantRow =
        await db.from('tenants').select().eq('id', tenantId).single();
    final tenant = Tenant.fromJson(Map<String, dynamic>.from(tenantRow));

    final tenancyRow = await db
        .from('tenancies')
        .select('*, tenants (*), units ( code )')
        .eq('tenant_id', tenantId)
        .eq('is_active', true)
        .maybeSingle();

    Tenancy? tenancy;
    List<RentInvoice> invoices = [];
    List<MaintenanceTicket> tickets = [];
    if (tenancyRow != null) {
      tenancy = Tenancy.fromJson(Map<String, dynamic>.from(tenancyRow));
      final invoiceRows = await db
          .from('rent_invoices')
          .select('*')
          .eq('tenancy_id', tenancy.id)
          .order('period_year', ascending: false)
          .order('period_month', ascending: false);
      invoices = (invoiceRows as List)
          .map((r) => RentInvoice.fromJson(Map<String, dynamic>.from(r as Map)))
          .toList();

      final ticketRows = await db
          .from('maintenance_tickets')
          .select('*, units ( code )')
          .eq('unit_id', tenancy.unitId)
          .order('created_at', ascending: false);
      tickets = (ticketRows as List)
          .map((r) =>
              MaintenanceTicket.fromJson(Map<String, dynamic>.from(r as Map)))
          .toList();
    }

    return TenantDetail(
      tenant: tenant,
      tenancy: tenancy,
      invoices: invoices,
      tickets: tickets,
    );
  }

  Future<Tenancy?> activeTenancyForUnit(String unitId) async {
    final db = await _client.db();
    final row = await db
        .from('tenancies')
        .select('*, tenants (*), units ( code )')
        .eq('unit_id', unitId)
        .eq('is_active', true)
        .maybeSingle();
    if (row == null) return null;
    return Tenancy.fromJson(Map<String, dynamic>.from(row));
  }
}
