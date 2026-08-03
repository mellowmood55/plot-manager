import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

class DamageLine {
  DamageLine({
    required this.category,
    required this.title,
    this.description,
    this.severity = TicketSeverity.medium,
    this.blocksOccupancy = false,
  });

  final String category;
  final String title;
  final String? description;
  final TicketSeverity severity;
  final bool blocksOccupancy;
}

final inspectionRepositoryProvider = Provider<InspectionRepository>((ref) {
  return InspectionRepository(ref.watch(supabaseClientProvider));
});

final maintenanceRepositoryProvider = Provider<MaintenanceRepository>((ref) {
  return MaintenanceRepository(ref.watch(supabaseClientProvider));
});

final ticketsProvider =
    FutureProvider.autoDispose.family<List<MaintenanceTicket>, String>(
        (ref, propertyId) {
  return ref.watch(maintenanceRepositoryProvider).listTickets(propertyId);
});

final ticketDetailProvider =
    FutureProvider.autoDispose.family<TicketDetail, String>((ref, ticketId) {
  return ref.watch(maintenanceRepositoryProvider).getTicketDetail(ticketId);
});

final ticketHistoryProvider = FutureProvider.autoDispose
    .family<List<TicketStatusHistoryEntry>, String>((ref, ticketId) {
  return ref.watch(maintenanceRepositoryProvider).listStatusHistory(ticketId);
});

/// Full snapshot for one maintenance ticket's detail screen.
class TicketDetail {
  const TicketDetail({
    required this.ticket,
    required this.photoUrls,
    required this.completionPhotoUrls,
    this.reporterName,
    this.unitTenantName,
  });

  final MaintenanceTicket ticket;
  final List<String> photoUrls;
  final List<String> completionPhotoUrls;
  final String? reporterName;
  final String? unitTenantName;
}

class InspectionRepository {
  InspectionRepository(this._client);

  final SupabaseClient _client;
  final _uuid = const Uuid();

  Future<String> createMoveOutInspection({
    required String unitId,
    required String propertyId,
    String? tenancyId,
    required UnitCondition condition,
    String? notes,
    required List<DamageLine> damages,
  }) async {
    final userId = _client.auth.currentUser?.id;
    final report = await _client
        .from('condition_reports')
        .insert({
          'unit_id': unitId,
          'tenancy_id': tenancyId,
          'event': inspectionEventToDb(InspectionEvent.moveOut),
          'condition': unitConditionToDb(condition),
          'notes': notes?.trim(),
          'inspected_by': userId,
        })
        .select()
        .single();

    final reportId = report['id'] as String;

    for (final damage in damages) {
      await _client.from('maintenance_tickets').insert({
        'property_id': propertyId,
        'unit_id': unitId,
        'tenancy_id': tenancyId,
        'condition_report_id': reportId,
        'category': damage.category,
        'title': damage.title.trim(),
        'description': damage.description?.trim(),
        'severity': damage.severity.name,
        'status': 'open',
        'reported_by': userId,
        'blocks_occupancy': damage.blocksOccupancy,
      });
    }

    if (tenancyId != null) {
      await _client.from('tenancies').update({
        'is_active': false,
        'end_date': DateTime.now().toIso8601String().split('T').first,
      }).eq('id', tenancyId);
    }

    return reportId;
  }

  Future<String?> uploadConditionPhoto({
    required String propertyId,
    required String unitId,
    required String reportId,
    required Uint8List bytes,
    required String fileExt,
  }) async {
    final path = '$propertyId/$unitId/${_uuid.v4()}.$fileExt';
    await _client.storage.from('unit-conditions').uploadBinary(path, bytes);
    await _client.from('condition_photos').insert({
      'report_id': reportId,
      'storage_path': path,
    });
    return path;
  }
}

class MaintenanceRepository {
  MaintenanceRepository(this._client);

  final SupabaseClient _client;

  static const _ticketSelect =
      '*, units ( code ), contractors ( name, phone )';

