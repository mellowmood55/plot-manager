import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

final authStateProvider = StreamProvider<AuthState>((ref) {
  return ref.watch(supabaseClientProvider).auth.onAuthStateChange;
});

final currentUserProvider = Provider<User?>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(supabaseClientProvider).auth.currentUser;
});

Future<void> initSupabase() async {
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    await dotenv.load(fileName: '.env.example');
  }

  final url = dotenv.env['SUPABASE_URL'] ?? '';
  final anonKey = dotenv.env['SUPABASE_ANON_KEY'] ?? '';

  if (url.isEmpty ||
      anonKey.isEmpty ||
      url.contains('YOUR_PROJECT') ||
      anonKey.contains('YOUR_ANON')) {
    // Still initialize with placeholders so UI can boot; API calls will fail clearly.
  }

  await Supabase.initialize(
    url: url.isEmpty ? 'https://placeholder.supabase.co' : url,
    publishableKey: anonKey.isEmpty ? 'placeholder-anon-key' : anonKey,
  );
}
