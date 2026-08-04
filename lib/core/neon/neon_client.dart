import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:postgrest/postgrest.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Neon Auth (Better Auth) user.
class NeonUser {
  NeonUser({
    required this.id,
    required this.email,
    this.name,
    this.image,
  });

  final String id;
  final String email;
  final String? name;
  final String? image;

  Map<String, dynamic> get userMetadata => {
        if (name != null) 'full_name': name,
      };

  factory NeonUser.fromJson(Map<String, dynamic> json) {
    return NeonUser(
      id: json['id'] as String,
      email: json['email'] as String? ?? '',
      name: json['name'] as String?,
      image: json['image'] as String?,
    );
  }
}

class NeonSession {
  NeonSession({
    required this.token,
    required this.user,
    this.expiresAt,
  });

  final String token;
  final NeonUser user;
  final DateTime? expiresAt;
}

class NeonAuthException implements Exception {
  NeonAuthException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// Managed Better Auth + Neon Data API client for Flutter.
class NeonClient {
  NeonClient({
    required this.authUrl,
    required this.dataApiUrl,
  });

  final String authUrl;
  final String dataApiUrl;

  NeonSession? _session;
  String? _jwt;
  DateTime? _jwtExpiresAt;
  final _authController = StreamController<NeonSession?>.broadcast();

  NeonSession? get currentSession => _session;
  NeonUser? get currentUser => _session?.user;
  Stream<NeonSession?> get onAuthStateChange async* {
    yield _session;
    yield* _authController.stream;
  }

  static const _sessionKey = 'neon_session_token';
  static const _userKey = 'neon_user_json';

  Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_sessionKey);
    final userJson = prefs.getString(_userKey);
    if (token == null || userJson == null) return;
    _session = NeonSession(
      token: token,
      user: NeonUser.fromJson(jsonDecode(userJson) as Map<String, dynamic>),
    );
    try {
      await getSession();
      await refreshJwt();
      _authController.add(_session);
    } catch (_) {
      await _clearLocal();
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    if (_session == null) {
      await prefs.remove(_sessionKey);
      await prefs.remove(_userKey);
      return;
    }
    await prefs.setString(_sessionKey, _session!.token);
    await prefs.setString(
      _userKey,
      jsonEncode({
        'id': _session!.user.id,
        'email': _session!.user.email,
        'name': _session!.user.name,
        'image': _session!.user.image,
      }),
    );
  }

  Future<void> _clearLocal() async {
    _session = null;
    _jwt = null;
    _jwtExpiresAt = null;
    await _persist();
    _authController.add(null);
  }

