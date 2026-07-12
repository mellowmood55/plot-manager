import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final propertyRepositoryProvider = Provider<PropertyRepository>((ref) {
  return PropertyRepository(ref.watch(supabaseClientProvider));
});

final propertiesProvider = FutureProvider.autoDispose<List<Property>>((ref) {
  return ref.watch(propertyRepositoryProvider).listProperties();
});

final propertyProvider =
    FutureProvider.autoDispose.family<Property, String>((ref, id) {
  return ref.watch(propertyRepositoryProvider).getProperty(id);
});

final unitTypesProvider =
    FutureProvider.autoDispose.family<List<UnitType>, String>((ref, propertyId) {
  return ref.watch(propertyRepositoryProvider).listUnitTypes(propertyId);
});

class UnitTypeDraft {
  UnitTypeDraft({required this.name, required this.rentKes, this.depositMonths = 1});

  String name;
  double rentKes;
  double depositMonths;
}

class PropertyRepository {
  PropertyRepository(this._client);

  final SupabaseClient _client;

  Future<List<Property>> listProperties() async {
    final rows = await _client
        .from('properties')
        .select()
        .order('created_at', ascending: false);
    return (rows as List)
        .map((e) => Property.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<Property> getProperty(String id) async {
    final row =
        await _client.from('properties').select().eq('id', id).single();
    return Property.fromJson(row);
  }

  Future<Property> createPropertyWithUnitTypes({
    required String name,
    required int floorsCount,
    String? address,
    String? county,
    String? town,
    String? paybill,
    String? tillNumber,
    required List<UnitTypeDraft> unitTypes,
    Map<String, int>? unitsPerFloor,
    String unitCodeFormat = 'LETTER-###',
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('Not signed in');
    }
    if (unitTypes.isEmpty) {
      throw ArgumentError('Register at least one unit type with rent');
    }

    // Ensure profiles row exists (FK + RLS); auth trigger can miss on some signups.
    final existingProfile = await _client
        .from('profiles')
        .select('id')
        .eq('id', userId)
        .maybeSingle();
    if (existingProfile == null) {
      final metaName =
          _client.auth.currentUser?.userMetadata?['full_name'] as String?;
      await _client.from('profiles').upsert({
        'id': userId,
        'full_name': (metaName != null && metaName.trim().isNotEmpty)
            ? metaName.trim()
            : (_client.auth.currentUser?.email?.split('@').first ?? 'Landlord'),
        'role': 'landlord',
      });
    }

    final perFloor = unitsPerFloor ??
        {
          for (var f = 0; f <= floorsCount; f++) '$f': 4,
        };

    final propertyRow = await _client
        .from('properties')
        .insert({
          'owner_id': userId,
          'name': name.trim(),
          'floors_count': floorsCount,
          'address': address?.trim(),
          'county': county?.trim(),
          'town': town?.trim(),
          'paybill': paybill?.trim(),
          'till_number': tillNumber?.trim(),
          'units_per_floor': perFloor,
          'unit_code_format': unitCodeFormat,
        })
        .select()
        .single();

    final property = Property.fromJson(propertyRow);

    await _client.from('unit_types').insert(
          unitTypes
              .map(
                (t) => {
                  'property_id': property.id,
                  'name': t.name.trim(),
                  'rent_kes': t.rentKes,
                  'deposit_months': t.depositMonths,
                },
              )
              .toList(),
        );

    return property;
  }

  Future<List<UnitType>> listUnitTypes(String propertyId) async {
    final rows = await _client
        .from('unit_types')
        .select()
        .eq('property_id', propertyId)
        .order('name');
    return (rows as List)
        .map((e) => UnitType.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }
}
