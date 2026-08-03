import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/features/tenants/data/tenant_repository.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';
import 'package:property_manager/shared/widgets/tab_search_field.dart';

class TenantRegistryScreen extends ConsumerStatefulWidget {
  const TenantRegistryScreen({
    super.key,
    required this.propertyId,
    this.embedded = false,
  });

  final String propertyId;
  final bool embedded;

  @override
  ConsumerState<TenantRegistryScreen> createState() =>
      _TenantRegistryScreenState();
}

class _TenantRegistryScreenState extends ConsumerState<TenantRegistryScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Tenant t, String? unit, String q) {
    if (q.isEmpty) return true;
    final hay = [
      t.fullName,
      t.phone,
      t.altPhone ?? '',
      t.nationalId ?? '',
      t.email ?? '',
      unit ?? '',
    ].join(' ').toLowerCase();
    return hay.contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final propertyId = widget.propertyId;
    final tenants = ref.watch(tenantsProvider(propertyId));
    final tenancies = ref.watch(activeTenanciesProvider(propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: widget.embedded ? null : AppBar(title: const Text('Tenants')),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'fab-tenants-$propertyId',
          onPressed: () =>
              context.push('/properties/$propertyId/tenants/register'),
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.onAccent,
          icon: const Icon(Icons.person_add_alt_1),
          label: const Text('Register tenant'),
        ),
        body: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(tenantsProvider(propertyId));
            ref.invalidate(activeTenanciesProvider(propertyId));
            await Future.wait([
              ref.read(tenantsProvider(propertyId).future),
              ref.read(activeTenanciesProvider(propertyId).future),
            ]);
          },
          child: tenants.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('$e', style: TextStyle(color: AppColors.danger)),
                ),
              ],
            ),
            data: (list) {
              final active = tenancies.asData?.value ?? [];
              final unitByTenant = {
                for (final t in active) t.tenantId: t.unitCode ?? t.unitId,
              };
              final q = _search.text.trim().toLowerCase();
              final filtered = list
                  .where((t) => _matches(t, unitByTenant[t.id], q))
                  .toList();

              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                itemCount: list.isEmpty
                    ? 2
                    : filtered.isEmpty
                        ? 2
                        : filtered.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TabSearchField(
                        controller: _search,
                        hintText: 'Search name, phone, ID…',
                        onChanged: (_) => setState(() {}),
                      ),
                    );
                  }
                  if (list.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 60),
                      child: Text(
                        'No tenants yet. Register a tenant and assign a vacant unit.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.muted),
                      ),
                    );
                  }
                  if (filtered.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: Text(
                        'No tenants match your search',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.muted),
                      ),
                    );
                  }
                  final t = filtered[i - 1];
                  final unit = unitByTenant[t.id];
                  return GlowCard(
                    onTap: () => context.push(
                      '/properties/$propertyId/tenants/${t.id}/detail',
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.fullName,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          t.phone,
                          style: TextStyle(color: AppColors.muted),
                        ),
                        if (t.email != null && t.email!.isNotEmpty)
                          Text(t.email!,
                              style: TextStyle(color: AppColors.muted)),
                        const SizedBox(height: 8),
                        StatusChip(
                          label: unit != null ? 'Unit $unit' : 'No active unit',
                          color: unit != null
                              ? AppColors.accentGreen
                              : AppColors.muted,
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
