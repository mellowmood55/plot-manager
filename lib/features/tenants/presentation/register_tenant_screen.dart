import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/neon/neon_client.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/tenants/data/tenant_onboarding_repository.dart';
import 'package:property_manager/features/tenants/data/tenant_repository.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

final tenantOnboardingProvider = Provider<TenantOnboardingRepository>((ref) {
  return TenantOnboardingRepository(ref.watch(neonClientProvider));
});

class RegisterTenantScreen extends ConsumerStatefulWidget {
  const RegisterTenantScreen({
    super.key,
    required this.propertyId,
    this.initialUnitId,
  });

  final String propertyId;
  final String? initialUnitId;

  @override
  ConsumerState<RegisterTenantScreen> createState() =>
      _RegisterTenantScreenState();
}

class _RegisterTenantScreenState extends ConsumerState<RegisterTenantScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _alt = TextEditingController();
  final _id = TextEditingController();
  final _kinName = TextEditingController();
  final _kinPhone = TextEditingController();
  final _deposit = TextEditingController();
  Unit? _unit;
  bool _depositPaid = false;
  bool _loading = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _alt.dispose();
    _id.dispose();
    _kinName.dispose();
    _kinPhone.dispose();
    _deposit.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_unit == null ||
        _name.text.trim().isEmpty ||
        _phone.text.trim().isEmpty ||
        !_email.text.contains('@')) {
      showAppSnack(
        context,
        'Name, phone, email, and vacant unit are required',
        error: true,
      );
      return;
    }

    final repo = ref.read(tenantRepositoryProvider);
    if (!await repo.isPhoneAvailable(widget.propertyId, _phone.text)) {
      if (mounted) {
        showAppSnack(
          context,
          'That phone number is already registered',
          error: true,
        );
      }
      return;
    }
    if (_id.text.trim().isNotEmpty &&
        !await repo.isNationalIdAvailable(widget.propertyId, _id.text)) {
      if (mounted) {
        showAppSnack(
          context,
          'That national ID is already registered',
          error: true,
        );
      }
      return;
    }

    setState(() => _loading = true);
    try {
      await ref.read(tenantOnboardingProvider).registerTenantWithAccount(
            propertyId: widget.propertyId,
            unitId: _unit!.id,
            fullName: _name.text,
            phone: _phone.text,
            email: _email.text,
            altPhone: _alt.text,
            nationalId: _id.text,
            nextOfKinName: _kinName.text,
            nextOfKinPhone: _kinPhone.text,
            depositKes: double.tryParse(_deposit.text),
            depositPaid: _depositPaid,
          );
      ref.invalidate(tenantsProvider(widget.propertyId));
      ref.invalidate(unitsProvider(widget.propertyId));
      ref.invalidate(activeTenanciesProvider(widget.propertyId));
      if (mounted) {
        showAppSnack(
          context,
          'Tenant registered. Login: email · password = phone digits',
        );
        context.pop();
      }
    } catch (e) {
      // Fallback without Auth account if Neon Auth sign-up / RPC fails
      final msg = e.toString();
      if (msg.contains('Auth') ||
          msg.contains('register_tenant') ||
          msg.contains('404') ||
          msg.contains('Failed host lookup') ||
          msg.contains('sign-up')) {
        try {
          await _fallbackLocalRegister();
          if (mounted) {
            showAppSnack(
              context,
              'Tenant + unit linked without login. Check Neon Auth / register_tenant_account RPC.',
            );
            context.pop();
          }
          return;
        } catch (e2) {
          if (mounted) showAppSnack(context, e2.toString(), error: true);
          return;
        }
      }
      if (mounted) showAppSnack(context, msg, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _fallbackLocalRegister() async {
    final tenant = await ref.read(tenantRepositoryProvider).createTenant(
          propertyId: widget.propertyId,
          fullName: _name.text,
          phone: _phone.text,
          altPhone: _alt.text,
          nationalId: _id.text,
          email: _email.text,
          nextOfKinName: _kinName.text,
          nextOfKinPhone: _kinPhone.text,
        );
    await ref.read(tenantRepositoryProvider).assignTenant(
          unitId: _unit!.id,
          tenantId: tenant.id,
          startDate: DateTime.now(),
          rentKesSnapshot: _unit!.rentKes,
          depositKes: double.tryParse(_deposit.text),
          depositPaid: _depositPaid,
        );
    ref.invalidate(tenantsProvider(widget.propertyId));
    ref.invalidate(unitsProvider(widget.propertyId));
  }

  @override
  Widget build(BuildContext context) {
    final units = ref.watch(unitsProvider(widget.propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Register tenant')),
        body: units.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (unitList) {
            final vacant =
                unitList.where((u) => u.status == UnitStatus.vacant).toList();
            if (_unit == null && widget.initialUnitId != null) {
              final match =
                  vacant.where((u) => u.id == widget.initialUnitId).firstOrNull;
              if (match != null) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _unit == null) setState(() => _unit = match);
                });
              }
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                GlowCard(
                  glowColor: AppColors.accent,
                  child: const Text(
                    'Creates tenant profile, occupies a vacant unit, and '
                    'provisions login (email + password = phone digits).',
                    style: TextStyle(height: 1.4),
                  ),
                ),
                DropdownButtonFormField<Unit>(
                  // ignore: deprecated_member_use
                  value: _unit,
                  decoration: const InputDecoration(labelText: 'Vacant unit'),
                  items: vacant
                      .map(
                        (u) => DropdownMenuItem(
                          value: u,
                          child: Text(
                            '${u.code} · ${u.unitType?.name ?? ''} · ${formatKes(u.rentKes)}',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _unit = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Full name'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone (initial password = digits)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email (login)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _id,
                  decoration: const InputDecoration(labelText: 'National ID'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _alt,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Alt phone'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _kinName,
                  decoration: const InputDecoration(labelText: 'Next of kin'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _kinPhone,
                  keyboardType: TextInputType.phone,
                  decoration:
                      const InputDecoration(labelText: 'Next of kin phone'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _deposit,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Deposit (KES)'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Deposit paid'),
                  value: _depositPaid,
                  activeThumbColor: AppColors.accentGreen,
                  onChanged: (v) => setState(() => _depositPaid = v),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _loading ? null : _submit,
                  child: _loading
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Register & occupy unit'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
