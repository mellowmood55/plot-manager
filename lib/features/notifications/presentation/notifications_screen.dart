import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/supabase/supabase_init.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/features/tenants/data/tenant_onboarding_repository.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

final notificationsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return NotificationRepository(ref.watch(supabaseClientProvider)).listMine();
});

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(notificationsProvider);

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Alerts')),
        body: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(notificationsProvider);
            await ref.read(notificationsProvider.future);
          },
          child: notes.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    '$e\n\nRun migration 003 if notifications table is missing.',
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ),
              ],
            ),
            data: (list) {
              if (list.isEmpty) {
                return ListView(
                  children: const [
                    SizedBox(height: 80),
                    Center(
                      child: Text(
                        'No alerts yet',
                        style: TextStyle(color: AppColors.muted),
                      ),
                    ),
                  ],
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final n = list[i];
                  final unread = n['read_at'] == null;
                  return GlowCard(
                    glowColor: unread ? AppColors.accent : AppColors.muted,
                    onTap: () async {
                      if (unread) {
                        await NotificationRepository(
                          ref.read(supabaseClientProvider),
                        ).markRead(n['id'] as String);
                        ref.invalidate(notificationsProvider);
                      }
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                n['title'] as String? ?? 'Alert',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (unread)
                              const StatusChip(
                                label: 'new',
                                color: AppColors.accent,
                              ),
                          ],
                        ),
                        if (n['body'] != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            n['body'] as String,
                            style: const TextStyle(color: AppColors.muted),
                          ),
                        ],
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
