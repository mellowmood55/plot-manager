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

final pendingSubmissionsProvider = FutureProvider.autoDispose
    .family<List<PaymentSubmission>, String>((ref, propertyId) {
  return ref.watch(rentRepositoryProvider).listPendingSubmissions(propertyId);
});

/// Prorates the first (registration) month's rent.
///
/// Registered on/before the 15th -> full month. After the 15th -> only the
/// remaining days of that month are charged. Every later month resets to the
/// full amount (this is only ever applied to the registration month).
double proratedFirstMonthRent(double rent, DateTime startDate) {
  if (startDate.day <= 15) return rent;
  final daysInMonth = DateTime(startDate.year, startDate.month + 1, 0).day;
  final remainingDays = daysInMonth - startDate.day + 1;
  final amount = rent * remainingDays / daysInMonth;
  return double.parse(amount.toStringAsFixed(2));
}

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
        .select('id, rent_kes_snapshot, start_date, units!inner ( property_id )')
        .eq('is_active', true)
        .eq('units.property_id', propertyId);

    final dueDate = DateTime(year, month, 5);
    var created = 0;

    for (final raw in tenancies as List) {
      final map = Map<String, dynamic>.from(raw as Map);
      final tenancyId = map['id'] as String;
      final rent = (map['rent_kes_snapshot'] as num).toDouble();
      final start = DateTime.tryParse((map['start_date'] as String?) ?? '');

      // The registration month is prorated; all other months are full rent.
      final isRegistrationMonth =
          start != null && start.year == year && start.month == month;
      final amount = isRegistrationMonth
          ? proratedFirstMonthRent(rent, start)
          : rent;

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

  /// Client-driven catch-up: ensures the current calendar month has an invoice
  /// for every active tenancy (prorated for anyone who registered this month).
  /// Safe to call repeatedly — the unique constraint prevents duplicates.
  Future<int> ensureCurrentMonthInvoices(String propertyId) async {
    final now = DateTime.now();
    return generateMonthlyInvoices(
      propertyId: propertyId,
      year: now.year,
      month: now.month,
    );
  }

  Future<int> sendRentReminders(
    String propertyId, {
    int? year,
    int? month,
  }) async {
    final now = DateTime.now();
    final res = await _client.rpc('send_rent_reminders', params: {
      'p_property_id': propertyId,
      'p_year': year ?? now.year,
      'p_month': month ?? now.month,
    });
    if (res is int) return res;
    return int.tryParse('$res') ?? 0;
  }

  /// Notifies every active portal tenant that this month's rent is due by the 5th.
  Future<int> notifyMonthRentDue(
    String propertyId, {
    int? year,
    int? month,
  }) async {
    final now = DateTime.now();
    final res = await _client.rpc('notify_month_rent_due', params: {
      'p_property_id': propertyId,
      'p_year': year ?? now.year,
      'p_month': month ?? now.month,
    });
    if (res is int) return res;
    return int.tryParse('$res') ?? 0;
  }

  /// Sends a custom notice to selected tenant auth user ids.
  Future<int> sendCustomRentNotices({
    required String propertyId,
    required List<String> tenantUserIds,
    required String title,
    required String body,
    DateTime? dueDate,
  }) async {
    final res = await _client.rpc('send_custom_rent_notices', params: {
      'p_property_id': propertyId,
      'p_tenant_user_ids': tenantUserIds,
      'p_title': title,
      'p_body': body,
      'p_due_date': dueDate?.toIso8601String().split('T').first,
    });
    if (res is int) return res;
    return int.tryParse('$res') ?? 0;
  }

  Future<void> recordCashPayment({
    required String invoiceId,
    required double amountKes,
  }) async {
    await recordPayment(
      invoiceId: invoiceId,
      amountKes: amountKes,
      method: 'cash',
    );
  }

  /// Records a payment of any amount (supports partial). The DB trigger
  /// updates the invoice balance and status automatically.
  Future<void> recordPayment({
    required String invoiceId,
    required double amountKes,
    required String method,
    String? receipt,
  }) async {
    await _client.from('payments').insert({
      'invoice_id': invoiceId,
      'amount_kes': amountKes,
      'method': method,
      'mpesa_receipt': (receipt != null && receipt.trim().isNotEmpty)
          ? receipt.trim()
          : null,
      'recorded_by': _client.auth.currentUser?.id,
    });
  }

  Future<List<PaymentSubmission>> listPendingSubmissions(
      String propertyId) async {
    final rows = await _client
        .from('payment_submissions')
        .select('''
          *,
          tenancies!inner (
            id,
            tenants ( full_name ),
            units!inner ( code, property_id )
          )
        ''')
        .eq('status', 'pending')
        .eq('tenancies.units.property_id', propertyId)
        .order('created_at', ascending: false);
    return (rows as List)
        .map((e) =>
            PaymentSubmission.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// Confirms a tenant submission: applies the parsed amount to the oldest
  /// outstanding invoice for the tenancy, then marks the submission confirmed.
  Future<void> confirmSubmission(PaymentSubmission sub) async {
    final amount = sub.parsedAmountKes;
    if (amount == null || amount <= 0) {
      throw Exception(
          'No amount detected. Reject and ask the tenant to resend.');
    }

    final invRows = await _client
        .from('rent_invoices')
        .select('*')
        .eq('tenancy_id', sub.tenancyId)
        .order('period_year', ascending: true)
        .order('period_month', ascending: true);
    final invoices = (invRows as List)
        .map((r) => RentInvoice.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();
    final unpaid =
        invoices.where((i) => !i.isSettled && i.balanceKes > 0).toList();
    if (unpaid.isEmpty) {
      throw Exception(
          'No outstanding invoice for this tenant. Generate an invoice first.');
    }

    await recordPayment(
      invoiceId: unpaid.first.id,
      amountKes: amount,
      method: 'mpesa',
      receipt: sub.parsedReceipt,
    );

    final invoice = unpaid.first;
    final promise = sub.promisedBalanceDueOn;
    if (promise != null && amount < invoice.balanceKes) {
      final remaining = invoice.balanceKes - amount;
      final dueIso =
          '${promise.year.toString().padLeft(4, '0')}-'
          '${promise.month.toString().padLeft(2, '0')}-'
          '${promise.day.toString().padLeft(2, '0')}';
      await _client.from('rent_invoices').update({
        'balance_due_on': dueIso,
      }).eq('id', invoice.id);

      // Notify tenant: promise date is their balance reminder target.
      final tenancyRow = await _client
          .from('tenancies')
          .select('tenants ( user_id, full_name ), units ( property_id, code )')
          .eq('id', sub.tenancyId)
          .maybeSingle();
      if (tenancyRow != null) {
        final tenants = tenancyRow['tenants'];
        final units = tenancyRow['units'];
        final userId = tenants is Map ? tenants['user_id'] as String? : null;
        final propertyId =
            units is Map ? units['property_id'] as String? : null;
        final unitCode = units is Map ? units['code'] as String? : null;
        if (userId != null && propertyId != null) {
          await _client.from('notifications').insert({
            'user_id': userId,
            'property_id': propertyId,
            'type': 'rent_reminder',
            'title': 'Balance reminder',
            'body':
                'Partial payment confirmed for unit ${unitCode ?? ''}. '
                'Balance remaining: KES ${remaining.toStringAsFixed(0)}. '
                'Please complete payment by $dueIso.',
          });
        }
      }
    }

    await _client.from('payment_submissions').update({
      'status': 'confirmed',
      'resolved_by': _client.auth.currentUser?.id,
      'resolved_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', sub.id);
  }

  Future<void> rejectSubmission(String submissionId) async {
    await _client.from('payment_submissions').update({
      'status': 'rejected',
      'resolved_by': _client.auth.currentUser?.id,
      'resolved_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', submissionId);
  }
}
