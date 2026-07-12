import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/features/auth/data/auth_repository.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TenantPortalScreen extends ConsumerStatefulWidget {
  const TenantPortalScreen({super.key});

  @override
  ConsumerState<TenantPortalScreen> createState() => _TenantPortalScreenState();
}

class _TenantPortalScreenState extends ConsumerState<TenantPortalScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  Map<String, dynamic>? _tenancy;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final client = ref.read(supabaseClientProvider);
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;
    final tenant = await client
        .from('tenants')
        .select('id, full_name, phone, email')
        .eq('user_id', uid)
        .maybeSingle();
    if (tenant == null) {
      if (mounted) setState(() => _tenancy = {'tenant': null, 'tenancy': null});
      return;
    }
    final tenancy = await client
        .from('tenancies')
        .select('*, units ( code, property_id ), rent_kes_snapshot')
        .eq('tenant_id', tenant['id'])
        .eq('is_active', true)
        .maybeSingle();
    if (mounted) {
      setState(() {
        _tenancy = {
          'tenant': tenant,
          'tenancy': tenancy,
        };
      });
    }
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    if (_password.text.length < 6 || _password.text != _confirm.text) {
      showAppSnack(context, 'Passwords must match (min 6 chars)', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(supabaseClientProvider).auth.updateUser(
            UserAttributes(password: _password.text),
          );
      _password.clear();
      _confirm.clear();
      if (mounted) showAppSnack(context, 'Password updated');
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tenant = _tenancy?['tenant'] as Map?;
    final tenancy = _tenancy?['tenancy'] as Map?;
    final unit = tenancy?['units'] as Map?;

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Tenant portal'),
          actions: [
            IconButton(
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            GlowCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tenant?['full_name'] as String? ?? 'Tenant',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 22,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Unit ${unit?['code'] ?? '—'}',
                    style: const TextStyle(color: AppColors.accentGreen),
                  ),
                  if (tenancy != null)
                    Text(
                      'Rent snapshot: KES ${tenancy['rent_kes_snapshot']}',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                ],
              ),
            ),
            const SectionHeader(
              title: 'Change password',
              subtitle: 'Initial password was your phone digits',
            ),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'New password'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirm,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Confirm password'),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _loading ? null : _changePassword,
              child: _loading
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Update password'),
            ),
          ],
        ),
      ),
    );
  }
}
