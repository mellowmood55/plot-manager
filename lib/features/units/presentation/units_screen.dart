import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/properties/data/property_repository.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';
import 'package:property_manager/shared/widgets/tab_search_field.dart';

class UnitsScreen extends ConsumerStatefulWidget {
  const UnitsScreen({
    super.key,
    required this.propertyId,
    this.embedded = false,
    this.typeName,
  });

  final String propertyId;
  final bool embedded;

  /// When set, only units of this unit-type name are shown (with a clear chip).
  final String? typeName;

  @override
  ConsumerState<UnitsScreen> createState() => _UnitsScreenState();
}

class _UnitsScreenState extends ConsumerState<UnitsScreen> {
  String? _typeFilter;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _typeFilter = widget.typeName;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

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

  bool _matchesQuery(Unit u, String q) {
    if (q.isEmpty) return true;
    final hay = [
      u.code,
      'floor ${u.floor}',
      '${u.floor}',
      u.unitType?.name ?? '',
      u.activeTenantName ?? '',
      unitStatusToDb(u.status),
    ].join(' ').toLowerCase();
    return hay.contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final propertyId = widget.propertyId;
    final units = ref.watch(unitsProvider(propertyId));
    final property = ref.watch(propertyProvider(propertyId));

    final unitList = units.asData?.value;
    final prop = property.asData?.value;
    final capacityFull = unitList != null &&
        prop != null &&
        unitList.length >= prop.totalCapacity;

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: widget.embedded ? null : AppBar(title: const Text('Units')),
        floatingActionButton: capacityFull
            ? FloatingActionButton.extended(
                heroTag: 'fab-units-$propertyId',
                onPressed: null,
                backgroundColor: AppColors.muted,
                foregroundColor: AppColors.text,
                icon: const Icon(Icons.block),
                label: const Text('All units allocated'),
              )
            : FloatingActionButton.extended(
                heroTag: 'fab-units-$propertyId',
                onPressed: () =>
                    context.push('/properties/$propertyId/units/new'),
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.onAccent,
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
                  child: Text('$e', style: TextStyle(color: AppColors.danger)),
                ),
              ],
            ),
            data: (all) {
              final q = _search.text.trim().toLowerCase();
              var list = _typeFilter == null
                  ? all
                  : all
                      .where((u) => u.unitType?.name == _typeFilter)
                      .toList();
              list = list.where((u) => _matchesQuery(u, q)).toList();

              return CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        TabSearchField(
                          controller: _search,
                          hintText: 'Search units, floor, tenant…',
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 12),
                        _RevenueCard(propertyId: propertyId),
                        if (_typeFilter != null) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: InputChip(
                              avatar:
                                  const Icon(Icons.filter_alt, size: 18),
                              label: Text('Type: $_typeFilter'),
                              onDeleted: () =>
                                  setState(() => _typeFilter = null),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                      ]),
                    ),
                  ),
                  if (all.isEmpty)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'No units yet. Add a unit with floor + type — rent fills from the type.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    )
                  else if (list.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          'No units match your search',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.72,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (context, i) {
                            final u = list[i];
                            return GlowCard(
                              margin: EdgeInsets.zero,
                              padding: const EdgeInsets.all(12),
                              glowColor: _statusColor(u.status),
                              onTap: () => context.push(
                                '/properties/$propertyId/units/${u.id}/detail',
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    u.code,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  StatusChip(
                                    label: unitStatusToDb(u.status)
                                        .replaceAll('_', ' '),
                                    color: _statusColor(u.status),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Fl ${u.floor} · ${u.unitType?.name ?? 'Type'}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    formatKes(u.rentKes),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                      color: AppColors.accentGreen,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    u.activeTenantName ?? 'No tenant',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  const SizedBox(height: 4),
                                  if (u.status == UnitStatus.vacant)
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        padding: EdgeInsets.zero,
                                        minimumSize: const Size(0, 28),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      onPressed: () => context.push(
                                        '/properties/$propertyId/tenants/register?unitId=${u.id}',
                                      ),
                                      child: const Text('Register'),
                                    ),
                                  if (u.status == UnitStatus.occupied)
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        padding: EdgeInsets.zero,
                                        minimumSize: const Size(0, 28),
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      onPressed: () => context.push(
                                        '/properties/$propertyId/units/${u.id}/move-out',
                                      ),
                                      child: const Text('Move-out'),
                                    ),
                                ],
                              ),
                            );
                          },
                          childCount: list.length,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RevenueCard extends ConsumerWidget {
  const _RevenueCard({required this.propertyId});

  final String propertyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final revenueAsync = ref.watch(propertyRevenueProvider(propertyId));
    return GlowCard(
      glowColor: AppColors.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_wallet_outlined,
                  color: AppColors.accent),
              const SizedBox(width: 8),
              Text(
                'Total revenue',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Property-wide · not tied to a single unit',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          revenueAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(minHeight: 3),
            ),
            error: (e, _) =>
                Text('$e', style: TextStyle(color: AppColors.danger)),
            data: (r) => Row(
              children: [
                Expanded(
                  child: _stat('Collected', formatKes(r.collectedKes),
                      AppColors.accentGreen),
                ),
                Expanded(
                  child: _stat(
                      'Billed', formatKes(r.billedKes), AppColors.text),
                ),
                Expanded(
                  child: _stat(
                    'Outstanding',
                    formatKes(r.outstandingKes),
                    r.outstandingKes > 0
                        ? AppColors.danger
                        : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: AppColors.muted, fontSize: 12)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
      ],
    );
  }
}
