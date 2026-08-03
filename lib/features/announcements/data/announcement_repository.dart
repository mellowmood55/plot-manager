import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final announcementRepositoryProvider =
    Provider<AnnouncementRepository>((ref) {
  return AnnouncementRepository(ref.watch(supabaseClientProvider));
});

final announcementsProvider = FutureProvider.autoDispose
    .family<List<Announcement>, String>((ref, propertyId) {
  return ref.watch(announcementRepositoryProvider).list(propertyId);
});

class AnnouncementRepository {
  AnnouncementRepository(this._client);

  final SupabaseClient _client;

  Future<List<Announcement>> list(String propertyId) async {
    final rows = await _client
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
    await _client.from('announcements').insert({
      'property_id': propertyId,
      'created_by': _client.auth.currentUser?.id,
      'title': title.trim(),
      'body': (body != null && body.trim().isNotEmpty) ? body.trim() : null,
    });
  }
}
