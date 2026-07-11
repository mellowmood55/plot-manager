import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final rentRepositoryProvider = Provider<RentRepository>((ref) {
  return RentRepository(ref.watch(supabaseClientProvider));
});

final invoicesProvider =
    FutureProvider.autoDispose.family<List<RentInvoice>, String>((ref, propertyId) {
  return ref.watch(rentRepositoryProvider).listInvoicesForProperty(propertyId);
});

class RentRepository {
  RentRepository(this._client);

  final SupabaseClient _client;

  Future<List<RentInvoice>> listInvoicesForProperty(String propertyId) async {
    final rows = await _client
        .from('rent_invoices')
        .select('''
          *,
          tenancies!inner (
            id,
            unit_id,
            tenants ( full_name ),
            units!inner ( code, property_id )
          )
        ''')
        .eq('tenancies.units.property_id', propertyId)
        .order('due_date', ascending: false);

    return (rows as List)
        .map((e) => RentInvoice.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<int> generateMonthlyInvoices({
    required String propertyId,
    required int year,
    required int month,
  }) async {
    final tenancies = await _client
        .from('tenancies')
        .select('id, rent_kes_snapshot, units!inner ( property_id )')
        .eq('is_active', true)
        .eq('units.property_id', propertyId);

    final dueDate = DateTime(year, month, 5);
    var created = 0;

    for (final raw in tenancies as List) {
      final map = Map<String, dynamic>.from(raw as Map);
      final tenancyId = map['id'] as String;
      final amount = (map['rent_kes_snapshot'] as num).toDouble();

      try {
        await _client.from('rent_invoices').insert({
          'tenancy_id': tenancyId,
          'period_year': year,
          'period_month': month,
          'amount_kes': amount,
          'due_date': dueDate.toIso8601String().split('T').first,
          'status': 'pending',
        });
        created++;
      } on PostgrestException catch (e) {
        // Unique violation = already generated
        if (e.code != '23505') rethrow;
      }
    }
    return created;
  }

  Future<void> recordCashPayment({
    required String invoiceId,
    required double amountKes,
  }) async {
    await _client.from('payments').insert({
      'invoice_id': invoiceId,
      'amount_kes': amountKes,
      'method': 'cash',
      'recorded_by': _client.auth.currentUser?.id,
    });
  }
}
