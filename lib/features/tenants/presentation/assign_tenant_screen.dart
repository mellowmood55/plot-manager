import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/tenants/data/tenant_repository.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';

class AssignTenantScreen extends ConsumerStatefulWidget {
  const AssignTenantScreen({
    super.key,
    required this.propertyId,
    this.initialUnitId,
  });

  final String propertyId;
  final String? initialUnitId;

  @override
  ConsumerState<AssignTenantScreen> createState() => _AssignTenantScreenState();
}

class _AssignTenantScreenState extends ConsumerState<AssignTenantScreen> {
  Unit? _unit;
  Tenant? _tenant;
  final _deposit = TextEditingController();
  bool _depositPaid = false;
  bool _loading = false;

  @override
  void dispose() {
    _deposit.dispose();
    super.dispose();
  }

  Future<void> _assign() async {
    if (_unit == null || _tenant == null) {
      showAppSnack(context, 'Select a vacant unit and a tenant', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final rent = _unit!.rentKes;
      await ref.read(tenantRepositoryProvider).assignTenant(
            unitId: _unit!.id,
            tenantId: _tenant!.id,
            startDate: DateTime.now(),
            rentKesSnapshot: rent,
            depositKes: double.tryParse(_deposit.text),
            depositPaid: _depositPaid,
          );
      ref.invalidate(unitsProvider(widget.propertyId));
      ref.invalidate(activeTenanciesProvider(widget.propertyId));
      if (mounted) {
        showAppSnack(context, 'Unit marked occupied');
        context.pop();
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final units = ref.watch(unitsProvider(widget.propertyId));
    final tenants = ref.watch(tenantsProvider(widget.propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Assign tenant')),
        body: units.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (unitList) {
            final vacant = unitList
                .where((u) => u.status == UnitStatus.vacant)
                .toList();
            if (_unit == null && widget.initialUnitId != null) {
              final match = vacant
                  .where((u) => u.id == widget.initialUnitId)
                  .firstOrNull;
              if (match != null) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _unit == null) {
                    setState(() => _unit = match);
                  }
                });
              }
            }

            return tenants.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('$e')),
              data: (tenantList) {
                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    const SectionHeader(
                      title: 'Occupy a vacant unit',
                      subtitle: 'Rent locks from the unit type snapshot',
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
                    DropdownButtonFormField<Tenant>(
                      // ignore: deprecated_member_use
                      value: _tenant,
                      decoration: const InputDecoration(labelText: 'Tenant'),
                      items: tenantList
                          .map(
                            (t) => DropdownMenuItem(
                              value: t,
                              child: Text('${t.fullName} · ${t.phone}'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _tenant = v),
                    ),
                    if (_unit != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Lease rent: ${formatKes(_unit!.rentKes)}',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.accentGreen,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: _deposit,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration:
                          const InputDecoration(labelText: 'Deposit (KES)'),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Deposit paid'),
                      value: _depositPaid,
                      activeThumbColor: AppColors.accentGreen,
                      onChanged: (v) => setState(() => _depositPaid = v),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: _loading ? null : _assign,
                      child: _loading
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Assign & occupy'),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
