import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/neon/neon_client.dart';
import 'package:property_manager/shared/models/models.dart';

final announcementRepositoryProvider =
    Provider<AnnouncementRepository>((ref) {
  return AnnouncementRepository(ref.watch(neonClientProvider));
});

final announcementsProvider = FutureProvider.autoDispose
    .family<List<Announcement>, String>((ref, propertyId) {
  return ref.watch(announcementRepositoryProvider).list(propertyId);
});

class AnnouncementRepository {
  AnnouncementRepository(this._client);

  final NeonClient _client;

  Future<List<Announcement>> list(String propertyId) async {
    final db = await _client.db();
    final rows = await db
        .from('announcements')
        .select('*')
        .eq('property_id', propertyId)
        .order('created_at', ascending: false);
    return (rows as List)
        .map((e) => Announcement.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> create({
    required String propertyId,
    required String title,
    String? body,
  }) async {
    final db = await _client.db();
    await db.from('announcements').insert({
      'property_id': propertyId,
      'created_by': _client.currentUser?.id,
      'title': title.trim(),
      'body': (body != null && body.trim().isNotEmpty) ? body.trim() : null,
    });
  }
}
