import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(supabaseClientProvider));
});

final profileProvider = FutureProvider<Profile?>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return null;
  return ref.watch(authRepositoryProvider).fetchProfile(user.id);
});

class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
  }) {
    return _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': fullName.trim(), 'role': 'landlord'},
    );
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) {
    return _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> signOut() => _client.auth.signOut();

  Future<void> ensureProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('Not signed in');
    }
    final existing = await fetchProfile(user.id);
    if (existing != null) return;

    final fullName = (user.userMetadata?['full_name'] as String?)?.trim();
    await _client.from('profiles').upsert({
      'id': user.id,
      'full_name': (fullName == null || fullName.isEmpty)
          ? (user.email?.split('@').first ?? 'Landlord')
          : fullName,
      'role': 'landlord',
    });
  }

  Future<Profile?> fetchProfile(String userId) async {
    final row = await _client
        .from('profiles')
        .select()
        .eq('id', userId)
        .maybeSingle();
    if (row == null) return null;
    return Profile.fromJson(row);
  }
}
