import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/theme/theme_mode_provider.dart';
import 'package:property_manager/features/auth/data/auth_repository.dart';
import 'package:property_manager/features/properties/data/property_repository.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    final properties = ref.watch(propertiesProvider);

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Building Pulse'),
          actions: [
            IconButton(
              tooltip: ref.watch(themeModeProvider) == ThemeMode.light
                  ? 'Switch to dark'
                  : 'Switch to light',
              onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
              icon: Icon(
                ref.watch(themeModeProvider) == ThemeMode.light
                    ? Icons.dark_mode_outlined
                    : Icons.light_mode_outlined,
              ),
            ),
            IconButton(
              tooltip: 'Alerts',
              onPressed: () => context.push('/notifications'),
              icon: const Icon(Icons.notifications_outlined),
            ),
            IconButton(
              tooltip: 'Sign out',
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'fab-home-add-property',
          onPressed: () => context.push('/properties/new'),
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.onAccent,
          icon: const Icon(Icons.add),
          label: const Text('Add property'),
        ),
        body: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(propertiesProvider);
            await ref.read(propertiesProvider.future);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
            children: [
              profile.when(
                data: (p) => Text(
                  p == null ? 'Welcome' : 'Habari, ${p.fullName}',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.muted,
                      ),
                ),
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
              ),
              const SizedBox(height: 8),
              const SectionHeader(
                title: 'Your buildings',
                subtitle: 'Collection & occupancy at a glance',
              ),
              const SizedBox(height: 8),
              properties.when(
                data: (items) {
                  if (items.isEmpty) {
                    return Padding(
                      padding: EdgeInsets.only(top: 48),
                      child: Text(
                        'No properties yet.\nRegister a building and set unit-type rents.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.muted, height: 1.5),
                      ),
                    );
                  }
                  return Column(
                    children: items.map((p) {
                      return GlowCard(
                        onTap: () => context.push('/properties/${p.id}'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.name,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              [
                                if (p.town != null && p.town!.isNotEmpty)
                                  p.town,
                                if (p.county != null && p.county!.isNotEmpty)
                                  p.county,
                                '${p.floorsCount} floors',
                              ].whereType<String>().join(' · '),
                              style: TextStyle(color: AppColors.muted),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              children: [
                                StatusChip(label: 'Open building'),
                                StatusChip(
                                  label: 'Pulse',
                                  color: AppColors.accent,
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  );
                },
                loading: () => const Padding(
                  padding: EdgeInsets.only(top: 40),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Text(
                    'Could not load properties.\n$e\n\nSet NEON_AUTH_URL and NEON_DATA_API_URL in .env, then apply neon/migrations.',
                    style: const TextStyle(color: AppColors.danger, height: 1.4),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
