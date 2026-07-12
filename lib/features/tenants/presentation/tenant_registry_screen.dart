import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/features/tenants/data/tenant_repository.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

class TenantRegistryScreen extends ConsumerWidget {
  const TenantRegistryScreen({
    super.key,
    required this.propertyId,
    this.embedded = false,
  });

  final String propertyId;
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tenants = ref.watch(tenantsProvider(propertyId));
    final tenancies = ref.watch(activeTenanciesProvider(propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: embedded ? null : AppBar(title: const Text('Tenants')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () =>
              context.push('/properties/$propertyId/tenants/register'),
          backgroundColor: AppColors.accent,
          foregroundColor: const Color(0xFF1A1200),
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
                  child: Text('$e', style: const TextStyle(color: AppColors.danger)),
                ),
              ],
            ),
            data: (list) {
              final active = tenancies.asData?.value ?? [];
              final unitByTenant = {
                for (final t in active) t.tenantId: t.unitCode ?? t.unitId,
              };
              if (list.isEmpty) {
                return ListView(
                  padding: const EdgeInsets.all(24),
                  children: const [
                    SizedBox(height: 80),
                    Text(
                      'No tenants yet. Register a tenant and assign a vacant unit.',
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
                  final t = list[i];
                  final unit = unitByTenant[t.id];
                  return GlowCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.fullName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          t.phone,
                          style: const TextStyle(color: AppColors.muted),
                        ),
                        if (t.email != null && t.email!.isNotEmpty)
                          Text(t.email!, style: const TextStyle(color: AppColors.muted)),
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
