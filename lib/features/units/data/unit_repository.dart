import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final unitRepositoryProvider = Provider<UnitRepository>((ref) {
  return UnitRepository(ref.watch(supabaseClientProvider));
});

final unitsProvider =
    FutureProvider.autoDispose.family<List<Unit>, String>((ref, propertyId) {
  return ref.watch(unitRepositoryProvider).listUnits(propertyId);
});

class UnitRepository {
  UnitRepository(this._client);

  final SupabaseClient _client;

  Future<List<Unit>> listUnits(String propertyId) async {
    final rows = await _client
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
    final row = await _client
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
    return Unit.fromJson(row);
  }

  Future<void> updateCondition({
    required String unitId,
    required UnitCondition condition,
    String? notes,
  }) async {
    await _client.from('units').update({
      'condition': unitConditionToDb(condition),
      'condition_notes': notes?.trim(),
      'last_inspected_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', unitId);
  }
}
