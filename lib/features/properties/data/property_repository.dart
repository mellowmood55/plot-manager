import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:postgrest/postgrest.dart';
import 'package:property_manager/core/neon/neon_client.dart';
import 'package:property_manager/shared/models/models.dart';

final propertyRepositoryProvider = Provider<PropertyRepository>((ref) {
  return PropertyRepository(ref.watch(neonClientProvider));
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

  final NeonClient _client;

  Future<List<Property>> listProperties() async {
    final db = await _client.db();
    final rows = await db
        .from('properties')
        .select()
        .order('created_at', ascending: false);
    return (rows as List)
        .map((e) => Property.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<Property> getProperty(String id) async {
    final db = await _client.db();
    final row = await db.from('properties').select().eq('id', id).single();
    return Property.fromJson(Map<String, dynamic>.from(row));
  }

  /// Case-insensitive name availability for the signed-in owner.
  Future<bool> isNameAvailable(String name, {String? excludeId}) async {
    final userId = _client.currentUser?.id;
    if (userId == null) return false;
    final normalized = name.trim().toLowerCase();
    if (normalized.isEmpty) return false;

    final db = await _client.db();
    final rows = await db
        .from('properties')
        .select('id, name')
        .eq('owner_id', userId);
    for (final raw in rows as List) {
      final map = Map<String, dynamic>.from(raw as Map);
      final id = map['id'] as String?;
      if (excludeId != null && id == excludeId) continue;
      final existing = (map['name'] as String?)?.trim().toLowerCase() ?? '';
      if (existing == normalized) return false;
    }
    return true;
  }

  /// Suggests `Name`, `Name 2`, `Name 3`, … until available for this owner.
  Future<String> suggestUniqueName(String desired) async {
    final base = desired.trim().isEmpty ? 'Property' : desired.trim();
    if (await isNameAvailable(base)) return base;
    for (var i = 2; i < 1000; i++) {
      final candidate = '$base $i';
      if (await isNameAvailable(candidate)) return candidate;
    }
    return '$base ${DateTime.now().millisecondsSinceEpoch}';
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
    final userId = _client.currentUser?.id;
    if (userId == null) {
      throw StateError('Not signed in');
    }
    if (unitTypes.isEmpty) {
      throw ArgumentError('Register at least one unit type with rent');
    }

    final trimmedName = name.trim();
    if (!await isNameAvailable(trimmedName)) {
      throw StateError(
        'That property name already exists. Pick a different name.',
      );
    }

    final db = await _client.db();

    // Ensure profiles row exists (FK + RLS); auth trigger can miss on some signups.
    final existingProfile = await db
        .from('profiles')
        .select('id')
        .eq('id', userId)
        .maybeSingle();
    if (existingProfile == null) {
      final metaName = _client.currentUser?.name;
      await db.from('profiles').upsert({
        'id': userId,
        'full_name': (metaName != null && metaName.trim().isNotEmpty)
            ? metaName.trim()
            : (_client.currentUser?.email.split('@').first ?? 'Landlord'),
        'role': 'landlord',
      });
    }

    final perFloor = unitsPerFloor ??
        {
          for (var f = 0; f <= floorsCount; f++) '$f': 4,
        };

    try {
      final propertyRow = await db
          .from('properties')
          .insert({
            'owner_id': userId,
            'name': trimmedName,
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

      final property =
          Property.fromJson(Map<String, dynamic>.from(propertyRow));

      await db.from('unit_types').insert(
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
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        throw StateError(
          'That property name already exists. Pick a different name.',
        );
      }
      rethrow;
    }
  }

  Future<void> updateReminderDay(String propertyId, int day) async {
    final clamped = day < 1 ? 1 : (day > 28 ? 28 : day);
    final db = await _client.db();
    await db
        .from('properties')
        .update({'rent_reminder_day': clamped}).eq('id', propertyId);
  }

  Future<void> updateAllowSettledSubmissions(
    String propertyId,
    bool allow,
  ) async {
    final db = await _client.db();
    await db.from('properties').update({
      'allow_settled_submissions': allow,
    }).eq('id', propertyId);
  }

  Future<void> updateAllowPartialPromises(
    String propertyId,
    bool allow,
  ) async {
    final db = await _client.db();
    await db.from('properties').update({
      'allow_partial_promises': allow,
    }).eq('id', propertyId);
  }

  Future<void> updateBuildingProfile({
    required String propertyId,
    String? paybill,
    String? tillNumber,
    String? address,
    String? town,
    String? county,
  }) async {
    final db = await _client.db();
    await db.from('properties').update({
      'paybill': paybill?.trim().isEmpty == true ? null : paybill?.trim(),
      'till_number':
          tillNumber?.trim().isEmpty == true ? null : tillNumber?.trim(),
      'address': address?.trim().isEmpty == true ? null : address?.trim(),
      'town': town?.trim().isEmpty == true ? null : town?.trim(),
      'county': county?.trim().isEmpty == true ? null : county?.trim(),
    }).eq('id', propertyId);
  }

  Future<List<UnitType>> listUnitTypes(String propertyId) async {
    final db = await _client.db();
    final rows = await db
        .from('unit_types')
        .select()
        .eq('property_id', propertyId)
        .order('name');
    return (rows as List)
        .map((e) => UnitType.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }
}
