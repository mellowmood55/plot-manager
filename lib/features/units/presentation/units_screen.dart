import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

class UnitsScreen extends ConsumerWidget {
  const UnitsScreen({
    super.key,
    required this.propertyId,
    this.embedded = false,
  });

  final String propertyId;
  final bool embedded;

  Color _statusColor(UnitStatus s) {
    switch (s) {
      case UnitStatus.vacant:
        return AppColors.accentGreen;
      case UnitStatus.occupied:
        return AppColors.accent;
      case UnitStatus.underMaintenance:
        return AppColors.danger;
      case UnitStatus.reserved:
        return AppColors.muted;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final units = ref.watch(unitsProvider(propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: embedded ? null : AppBar(title: const Text('Units')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => context.push('/properties/$propertyId/units/new'),
          backgroundColor: AppColors.accent,
          foregroundColor: const Color(0xFF1A1200),
          icon: const Icon(Icons.add),
          label: const Text('Add unit'),
        ),
        body: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(unitsProvider(propertyId));
            await ref.read(unitsProvider(propertyId).future);
          },
          child: units.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('$e', style: const TextStyle(color: AppColors.danger)),
                ),
              ],
            ),
            data: (list) {
              if (list.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.all(24),
                  children: const [
                    SizedBox(height: 80),
                    Text(
                      'No units yet. Add a unit with floor + type — rent fills from the type.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ],
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final u = list[i];
                  return GlowCard(
                    glowColor: _statusColor(u.status),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                u.code,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 20,
                                ),
                              ),
                            ),
                            StatusChip(
                              label: unitStatusToDb(u.status)
                                  .replaceAll('_', ' '),
                              color: _statusColor(u.status),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Floor ${u.floor} · ${u.unitType?.name ?? 'Type'} · ${formatKes(u.rentKes)}',
                          style: const TextStyle(color: AppColors.muted),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${u.activeTenantName ?? 'No tenant'} · ${unitConditionToDb(u.condition).replaceAll('_', ' ')}',
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (u.status == UnitStatus.vacant)
                              TextButton(
                                onPressed: () => context.push(
                                  '/properties/$propertyId/tenants/register?unitId=${u.id}',
                                ),
                                child: const Text('Register tenant'),
                              ),
                            if (u.status == UnitStatus.occupied)
                              TextButton(
                                onPressed: () => context.push(
                                  '/properties/$propertyId/units/${u.id}/move-out',
                                ),
                                child: const Text('Move-out'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
