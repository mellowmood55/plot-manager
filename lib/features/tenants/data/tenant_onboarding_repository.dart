import 'dart:convert';
import 'dart:typed_data';

import 'package:property_manager/core/neon/neon_client.dart';

String _bytesToPgHex(Uint8List bytes) {
  final sb = StringBuffer(r'\x');
  for (final b in bytes) {
    sb.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return sb.toString();
}

/// Creates Neon Auth user + tenant row + tenancy via detached sign-up + RPC.
class TenantOnboardingRepository {
  TenantOnboardingRepository(this._client);

  final NeonClient _client;

  Future<Map<String, dynamic>> registerTenantWithAccount({
    required String propertyId,
    required String unitId,
    required String fullName,
    required String phone,
    required String email,
    String? altPhone,
    String? nationalId,
    String? nextOfKinName,
    String? nextOfKinPhone,
    double? depositKes,
    bool depositPaid = false,
  }) async {
    final password = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (password.length < 6) {
      throw Exception(
        'Phone must yield at least 6 digits for initial password',
      );
    }

    final user = await _client.signUpUserDetached(
      email: email.trim().toLowerCase(),
      password: password,
      fullName: fullName.trim(),
    );

    final result = await _client.rpc(
      'register_tenant_account',
      params: {
        'p_property_id': propertyId,
        'p_unit_id': unitId,
        'p_user_id': user.id,
        'p_full_name': fullName.trim(),
        'p_phone': phone.trim(),
        'p_email': email.trim().toLowerCase(),
        'p_alt_phone': altPhone?.trim(),
        'p_national_id': nationalId?.trim(),
        'p_next_of_kin_name': nextOfKinName?.trim(),
        'p_next_of_kin_phone': nextOfKinPhone?.trim(),
        'p_deposit_kes': depositKes,
        'p_deposit_paid': depositPaid,
      },
    );

    if (result is Map<String, dynamic>) return result;
    if (result is Map) return Map<String, dynamic>.from(result);
    if (result is String) {
      final decoded = jsonDecode(result);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    }
    return {'ok': true, 'user_id': user.id};
  }
}

class NotificationRepository {
  NotificationRepository(this._client);

  final NeonClient _client;

  Future<List<Map<String, dynamic>>> listMine() async {
    final db = await _client.db();
    final rows = await db
        .from('notifications')
        .select()
        .order('created_at', ascending: false)
        .limit(50);
    return (rows as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> markRead(String id) async {
    final db = await _client.db();
    await db.from('notifications').update({
      'read_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id);
  }

  Future<void> create({
    required String type,
    required String title,
    String? body,
    String? propertyId,
  }) async {
    final uid = _client.currentUser?.id;
    if (uid == null) return;
    final db = await _client.db();
    await db.from('notifications').insert({
      'user_id': uid,
      'property_id': propertyId,
      'type': type,
      'title': title,
      'body': body,
    });
  }
}

class TicketPhotoUpload {
  TicketPhotoUpload(this._client);

  final NeonClient _client;

  Future<void> upload({
    required String propertyId,
    required String unitId,
    required String ticketId,
    required Uint8List bytes,
    required String ext,
  }) async {
    final path =
        '$propertyId/$unitId/${DateTime.now().millisecondsSinceEpoch}.$ext';
    final db = await _client.db();
    await db.from('ticket_photos').insert({
      'ticket_id': ticketId,
      'storage_path': path,
      'content': _bytesToPgHex(bytes),
    });
  }
}
