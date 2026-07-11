import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';

class UnitsScreen extends ConsumerWidget {
  const UnitsScreen({super.key, required this.propertyId});

  final String propertyId;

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
        appBar: AppBar(title: const Text('Units')),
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
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final u = list[i];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      u.code,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      'Floor ${u.floor} · ${u.unitType?.name ?? 'Type'} · ${formatKes(u.rentKes)}\n'
                      '${u.activeTenantName ?? 'No tenant'} · ${unitConditionToDb(u.condition).replaceAll('_', ' ')}',
                    ),
                    isThreeLine: true,
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        StatusChip(
                          label: unitStatusToDb(u.status).replaceAll('_', ' '),
                          color: _statusColor(u.status),
                        ),
                        if (u.status == UnitStatus.occupied)
                          TextButton(
                            onPressed: () => context.push(
                              '/properties/$propertyId/units/${u.id}/move-out',
                            ),
                            child: const Text('Move-out'),
                          ),
                        if (u.status == UnitStatus.vacant)
                          TextButton(
                            onPressed: () => context.push(
                              '/properties/$propertyId/assign?unitId=${u.id}',
                            ),
                            child: const Text('Assign'),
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