  Future<List<MaintenanceTicket>> listTickets(String propertyId) async {
    final rows = await _client
        .from('maintenance_tickets')
        .select(_ticketSelect)
        .eq('property_id', propertyId)
        .order('created_at', ascending: false);
    return (rows as List)
        .map((e) =>
            MaintenanceTicket.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<MaintenanceTicket> createTicket({
    required String propertyId,
    String? unitId,
    required String category,
    required String title,
    String? description,
    TicketScope scope = TicketScope.unit,
    TicketSeverity severity = TicketSeverity.medium,
    bool blocksOccupancy = false,
    String? tenancyId,
    String? accessNotes,
    String? urgencyNote,
  }) async {
    if (scope == TicketScope.unit && (unitId == null || unitId.isEmpty)) {
      throw ArgumentError('A unit is required for unit-scoped tickets');
    }
    final row = await _client
        .from('maintenance_tickets')
        .insert({
          'property_id': propertyId,
          'scope': scope.name,
          'unit_id': scope == TicketScope.common ? null : unitId,
          'tenancy_id': tenancyId,
          'category': category,
          'title': title.trim(),
          'description': description?.trim(),
          'severity': severity.name,
          'status': 'open',
          'reported_by': _client.auth.currentUser?.id,
          'blocks_occupancy': blocksOccupancy,
          'access_notes': accessNotes?.trim(),
          'urgency_note': urgencyNote?.trim(),
        })
        .select(_ticketSelect)
        .single();
    return MaintenanceTicket.fromJson(row);
  }

  Future<void> uploadTicketPhoto({
    required String propertyId,
    required String unitId,
    required String ticketId,
    required Uint8List bytes,
    required String ext,
    String kind = 'report',
  }) async {
    final path = '$propertyId/$unitId/${const Uuid().v4()}.$ext';
    await _client.storage.from('ticket-photos').uploadBinary(path, bytes);
    await _client.from('ticket_photos').insert({
      'ticket_id': ticketId,
      'storage_path': path,
      'kind': kind,
    });
  }

  Future<MaintenanceTicket> _loadTicket(String ticketId) async {
    final row = await _client
        .from('maintenance_tickets')
        .select(_ticketSelect)
        .eq('id', ticketId)
        .single();
    return MaintenanceTicket.fromJson(row);
  }

  void _requireStatus(MaintenanceTicket t, Set<TicketStatus> allowed) {
    if (!allowed.contains(t.status)) {
      throw StateError(
        'Cannot perform this action while ticket is '
        '${ticketStatusToDb(t.status).replaceAll('_', ' ')}',
      );
    }
  }

  Future<void> assignContractor({
    required String ticketId,
    required String contractorId,
    DateTime? scheduledAt,
    double? estimatedCostKes,
    bool reassign = false,
  }) async {
    final t = await _loadTicket(ticketId);
    _requireStatus(
      t,
      reassign
          ? {TicketStatus.assigned}
          : {TicketStatus.open, TicketStatus.assigned},
    );
    await _client.from('maintenance_tickets').update({
      'contractor_id': contractorId,
      'scheduled_at': scheduledAt?.toUtc().toIso8601String(),
      'cost_estimate_kes': ?estimatedCostKes,
      'status': ticketStatusToDb(TicketStatus.assigned),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', ticketId);
  }

  Future<void> startWork({
    required String ticketId,
    DateTime? startedAt,
    String? notes,
  }) async {
    final t = await _loadTicket(ticketId);
    _requireStatus(t, {TicketStatus.assigned});
    await _client.from('maintenance_tickets').update({
      'started_at':
          (startedAt ?? DateTime.now()).toUtc().toIso8601String(),
      if (notes != null && notes.trim().isNotEmpty)
        'verification_feedback': notes.trim(),
      'status': ticketStatusToDb(TicketStatus.inProgress),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', ticketId);
  }

  Future<void> completeWork({
    required String ticketId,
    required String completionNotes,
    required double actualCostKes,
    required String propertyId,
    required String unitIdForPhotos,
    List<Uint8List> completionPhotos = const [],
    List<String> photoExts = const [],
  }) async {
    final t = await _loadTicket(ticketId);
    _requireStatus(t, {TicketStatus.inProgress});
    if (completionNotes.trim().isEmpty) {
      throw ArgumentError('Completion notes are required');
    }
    if (actualCostKes < 0) {
      throw ArgumentError('Actual cost is required');
    }
    if (completionPhotos.isEmpty) {
      throw ArgumentError('At least one completion photo is required');
    }

    await _client.from('maintenance_tickets').update({
      'completion_notes': completionNotes.trim(),
      'cost_actual_kes': actualCostKes,
      'status': ticketStatusToDb(TicketStatus.done),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', ticketId);

    for (var i = 0; i < completionPhotos.length; i++) {
      final ext = i < photoExts.length ? photoExts[i] : 'jpg';
      await uploadTicketPhoto(
        propertyId: propertyId,
        unitId: unitIdForPhotos,
        ticketId: ticketId,
        bytes: completionPhotos[i],
        ext: ext,
        kind: 'completion',
      );
    }
  }

  Future<void> verifyTicket({
    required String ticketId,
    required int rating,
    String? notes,
  }) async {
    final t = await _loadTicket(ticketId);
    _requireStatus(t, {TicketStatus.done});
    if (rating < 1 || rating > 5) {
      throw ArgumentError('Rating must be between 1 and 5');
    }
    await _client.from('maintenance_tickets').update({
      'rating': rating,
      'verification_feedback': notes?.trim(),
      'status': ticketStatusToDb(TicketStatus.verified),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', ticketId);
  }

  Future<void> rejectWork({
    required String ticketId,
    required String reason,
  }) async {
    final t = await _loadTicket(ticketId);
    _requireStatus(t, {TicketStatus.done});
    if (reason.trim().isEmpty) {
      throw ArgumentError('Rejection reason is required');
    }
    await _client.from('maintenance_tickets').update({
      'verification_feedback': reason.trim(),
      'status': ticketStatusToDb(TicketStatus.inProgress),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', ticketId);
  }

  Future<void> cancelTicket({
    required String ticketId,
    String? notes,
  }) async {
    final t = await _loadTicket(ticketId);
    _requireStatus(t, {TicketStatus.open});
    await _client.from('maintenance_tickets').update({
      if (notes != null && notes.trim().isNotEmpty)
        'verification_feedback': notes.trim(),
      'status': ticketStatusToDb(TicketStatus.cancelled),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', ticketId);
  }

  Future<List<TicketStatusHistoryEntry>> listStatusHistory(
      String ticketId) async {
    final rows = await _client
        .from('ticket_status_history')
        .select('*, profiles ( full_name )')
        .eq('ticket_id', ticketId)
        .order('created_at', ascending: false);
    return (rows as List)
        .map((e) => TicketStatusHistoryEntry.fromJson(
            Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<TicketDetail> getTicketDetail(String ticketId) async {
    final row = await _client
        .from('maintenance_tickets')
        .select(_ticketSelect)
        .eq('id', ticketId)
        .single();
    final ticket = MaintenanceTicket.fromJson(row);

    String? reporterName;
    final reportedBy = row['reported_by'] as String?;
    if (reportedBy != null) {
      final profile = await _client
          .from('profiles')
          .select('full_name')
          .eq('id', reportedBy)
          .maybeSingle();
      reporterName = profile?['full_name'] as String?;
    }

    String? unitTenantName;
    if (ticket.unitId != null) {
      final tenancy = await _client
          .from('tenancies')
          .select('tenants ( full_name )')
          .eq('unit_id', ticket.unitId!)
          .eq('is_active', true)
          .maybeSingle();
      if (tenancy != null) {
        final tenants = tenancy['tenants'];
        if (tenants is Map) {
          unitTenantName = tenants['full_name'] as String?;
        }
      }
    }

    final photoRows = await _client
        .from('ticket_photos')
        .select('storage_path, kind')
        .eq('ticket_id', ticketId)
        .order('created_at');
    final reportUrls = <String>[];
    final completionUrls = <String>[];
    for (final pr in photoRows as List) {
      final map = Map<String, dynamic>.from(pr as Map);
      final path = map['storage_path'] as String?;
      if (path == null) continue;
      try {
        final signed = await _client.storage
            .from('ticket-photos')
            .createSignedUrl(path, 3600);
        if ((map['kind'] as String?) == 'completion') {
          completionUrls.add(signed);
        } else {
          reportUrls.add(signed);
        }
      } catch (_) {
        // Skip photos we cannot sign.
      }
    }

    return TicketDetail(
      ticket: ticket,
      photoUrls: reportUrls,
      completionPhotoUrls: completionUrls,
      reporterName: reporterName,
      unitTenantName: unitTenantName,
    );
  }
}
