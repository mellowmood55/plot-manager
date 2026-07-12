import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/properties/data/property_repository.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';

class PropertyDetailScreen extends ConsumerWidget {
  const PropertyDetailScreen({super.key, required this.propertyId});

  final String propertyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final property = ref.watch(propertyProvider(propertyId));
    final units = ref.watch(unitsProvider(propertyId));
    final types = ref.watch(unitTypesProvider(propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: property.when(
            data: (p) => Text(p.name),
            loading: () => const Text('Property'),
            error: (_, _) => const Text('Property'),
          ),
        ),
        body: property.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (p) {
            final unitList = units.asData?.value ?? [];
            final vacant =
                unitList.where((u) => u.status == UnitStatus.vacant).length;
            final occupied =
                unitList.where((u) => u.status == UnitStatus.occupied).length;
            final occupancy = unitList.isEmpty
                ? 0.0
                : occupied / unitList.length;

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppColors.accentGreen.withValues(alpha: 0.25),
                        AppColors.surface,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${(occupancy * 100).round()}%',
                        style: Theme.of(context).textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.accent,
                            ),
                      ),
                      const Text('Occupancy', style: TextStyle(color: AppColors.muted)),
                      const SizedBox(height: 12),
                      Text(
                        '$occupied occupied · $vacant vacant · ${unitList.length} units',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (p.address != null && p.address!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(p.address!, style: const TextStyle(color: AppColors.muted)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const SectionHeader(title: 'Unit type rents'),
                types.when(
                  data: (list) => Column(
                    children: list
                        .map(
                          (t) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(t.name),
                            trailing: Text(
                              formatKes(t.rentKes),
                              style: const TextStyle(
                                color: AppColors.accentGreen,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('$e'),
                ),
                const SizedBox(height: 12),
                const SectionHeader(title: 'Manage'),
                _NavTile(
                  icon: Icons.apartment,
                  label: 'Units',
                  onTap: () => context.push('/properties/$propertyId/units'),
                ),
                _NavTile(
                  icon: Icons.people_alt_outlined,
                  label: 'Tenant registry',
                  onTap: () => context.push('/properties/$propertyId/tenants'),
                ),
                _NavTile(
                  icon: Icons.person_add_alt_1,
                  label: 'Assign tenant',
                  onTap: () => context.push('/properties/$propertyId/assign'),
                ),
                _NavTile(
                  icon: Icons.build_circle_outlined,
                  label: 'Maintenance board',
                  onTap: () =>
                      context.push('/properties/$propertyId/maintenance'),
                ),
                _NavTile(
                  icon: Icons.payments_outlined,
                  label: 'Rent ledger',
                  onTap: () => context.push('/properties/$propertyId/rent'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: AppColors.accent),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
      onTap: onTap,
    );
  }
}
