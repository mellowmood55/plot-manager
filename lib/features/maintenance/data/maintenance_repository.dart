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

  Future<List<MaintenanceTicket>> listTickets(String propertyId) async {
    final rows = await _client
        .from('maintenance_tickets')
        .select('*, units ( code )')
        .eq('property_id', propertyId)
        .order('created_at', ascending: false);
    return (rows as List)
        .map((e) =>
            MaintenanceTicket.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<MaintenanceTicket> createTicket({
    required String propertyId,
    required String unitId,
    required String category,
    required String title,
    String? description,
    TicketSeverity severity = TicketSeverity.medium,
    bool blocksOccupancy = false,
    String? tenancyId,
    String? accessNotes,
    String? urgencyNote,
  }) async {
    final row = await _client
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
          'reported_by': _client.auth.currentUser?.id,
          'blocks_occupancy': blocksOccupancy,
          'access_notes': accessNotes?.trim(),
          'urgency_note': urgencyNote?.trim(),
        })
        .select('*, units ( code )')
        .single();
    return MaintenanceTicket.fromJson(row);
  }

  Future<void> uploadTicketPhoto({
    required String propertyId,
    required String unitId,
    required String ticketId,
    required Uint8List bytes,
    required String ext,
  }) async {
    final path =
        '$propertyId/$unitId/${const Uuid().v4()}.$ext';
    await _client.storage.from('ticket-photos').uploadBinary(path, bytes);
    await _client.from('ticket_photos').insert({
      'ticket_id': ticketId,
      'storage_path': path,
    });
  }

  Future<void> updateStatus(String ticketId, TicketStatus status) async {
    await _client.from('maintenance_tickets').update({
      'status': ticketStatusToDb(status),
    }).eq('id', ticketId);
  }
}
