import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/neon/neon_client.dart';
import 'package:property_manager/shared/models/models.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(neonClientProvider));
});

final profileProvider = FutureProvider<Profile?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  return ref.watch(authRepositoryProvider).fetchProfile(user.id);
});

class AuthRepository {
  AuthRepository(this._client);

  final NeonClient _client;

  Future<NeonSession> signUp({
    required String email,
    required String password,
    required String fullName,
  }) {
    return _client.signUp(
      email: email.trim(),
      password: password,
      fullName: fullName.trim(),
    );
  }

  Future<NeonSession> signIn({
    required String email,
    required String password,
  }) {
    return _client.signIn(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> signOut() => _client.signOut();

  Future<void> ensureProfile() async {
    final user = _client.currentUser;
    if (user == null) {
      throw StateError('Not signed in');
    }
    final existing = await fetchProfile(user.id);
    if (existing != null) return;

    final fullName = user.name?.trim();
    final db = await _client.db();
    await db.from('profiles').upsert({
      'id': user.id,
      'full_name': (fullName == null || fullName.isEmpty)
          ? (user.email.split('@').first)
          : fullName,
      'role': 'landlord',
    });
  }

  Future<Profile?> fetchProfile(String userId) async {
    final db = await _client.db();
    final row = await db.from('profiles').select().eq('id', userId).maybeSingle();
    if (row == null) return null;
    return Profile.fromJson(Map<String, dynamic>.from(row));
  }
}
