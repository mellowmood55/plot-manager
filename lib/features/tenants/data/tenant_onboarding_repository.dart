import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Creates Auth user + tenant row + tenancy in one Edge Function call.
class TenantOnboardingRepository {
  TenantOnboardingRepository(this._client);

  final SupabaseClient _client;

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
    final response = await _client.functions.invoke(
      'create-tenant-account',
      body: {
        'property_id': propertyId,
        'unit_id': unitId,
        'full_name': fullName.trim(),
        'phone': phone.trim(),
        'email': email.trim().toLowerCase(),
        'alt_phone': altPhone?.trim(),
        'national_id': nationalId?.trim(),
        'next_of_kin_name': nextOfKinName?.trim(),
        'next_of_kin_phone': nextOfKinPhone?.trim(),
        'deposit_kes': depositKes,
        'deposit_paid': depositPaid,
      },
    );

    if (response.status >= 400) {
      final data = response.data;
      final message = data is Map && data['error'] != null
          ? data['error'].toString()
          : 'Failed to create tenant account (${response.status})';
      throw Exception(message);
    }

    final data = response.data;
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return {};
  }
}

class NotificationRepository {
  NotificationRepository(this._client);

  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> listMine() async {
    final rows = await _client
        .from('notifications')
        .select()
        .order('created_at', ascending: false)
        .limit(50);
    return (rows as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  Future<void> markRead(String id) async {
    await _client.from('notifications').update({
      'read_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id);
  }

  Future<void> create({
    required String type,
    required String title,
    String? body,
    String? propertyId,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    await _client.from('notifications').insert({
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

  final SupabaseClient _client;

  Future<void> upload({
    required String propertyId,
    required String unitId,
    required String ticketId,
    required Uint8List bytes,
    required String ext,
  }) async {
    final path =
        '$propertyId/$unitId/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _client.storage.from('ticket-photos').uploadBinary(path, bytes);
    await _client.from('ticket_photos').insert({
      'ticket_id': ticketId,
      'storage_path': path,
    });
  }
}
