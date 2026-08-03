import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final contractorRepositoryProvider = Provider<ContractorRepository>((ref) {
  return ContractorRepository(ref.watch(supabaseClientProvider));
});

class ContractorRepository {
  ContractorRepository(this._client);

  final SupabaseClient _client;

  Future<List<Contractor>> listForProperty(
    String propertyId, {
    String? skill,
  }) async {
    final rows = await _client
        .from('property_contractors')
        .select('contractors (*)')
        .eq('property_id', propertyId);
    final list = <Contractor>[];
    for (final raw in rows as List) {
      final map = Map<String, dynamic>.from(raw as Map);
      final c = map['contractors'];
      if (c is Map<String, dynamic>) {
        final contractor = Contractor.fromJson(c);
        if (skill == null ||
            skill.trim().isEmpty ||
            contractor.skills.any(
              (s) => s.toLowerCase() == skill.trim().toLowerCase(),
            )) {
          list.add(contractor);
        }
      }
    }
    list.sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  /// Contractors linked to other properties the signed-in user can access.
  Future<List<Contractor>> listBrowseOtherProperties(
    String excludePropertyId, {
    String? skill,
  }) async {
    final props = await _client.from('properties').select('id');
    final ids = (props as List)
        .map((e) => (e as Map)['id'] as String)
        .where((id) => id != excludePropertyId)
        .toList();
    if (ids.isEmpty) return [];

    final seen = <String>{};
    final list = <Contractor>[];
    for (final pid in ids) {
      final rows = await listForProperty(pid, skill: skill);
      for (final c in rows) {
        if (seen.add(c.id)) list.add(c);
      }
    }
    list.sort((a, b) => a.name.compareTo(b.name));
    return list;
  }

  Future<Contractor> createAndLink({
    required String propertyId,
    required String name,
    required String phone,
    required List<String> skills,
  }) async {
    // Security-definer RPC: insert + property link in one step so
    // INSERT…RETURNING is not blocked by SELECT RLS (unlinked rows).
    final row = await _client.rpc(
      'create_contractor_and_link',
      params: {
        'p_property_id': propertyId,
        'p_name': name.trim(),
        'p_phone': phone.trim(),
        'p_skills': skills,
      },
    );
    if (row is Map<String, dynamic>) {
      return Contractor.fromJson(row);
    }
    if (row is List && row.isNotEmpty) {
      return Contractor.fromJson(Map<String, dynamic>.from(row.first as Map));
    }
    throw StateError('Failed to create contractor');
  }

  Future<void> linkToProperty(String propertyId, String contractorId) async {
    await _client.from('property_contractors').upsert({
      'property_id': propertyId,
      'contractor_id': contractorId,
    }, onConflict: 'property_id,contractor_id');
  }
}
