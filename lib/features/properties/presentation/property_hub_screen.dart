import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/maintenance/presentation/maintenance_board_screen.dart';
import 'package:property_manager/features/properties/data/property_repository.dart';
import 'package:property_manager/features/rent/presentation/rent_screen.dart';
import 'package:property_manager/features/reports/presentation/reports_screen.dart';
import 'package:property_manager/features/tenants/presentation/tenant_registry_screen.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/features/units/presentation/units_screen.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

class PropertyHubScreen extends ConsumerStatefulWidget {
  const PropertyHubScreen({super.key, required this.propertyId});

  final String propertyId;

  @override
  ConsumerState<PropertyHubScreen> createState() => _PropertyHubScreenState();
}

class _PropertyHubScreenState extends ConsumerState<PropertyHubScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final property = ref.watch(propertyProvider(widget.propertyId));
    final pages = [
      _OverviewTab(propertyId: widget.propertyId),
      UnitsScreen(propertyId: widget.propertyId, embedded: true),
      TenantRegistryScreen(propertyId: widget.propertyId, embedded: true),
      MaintenanceBoardScreen(propertyId: widget.propertyId, embedded: true),
      RentScreen(propertyId: widget.propertyId, embedded: true),
      ReportsScreen(propertyId: widget.propertyId, embedded: true),
    ];

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: property.when(
            data: (p) => Text(p.name),
            loading: () => const Text('Property'),
            error: (_, _) => const Text('Property'),
          ),
          actions: [
            IconButton(
              tooltip: 'Alerts',
              onPressed: () => context.push('/notifications'),
              icon: const Icon(Icons.notifications_outlined),
            ),
          ],
        ),
        body: IndexedStack(index: _index, children: pages),
        bottomNavigationBar: NavigationBar(
          backgroundColor: AppColors.surface,
          indicatorColor: AppColors.accent.withValues(alpha: 0.25),
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              label: 'Overview',
            ),
            NavigationDestination(
              icon: Icon(Icons.apartment_outlined),
              label: 'Units',
            ),
            NavigationDestination(
              icon: Icon(Icons.people_outline),
              label: 'Tenants',
            ),
            NavigationDestination(
              icon: Icon(Icons.build_outlined),
              label: 'Maintain',
            ),
            NavigationDestination(
              icon: Icon(Icons.payments_outlined),
              label: 'Rent',
            ),
            NavigationDestination(
              icon: Icon(Icons.analytics_outlined),
              label: 'Reports',
            ),
          ],
        ),
      ),
    );
  }
}

class _OverviewTab extends ConsumerWidget {
  const _OverviewTab({required this.propertyId});

  final String propertyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final property = ref.watch(propertyProvider(propertyId));
    final units = ref.watch(unitsProvider(propertyId));
    final types = ref.watch(unitTypesProvider(propertyId));

    return property.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (p) {
        final unitList = units.asData?.value ?? [];
        final vacant =
            unitList.where((u) => u.status == UnitStatus.vacant).length;
        final occupied =
            unitList.where((u) => u.status == UnitStatus.occupied).length;
        final occupancy =
            unitList.isEmpty ? 0.0 : occupied / unitList.length;

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            GlowCard(
              glowColor: AppColors.accentGreen,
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
            const SectionHeader(title: 'Unit type rents'),
            types.when(
              data: (list) => Column(
                children: list
                    .map(
                      (t) => GlowCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(t.name,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(
                              formatKes(t.rentKes),
                              style: const TextStyle(
                                color: AppColors.accentGreen,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text('$e'),
            ),
            const SizedBox(height: 8),
            const Text(
              'Use the tabs below for units, tenants, maintenance, rent, and reports.',
              style: TextStyle(color: AppColors.muted),
            ),
          ],
        );
      },
    );
  }
}
