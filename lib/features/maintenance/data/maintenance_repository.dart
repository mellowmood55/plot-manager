import 'dart:convert';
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

Uint8List? _pgByteaToBytes(dynamic value) {
  if (value == null) return null;
  if (value is Uint8List) return value;
  if (value is List<int>) return Uint8List.fromList(value);
  if (value is String) {
    var s = value;
    if (s.startsWith(r'\x') || s.startsWith(r'\X')) {
      s = s.substring(2);
      final out = Uint8List(s.length ~/ 2);
      for (var i = 0; i < out.length; i++) {
        out[i] = int.parse(s.substring(i * 2, i * 2 + 2), radix: 16);
      }
      return out;
    }
    try {
      return Uint8List.fromList(base64Decode(s));
    } catch (_) {
      return null;
    }
  }
  return null;
}

String? _bytesToDataUri(Uint8List? bytes, {String mime = 'image/jpeg'}) {
  if (bytes == null || bytes.isEmpty) return null;
  return 'data:$mime;base64,${base64Encode(bytes)}';
}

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
  return InspectionRepository(ref.watch(neonClientProvider));
});

final maintenanceRepositoryProvider = Provider<MaintenanceRepository>((ref) {
  return MaintenanceRepository(ref.watch(neonClientProvider));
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

  final NeonClient _client;
  final _uuid = const Uuid();

  Future<String> createMoveOutInspection({
    required String unitId,
    required String propertyId,
    String? tenancyId,
    required UnitCondition condition,
    String? notes,
    required List<DamageLine> damages,
  }) async {
    final userId = _client.currentUser?.id;
    final db = await _client.db();
    final report = await db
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
      await db.from('maintenance_tickets').insert({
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
      await db.from('tenancies').update({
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
    final db = await _client.db();
    await db.from('condition_photos').insert({
      'report_id': reportId,
      'storage_path': path,
      'content': _bytesToPgHex(bytes),
    });
    return path;
  }
}

class MaintenanceRepository {
  MaintenanceRepository(this._client);

  final NeonClient _client;

  static const _ticketSelect =
      '*, units ( code ), contractors ( name, phone )';

  Future<List<MaintenanceTicket>> listTickets(String propertyId) async {
    final db = await _client.db();
    final rows = await db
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
    final db = await _client.db();
    final row = await db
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
          'reported_by': _client.currentUser?.id,
          'blocks_occupancy': blocksOccupancy,
          'access_notes': accessNotes?.trim(),
          'urgency_note': urgencyNote?.trim(),
        })
        .select(_ticketSelect)
        .single();
    return MaintenanceTicket.fromJson(Map<String, dynamic>.from(row));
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
    final db = await _client.db();
    await db.from('ticket_photos').insert({
      'ticket_id': ticketId,
      'storage_path': path,
      'kind': kind,
      'content': _bytesToPgHex(bytes),
    });
  }

  Future<MaintenanceTicket> _loadTicket(String ticketId) async {
    final db = await _client.db();
    final row = await db
        .from('maintenance_tickets')
        .select(_ticketSelect)
        .eq('id', ticketId)
        .single();
    return MaintenanceTicket.fromJson(Map<String, dynamic>.from(row));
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
    final db = await _client.db();
    await db.from('maintenance_tickets').update({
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
    final db = await _client.db();
    await db.from('maintenance_tickets').update({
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

    final db = await _client.db();
    await db.from('maintenance_tickets').update({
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
    final db = await _client.db();
    await db.from('maintenance_tickets').update({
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
    final db = await _client.db();
    await db.from('maintenance_tickets').update({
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
    final db = await _client.db();
    await db.from('maintenance_tickets').update({
      if (notes != null && notes.trim().isNotEmpty)
        'verification_feedback': notes.trim(),
      'status': ticketStatusToDb(TicketStatus.cancelled),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', ticketId);
  }

  Future<List<TicketStatusHistoryEntry>> listStatusHistory(
      String ticketId) async {
    final db = await _client.db();
    final rows = await db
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
    final db = await _client.db();
    final row = await db
        .from('maintenance_tickets')
        .select(_ticketSelect)
        .eq('id', ticketId)
        .single();
    final ticket =
        MaintenanceTicket.fromJson(Map<String, dynamic>.from(row));

    String? reporterName;
    final reportedBy = row['reported_by'] as String?;
    if (reportedBy != null) {
      final profile = await db
          .from('profiles')
          .select('full_name')
          .eq('id', reportedBy)
          .maybeSingle();
      reporterName = profile?['full_name'] as String?;
    }

    String? unitTenantName;
    if (ticket.unitId != null) {
      final tenancy = await db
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

    final photoRows = await db
        .from('ticket_photos')
        .select('storage_path, kind, content')
        .eq('ticket_id', ticketId)
        .order('created_at');
    final reportUrls = <String>[];
    final completionUrls = <String>[];
    for (final pr in photoRows as List) {
      final map = Map<String, dynamic>.from(pr as Map);
      final uri = _bytesToDataUri(_pgByteaToBytes(map['content']));
      if (uri == null) continue;
      if ((map['kind'] as String?) == 'completion') {
        completionUrls.add(uri);
      } else {
        reportUrls.add(uri);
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