  Map<String, String> get _jsonHeaders => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };

  Map<String, String> _sessionHeaders() {
    final h = Map<String, String>.from(_jsonHeaders);
    final token = _session?.token;
    if (token != null && token.isNotEmpty) {
      h['Authorization'] = 'Bearer $token';
    }
    return h;
  }

  Uri _auth(String path) {
    final base = authUrl.endsWith('/') ? authUrl.substring(0, authUrl.length - 1) : authUrl;
    final p = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$base$p');
  }

  Future<Map<String, dynamic>> _authJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool withSession = false,
  }) async {
    final headers = withSession ? _sessionHeaders() : _jsonHeaders;
    final uri = _auth(path);
    late http.Response res;
    if (method == 'GET') {
      res = await http.get(uri, headers: headers);
    } else if (method == 'POST') {
      res = await http.post(
        uri,
        headers: headers,
        body: body == null ? null : jsonEncode(body),
      );
    } else {
      throw UnsupportedError(method);
    }

    Map<String, dynamic>? data;
    if (res.body.isNotEmpty) {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        data = decoded;
      } else if (decoded is Map) {
        data = Map<String, dynamic>.from(decoded);
      }
    }

    if (res.statusCode >= 400) {
      final msg = data?['message']?.toString() ??
          data?['error']?.toString() ??
          'Auth error (${res.statusCode})';
      throw NeonAuthException(msg, statusCode: res.statusCode);
    }
    return data ?? {};
  }

  NeonSession _sessionFromAuthPayload(Map<String, dynamic> data) {
    final userRaw = data['user'];
    final userMap = userRaw is Map
        ? Map<String, dynamic>.from(userRaw)
        : <String, dynamic>{};
    final token = data['token'] as String? ??
        (data['session'] is Map
            ? (data['session'] as Map)['token'] as String?
            : null);
    if (token == null || token.isEmpty) {
      throw NeonAuthException('No session token returned from Neon Auth');
    }
    if (userMap['id'] == null) {
      throw NeonAuthException('No user returned from Neon Auth');
    }
    return NeonSession(
      token: token,
      user: NeonUser.fromJson(userMap),
    );
  }

  Future<NeonSession> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    final data = await _authJson(
      'POST',
      '/sign-up/email',
      body: {
        'email': email.trim(),
        'password': password,
        'name': fullName.trim(),
      },
    );
    _session = _sessionFromAuthPayload(data);
    await _persist();
    await refreshJwt();
    _authController.add(_session);
    return _session!;
  }

  Future<NeonSession> signIn({
    required String email,
    required String password,
  }) async {
    final data = await _authJson(
      'POST',
      '/sign-in/email',
      body: {
        'email': email.trim(),
        'password': password,
      },
    );
    _session = _sessionFromAuthPayload(data);
    await _persist();
    await refreshJwt();
    _authController.add(_session);
    return _session!;
  }

  Future<void> signOut() async {
    try {
      await _authJson('POST', '/sign-out', withSession: true);
    } catch (_) {
      // Ignore network errors on sign-out.
    }
    await _clearLocal();
  }

  Future<NeonSession?> getSession() async {
    if (_session == null) return null;
    final data = await _authJson('GET', '/get-session', withSession: true);
    final userRaw = data['user'];
    final sessionRaw = data['session'];
    if (userRaw is! Map || sessionRaw is! Map) {
      await _clearLocal();
      return null;
    }
    final token = sessionRaw['token'] as String? ?? _session!.token;
    _session = NeonSession(
      token: token,
      user: NeonUser.fromJson(Map<String, dynamic>.from(userRaw)),
    );
    await _persist();
    return _session;
  }

  /// Creates an Auth user without replacing the landlord session.
  Future<NeonUser> signUpUserDetached({
    required String email,
    required String password,
    required String fullName,
  }) async {
    final data = await _authJson(
      'POST',
      '/sign-up/email',
      body: {
        'email': email.trim(),
        'password': password,
        'name': fullName.trim(),
      },
    );
    final userRaw = data['user'];
    if (userRaw is! Map) {
      throw NeonAuthException('Tenant Auth sign-up returned no user');
    }
    return NeonUser.fromJson(Map<String, dynamic>.from(userRaw));
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _authJson(
      'POST',
      '/change-password',
      withSession: true,
      body: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
        'revokeOtherSessions': false,
      },
    );
  }

  Future<String> refreshJwt() async {
    if (_session == null) {
      throw NeonAuthException('Not signed in');
    }
    final data = await _authJson('GET', '/token', withSession: true);
    final token = data['token'] as String?;
    if (token == null || token.isEmpty) {
      // Some deployments return JWT via header only; fall back to session token.
      _jwt = _session!.token;
    } else {
      _jwt = token;
    }
    _jwtExpiresAt = DateTime.now().toUtc().add(const Duration(minutes: 12));
    return _jwt!;
  }

  Future<String> accessToken() async {
    if (_session == null) {
      throw NeonAuthException('Not signed in');
    }
    final needsRefresh = _jwt == null ||
        _jwtExpiresAt == null ||
        DateTime.now().toUtc().isAfter(_jwtExpiresAt!);
    if (needsRefresh) {
      await refreshJwt();
    }
    return _jwt!;
  }

  /// PostgREST client bound to a fresh JWT for this call.
  Future<PostgrestClient> db() async {
    final jwt = await accessToken();
    return PostgrestClient(
      dataApiUrl,
      headers: {
        'Authorization': 'Bearer $jwt',
        'Accept': 'application/json',
      },
      schema: 'public',
    );
  }

  PostgrestQueryBuilder from(String table) {
    // Lazy: callers should prefer `await client.db()` then `.from`.
    // This sync helper uses cached JWT and may 401 if expired.
    final jwt = _jwt ?? _session?.token ?? '';
    return PostgrestClient(
      dataApiUrl,
      headers: {
        'Authorization': 'Bearer $jwt',
        'Accept': 'application/json',
      },
      schema: 'public',
    ).from(table);
  }

  Future<dynamic> rpc(
    String fn, {
    Map<String, dynamic>? params,
  }) async {
    final client = await db();
    return client.rpc(fn, params: params);
  }

  void dispose() {
    _authController.close();
  }
}

NeonClient? _neonSingleton;

final neonClientProvider = Provider<NeonClient>((ref) {
  final client = _neonSingleton;
  if (client == null) {
    throw StateError('Neon client not initialized. Call initNeon() first.');
  }
  return client;
});

final authStateProvider = StreamProvider<NeonSession?>((ref) {
  final client = ref.watch(neonClientProvider);
  return client.onAuthStateChange;
});

final currentUserProvider = Provider<NeonUser?>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(neonClientProvider).currentUser;
});

Future<void> initNeon() async {
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    await dotenv.load(fileName: '.env.example');
  }

  final authUrl = dotenv.env['NEON_AUTH_URL'] ?? '';
  final dataApiUrl = dotenv.env['NEON_DATA_API_URL'] ?? '';

  if (authUrl.isEmpty || dataApiUrl.isEmpty) {
    debugPrint(
      'NEON_AUTH_URL / NEON_DATA_API_URL missing — auth and DB calls will fail.',
    );
  }

  final client = NeonClient(
    authUrl: authUrl.isEmpty
        ? 'https://placeholder.neonauth.local/neondb/auth'
        : authUrl,
    dataApiUrl: dataApiUrl.isEmpty
        ? 'https://placeholder.apirest.local/neondb/rest/v1'
        : dataApiUrl,
  );
  await client.restoreSession();
  _neonSingleton = client;
}
