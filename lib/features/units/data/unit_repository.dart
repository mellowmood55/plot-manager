import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/neon/neon_client.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';

final unitRepositoryProvider = Provider<UnitRepository>((ref) {
  return UnitRepository(ref.watch(neonClientProvider));
});

final unitsProvider =
    FutureProvider.autoDispose.family<List<Unit>, String>((ref, propertyId) {
  return ref.watch(unitRepositoryProvider).listUnits(propertyId);
});

final unitDetailProvider =
    FutureProvider.autoDispose.family<UnitDetail, String>((ref, unitId) {
  return ref.watch(unitRepositoryProvider).getUnitDetail(unitId);
});

final propertyRevenueProvider = FutureProvider.autoDispose
    .family<RevenueSummary, String>((ref, propertyId) {
  return ref.watch(unitRepositoryProvider).propertyRevenue(propertyId);
});

/// Aggregated financials for a whole property (not tied to a single unit).
class RevenueSummary {
  const RevenueSummary({
    required this.billedKes,
    required this.collectedKes,
    required this.invoiceCount,
  });

  final double billedKes;
  final double collectedKes;
  final int invoiceCount;

  double get outstandingKes {
    final v = billedKes - collectedKes;
    return v < 0 ? 0 : v;
  }
}

/// Full snapshot for one unit's detail screen.
class UnitDetail {
  const UnitDetail({
    required this.unit,
    required this.invoices,
    this.tenancy,
    this.tenant,
  });

  final Unit unit;
  final Tenancy? tenancy;
  final Tenant? tenant;
  final List<RentInvoice> invoices;

  double get rentPaidKes =>
      invoices.fold(0, (sum, i) => sum + i.amountPaidKes);

  double get rentDueKes => invoices.fold(0, (sum, i) => sum + i.balanceKes);
}

class UnitRepository {
  UnitRepository(this._client);

  final NeonClient _client;

  Future<List<Unit>> listUnits(String propertyId) async {
    final db = await _client.db();
    final rows = await db
        .from('units')
        .select('''
          *,
          unit_types (*),
          tenancies!left ( id, is_active, tenants ( full_name ) )
        ''')
        .eq('property_id', propertyId)
        .order('floor')
        .order('code');

    return (rows as List).map((raw) {
      final map = Map<String, dynamic>.from(raw as Map);
      final tenancies = map['tenancies'];
      if (tenancies is List) {
        map['tenancies'] = tenancies
            .where((t) => t is Map && t['is_active'] == true)
            .toList();
      }
      return Unit.fromJson(map);
    }).toList();
  }

  Future<Unit> createUnit({
    required String propertyId,
    required String unitTypeId,
    required String code,
    required int floor,
    UnitCondition condition = UnitCondition.good,
    String? conditionNotes,
  }) async {
    final db = await _client.db();
    final row = await db
        .from('units')
        .insert({
          'property_id': propertyId,
          'unit_type_id': unitTypeId,
          'code': code.trim(),
          'floor': floor,
          'condition': unitConditionToDb(condition),
          'condition_notes': conditionNotes?.trim(),
          'status': 'vacant',
        })
        .select('*, unit_types (*)')
        .single();
    return Unit.fromJson(Map<String, dynamic>.from(row));
  }

  Future<UnitDetail> getUnitDetail(String unitId) async {
    final unitRow = await _client
        .from('units')
        .select('*, unit_types (*)')
        .eq('id', unitId)
        .single();
    final unit = Unit.fromJson(unitRow);

    final tenancyRow = await _client
        .from('tenancies')
        .select('*, tenants (*), units ( code )')
        .eq('unit_id', unitId)
        .eq('is_active', true)
        .maybeSingle();

    Tenancy? tenancy;
    Tenant? tenant;
    List<RentInvoice> invoices = [];
    if (tenancyRow != null) {
      tenancy = Tenancy.fromJson(tenancyRow);
      tenant = tenancy.tenant;
      final invoiceRows = await _client
          .from('rent_invoices')
          .select('*')
          .eq('tenancy_id', tenancy.id)
          .order('period_year', ascending: false)
          .order('period_month', ascending: false);
      invoices = (invoiceRows as List)
          .map((r) => RentInvoice.fromJson(Map<String, dynamic>.from(r as Map)))
          .toList();
    }

    return UnitDetail(
      unit: unit,
      tenancy: tenancy,
      tenant: tenant,
      invoices: invoices,
    );
  }

  Future<RevenueSummary> propertyRevenue(String propertyId) async {
    final rows = await _client
        .from('rent_invoices')
        .select('amount_kes, amount_paid_kes, tenancies!inner ( units!inner ( property_id ) )')
        .eq('tenancies.units.property_id', propertyId);

    double billed = 0;
    double collected = 0;
    var count = 0;
    for (final raw in rows as List) {
      final map = Map<String, dynamic>.from(raw as Map);
      billed += (map['amount_kes'] as num?)?.toDouble() ?? 0;
      collected += (map['amount_paid_kes'] as num?)?.toDouble() ?? 0;
      count++;
    }
    return RevenueSummary(
      billedKes: billed,
      collectedKes: collected,
      invoiceCount: count,
    );
  }

  Future<void> updateCondition({
    required String unitId,
    required UnitCondition condition,
    String? notes,
  }) async {
    final db = await _client.db();
    await db.from('units').update({
      'condition': unitConditionToDb(condition),
      'condition_notes': notes?.trim(),
      'last_inspected_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', unitId);
  }
}
