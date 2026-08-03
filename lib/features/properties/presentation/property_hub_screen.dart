import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/realtime/realtime_sync.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/announcements/data/announcement_repository.dart';
import 'package:property_manager/features/maintenance/presentation/maintenance_board_screen.dart';
import 'package:property_manager/features/properties/data/property_repository.dart';
import 'package:property_manager/features/rent/presentation/rent_screen.dart';
import 'package:property_manager/features/reports/presentation/reports_screen.dart';
import 'package:property_manager/features/tenants/presentation/tenant_registry_screen.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/features/units/presentation/units_screen.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';
import 'package:property_manager/shared/widgets/tab_search_field.dart';

class PropertyHubScreen extends ConsumerStatefulWidget {
  const PropertyHubScreen({super.key, required this.propertyId});

  final String propertyId;

  @override
  ConsumerState<PropertyHubScreen> createState() => _PropertyHubScreenState();
}

class _PropertyHubScreenState extends ConsumerState<PropertyHubScreen> {
  int _index = 0;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToTab(int i) {
    setState(() => _index = i);
    _pageController.animateToPage(
      i,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _composeAnnouncement(BuildContext context) async {
    final title = TextEditingController();
    final body = TextEditingController();
    final send = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Announce to tenants'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: body,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Message'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (send != true) {
      title.dispose();
      body.dispose();
      return;
    }
    if (title.text.trim().isEmpty) {
      if (context.mounted) {
        showAppSnack(context, 'Title is required', error: true);
      }
      title.dispose();
      body.dispose();
      return;
    }
    try {
      await ref.read(announcementRepositoryProvider).create(
            propertyId: widget.propertyId,
            title: title.text,
            body: body.text,
          );
      ref.invalidate(announcementsProvider(widget.propertyId));
      if (context.mounted) showAppSnack(context, 'Announcement sent');
    } catch (e) {
      if (context.mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      title.dispose();
      body.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Live auto-refresh: invalidates property providers on any DB change.
    ref.watch(propertyRealtimeProvider(widget.propertyId));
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
          leading: IconButton(
            tooltip: 'Back to properties',
            icon: const Icon(Icons.arrow_back),
            onPressed: () =>
                context.canPop() ? context.pop() : context.go('/'),
          ),
          title: property.when(
            data: (p) => Text(p.name),
            loading: () => const Text('Property'),
            error: (_, _) => const Text('Property'),
          ),
          actions: [
            IconButton(
              tooltip: 'Announce to tenants',
              onPressed: () => _composeAnnouncement(context),
              icon: const Icon(Icons.campaign_outlined),
            ),
            IconButton(
              tooltip: 'Alerts',
              onPressed: () => context.push('/notifications'),
              icon: const Icon(Icons.notifications_outlined),
            ),
            IconButton(
              tooltip: 'Settings',
              onPressed: () =>
                  context.push('/properties/${widget.propertyId}/settings'),
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
        ),
        body: PageView(
          controller: _pageController,
          onPageChanged: (i) => setState(() => _index = i),
          children: pages,
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: AppColors.surface,
          indicatorColor: AppColors.accent.withValues(alpha: 0.25),
          selectedIndex: _index,
          onDestinationSelected: _goToTab,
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

class _OverviewTab extends ConsumerStatefulWidget {
  const _OverviewTab({required this.propertyId});

  final String propertyId;

  @override
  ConsumerState<_OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends ConsumerState<_OverviewTab> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final propertyId = widget.propertyId;
    final property = ref.watch(propertyProvider(propertyId));
    final units = ref.watch(unitsProvider(propertyId));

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
        final q = _search.text.trim().toLowerCase();

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            TabSearchField(
              controller: _search,
              hintText: 'Search unit types…',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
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
                  Text('Occupancy', style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 12),
                  Text(
                    '$occupied occupied · $vacant vacant · ${unitList.length} units',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (p.address != null && p.address!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(p.address!, style: TextStyle(color: AppColors.muted)),
                  ],
                ],
              ),
            ),
            const SectionHeader(title: 'Unit types'),
            units.when(
              data: (list) {
                var groups = _groupByType(list);
                if (q.isNotEmpty) {
                  groups = groups
                      .where((g) => g.name.toLowerCase().contains(q))
                      .toList();
                }
                if (groups.isEmpty) {
                  return Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      list.isEmpty
                          ? 'No units yet. Add units to see occupancy by type.'
                          : 'No unit types match your search',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  );
                }
                return Column(
                  children: groups
                      .map((g) =>
                          _UnitTypeCard(propertyId: propertyId, group: g))
                      .toList(),
                );
              },
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text('$e'),
            ),
            const SizedBox(height: 8),
            Text(
              'Tap a unit type to see its units. Use the tabs below for tenants, maintenance, rent, and reports.',
              style: TextStyle(color: AppColors.muted),
            ),
          ],
        );
      },
    );
  }

  List<_UnitTypeGroup> _groupByType(List<Unit> units) {
    final map = <String, _UnitTypeGroup>{};
    for (final u in units) {
      final name = u.unitType?.name ?? 'Unspecified';
      final g = map.putIfAbsent(
        name,
        () => _UnitTypeGroup(name: name, rentKes: u.rentKes),
      );
      g.total++;
      if (u.status == UnitStatus.occupied) {
        g.occupied++;
      } else if (u.status == UnitStatus.vacant) {
        g.vacant++;
      } else {
        g.other++;
      }
    }
    final list = map.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return list;
  }
}

class _UnitTypeGroup {
  _UnitTypeGroup({required this.name, required this.rentKes});

  final String name;
  final double rentKes;
  int total = 0;
  int occupied = 0;
  int vacant = 0;
  int other = 0;
}

class _UnitTypeCard extends StatelessWidget {
  const _UnitTypeCard({required this.propertyId, required this.group});

  final String propertyId;
  final _UnitTypeGroup group;

  @override
  Widget build(BuildContext context) {
    return GlowCard(
      onTap: () => context.push(
        '/properties/$propertyId/units?type=${Uri.encodeComponent(group.name)}',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  group.name,
                  style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 17),
                ),
              ),
              Text(
                formatKes(group.rentKes),
                style: TextStyle(
                  color: AppColors.accentGreen,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _pill('${group.occupied} occupied', AppColors.accent),
              const SizedBox(width: 8),
              _pill('${group.vacant} vacant', AppColors.accentGreen),
              if (group.other > 0) ...[
                const SizedBox(width: 8),
                _pill('${group.other} other', AppColors.muted),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _pill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}
