import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/neon/neon_client.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:uuid/uuid.dart';

String _bytesToPgHex(Uint8List bytes) {
  final sb = StringBuffer(r'\x');
  for (final b in bytes) {
    sb.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return sb.toString();
}

final tenantPortalRepositoryProvider =
    Provider<TenantPortalRepository>((ref) {
  return TenantPortalRepository(ref.watch(neonClientProvider));
});

final tenantPortalDataProvider =
    FutureProvider.autoDispose<TenantPortalData>((ref) {
  return ref.watch(tenantPortalRepositoryProvider).loadPortal();
});

class TenantPortalData {
  const TenantPortalData({
    this.tenant,
    this.tenancy,
    this.propertyId,
    this.propertyName,
    this.paybill,
    this.tillNumber,
    this.unitId,
    this.unitCode,
    this.allowSettledSubmissions = false,
    this.allowPartialPromises = true,
    this.invoices = const [],
    this.submissions = const [],
    this.tickets = const [],
    this.announcements = const [],
    this.notifications = const [],
  });

  final Tenant? tenant;
  final Tenancy? tenancy;
  final String? propertyId;
  final String? propertyName;
  final String? paybill;
  final String? tillNumber;
  final String? unitId;
  final String? unitCode;
  final bool allowSettledSubmissions;
  final bool allowPartialPromises;
  final List<RentInvoice> invoices;
  final List<PaymentSubmission> submissions;
  final List<MaintenanceTicket> tickets;
  final List<Announcement> announcements;
  final List<Map<String, dynamic>> notifications;

  bool get hasLease => tenancy != null;

  double get totalDueKes => invoices.fold(0, (sum, i) => sum + i.balanceKes);

  double get totalPaidKes =>
      invoices.fold(0, (sum, i) => sum + i.amountPaidKes);

  RentInvoice? get currentMonthInvoice {
    final now = DateTime.now();
    for (final inv in invoices) {
      if (inv.periodYear == now.year && inv.periodMonth == now.month) {
        return inv;
      }
    }
    return null;
  }

  /// True when the tenant may submit an M-Pesa payment for the current period.
  bool get canSubmitPayment {
    if (!hasLease) return false;
    final inv = currentMonthInvoice;
    if (inv == null) return true;
    if (!inv.isSettled && inv.status != InvoiceStatus.paid) return true;
    return allowSettledSubmissions;
  }
}

class TenantPortalRepository {
  TenantPortalRepository(this._client);

  final NeonClient _client;
  final _uuid = const Uuid();

  Future<TenantPortalData> loadPortal() async {
    final uid = _client.currentUser?.id;
    if (uid == null) return const TenantPortalData();

    final db = await _client.db();
    final tenantRow = await db
        .from('tenants')
        .select()
        .eq('user_id', uid)
        .maybeSingle();
    if (tenantRow == null) return const TenantPortalData();
    final tenant = Tenant.fromJson(Map<String, dynamic>.from(tenantRow));

    final tenancyRow = await db
        .from('tenancies')
        .select('*, tenants (*), units ( id, code, property_id )')
        .eq('tenant_id', tenant.id)
        .eq('is_active', true)
        .maybeSingle();

    if (tenancyRow == null) {
      return TenantPortalData(tenant: tenant);
    }

    final tenancy = Tenancy.fromJson(Map<String, dynamic>.from(tenancyRow));
    final units = tenancyRow['units'] as Map<String, dynamic>?;
    final unitId = units?['id'] as String?;
    final unitCode = units?['code'] as String?;
    final propertyId = units?['property_id'] as String?;

    String? propertyName;
    String? paybill;
    String? tillNumber;
    var allowSettledSubmissions = false;
    var allowPartialPromises = true;
    if (propertyId != null) {
      final propertyRow = await db
          .from('properties')
          .select(
            'id, name, paybill, till_number, allow_settled_submissions, allow_partial_promises',
          )
          .eq('id', propertyId)
          .maybeSingle();
      propertyName = propertyRow?['name'] as String?;
      paybill = propertyRow?['paybill'] as String?;
      tillNumber = propertyRow?['till_number'] as String?;
      allowSettledSubmissions =
          (propertyRow?['allow_settled_submissions'] as bool?) ?? false;
      allowPartialPromises =
          (propertyRow?['allow_partial_promises'] as bool?) ?? true;
    }

    final invoiceRows = await db
        .from('rent_invoices')
        .select('*')
        .eq('tenancy_id', tenancy.id)
        .order('period_year', ascending: false)
        .order('period_month', ascending: false);
    final invoices = (invoiceRows as List)
        .map((r) => RentInvoice.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();

    final submissionRows = await db
        .from('payment_submissions')
        .select('*')
        .eq('tenancy_id', tenancy.id)
        .order('created_at', ascending: false);
    final submissions = (submissionRows as List)
        .map((r) =>
            PaymentSubmission.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();

    List<MaintenanceTicket> tickets = [];
    if (unitId != null) {
      final ticketRows = await db
          .from('maintenance_tickets')
          .select('*, units ( code )')
          .eq('unit_id', unitId)
          .order('created_at', ascending: false);
      tickets = (ticketRows as List)
          .map((r) =>
              MaintenanceTicket.fromJson(Map<String, dynamic>.from(r as Map)))
          .toList();
    }

    List<Announcement> announcements = [];
    if (propertyId != null) {
      final annRows = await db
          .from('announcements')
          .select('*')
          .eq('property_id', propertyId)
          .order('created_at', ascending: false);
      announcements = (annRows as List)
          .map((r) => Announcement.fromJson(Map<String, dynamic>.from(r as Map)))
          .toList();
    }

    final notifRows = await db
        .from('notifications')
        .select('*')
        .eq('user_id', uid)
        .order('created_at', ascending: false)
        .limit(50);
    final notifications = (notifRows as List)
        .map((r) => Map<String, dynamic>.from(r as Map))
        .toList();

    return TenantPortalData(
      tenant: tenant,
      tenancy: tenancy,
      propertyId: propertyId,
      propertyName: propertyName,
      paybill: paybill,
      tillNumber: tillNumber,
      unitId: unitId,
      unitCode: unitCode,
      allowSettledSubmissions: allowSettledSubmissions,
      allowPartialPromises: allowPartialPromises,
      invoices: invoices,
      submissions: submissions,
      tickets: tickets,
      announcements: announcements,
      notifications: notifications,
    );
  }

  Future<void> submitPayment({
    required String tenancyId,
    String? rawMessage,
    double? parsedAmountKes,
    String? parsedReceipt,
    String? note,
    DateTime? promisedBalanceDueOn,
  }) async {
    final db = await _client.db();
    await db.from('payment_submissions').insert({
      'tenancy_id': tenancyId,
      'submitted_by': _client.currentUser?.id,
      'raw_message': rawMessage?.trim(),
      'parsed_amount_kes': parsedAmountKes,
      'parsed_receipt': parsedReceipt,
      'note': note?.trim(),
      'status': 'pending',
      if (promisedBalanceDueOn != null)
        'promised_balance_due_on':
            '${promisedBalanceDueOn.year.toString().padLeft(4, '0')}-'
            '${promisedBalanceDueOn.month.toString().padLeft(2, '0')}-'
            '${promisedBalanceDueOn.day.toString().padLeft(2, '0')}',
    });
  }

  Future<void> raiseTicket({
    required String propertyId,
    required String unitId,
    required String tenancyId,
    required String category,
    required String title,
    String? description,
    TicketSeverity severity = TicketSeverity.medium,
    List<Uint8List> photos = const [],
  }) async {
    final db = await _client.db();
    final ticket = await db
        .from('maintenance_tickets')
        .insert({
          'property_id': propertyId,
          'unit_id': unitId,
          'tenancy_id': tenancyId,
          'category': category,
          'title': title.trim(),
          'description': description?.trim(),
          'severity': severity.name,
          'status': 'open',
          'reported_by': _client.currentUser?.id,
          'blocks_occupancy': false,
        })
        .select('id')
        .single();
    final ticketId = ticket['id'] as String;

    for (final bytes in photos) {
      final path = '$propertyId/$unitId/${_uuid.v4()}.jpg';
      await db.from('ticket_photos').insert({
        'ticket_id': ticketId,
        'storage_path': path,
        'content': _bytesToPgHex(bytes),
      });
    }
  }
}
