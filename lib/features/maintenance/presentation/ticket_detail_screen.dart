import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/maintenance/data/maintenance_repository.dart';
import 'package:property_manager/features/maintenance/presentation/maintenance_action_dialogs.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

class TicketDetailScreen extends ConsumerWidget {
  const TicketDetailScreen({
    super.key,
    required this.propertyId,
    required this.ticketId,
  });

  final String propertyId;
  final String ticketId;

  Color _colorFor(TicketStatus s) {
    switch (s) {
      case TicketStatus.open:
        return AppColors.danger;
      case TicketStatus.assigned:
      case TicketStatus.inProgress:
        return AppColors.accent;
      case TicketStatus.done:
      case TicketStatus.verified:
        return AppColors.accentGreen;
      case TicketStatus.cancelled:
        return AppColors.muted;
    }
  }

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(ticketDetailProvider(ticketId));
    ref.invalidate(ticketHistoryProvider(ticketId));
    ref.invalidate(ticketsProvider(propertyId));
    ref.invalidate(unitsProvider(propertyId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(ticketDetailProvider(ticketId));
    final historyAsync = ref.watch(ticketHistoryProvider(ticketId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Ticket detail')),
        body: RefreshIndicator(
          onRefresh: () async {
            await _refresh(ref);
            await ref.read(ticketDetailProvider(ticketId).future);
          },
          child: detailAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('$e', style: TextStyle(color: AppColors.danger)),
                ),
              ],
            ),
            data: (d) => _body(context, ref, d, historyAsync),
          ),
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    TicketDetail d,
    AsyncValue<List<TicketStatusHistoryEntry>> historyAsync,
  ) {
    final t = d.ticket;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      children: [
        GlowCard(
          glowColor: _colorFor(t.status),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      t.title,
                      style: TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 22),
                    ),
                  ),
                  StatusChip(
                    label: ticketStatusToDb(t.status).replaceAll('_', ' '),
                    color: _colorFor(t.status),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _kv('Scope', t.isCommon ? 'Common area' : 'Unit'),
              _kv('Location', t.locationLabel),
              _kv('Reported by', d.reporterName ?? '—'),
              if (d.unitTenantName != null)
                _kv('Current tenant', d.unitTenantName!),
              _kv('Category', t.category),
              _kv('Severity', t.severity.name),
              _kv('Blocks letting', t.blocksOccupancy ? 'Yes' : 'No'),
              if (t.contractorName != null)
                _kv(
                  'Contractor',
                  '${t.contractorName}'
                  '${t.contractorPhone != null ? ' · ${t.contractorPhone}' : ''}',
                ),
              if (t.scheduledAt != null)
                _kv(
                  'Scheduled',
                  t.scheduledAt!.toLocal().toString().substring(0, 16),
                ),
              if (t.startedAt != null)
                _kv(
                  'Started',
                  t.startedAt!.toLocal().toString().substring(0, 16),
                ),
              if (t.costEstimateKes != null)
                _kv('Estimate', formatKes(t.costEstimateKes!)),
              if (t.costActualKes != null)
                _kv('Actual cost', formatKes(t.costActualKes!)),
              if (t.rating != null) _kv('Rating', '${t.rating}/5'),
              if (t.createdAt != null)
                _kv(
                    'Raised', t.createdAt!.toIso8601String().split('T').first),
            ],
          ),
        ),
        const SectionHeader(title: 'Issue'),
        GlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                (t.description ?? '').isEmpty
                    ? 'No description provided.'
                    : t.description!,
                style: TextStyle(
                  color: (t.description ?? '').isEmpty
                      ? AppColors.muted
                      : AppColors.text,
                ),
              ),
              if ((t.completionNotes ?? '').isNotEmpty) ...[
                const SizedBox(height: 10),
                _kv('Completion notes', t.completionNotes!),
              ],
              if ((t.verificationFeedback ?? '').isNotEmpty) ...[
                const SizedBox(height: 4),
                _kv('Feedback', t.verificationFeedback!),
              ],
            ],
          ),
        ),
        const SectionHeader(title: 'Report photos'),
        _photoStrip(d.photoUrls, empty: 'No report photos.'),
        if (d.completionPhotoUrls.isNotEmpty) ...[
          const SectionHeader(title: 'Completion proof'),
          _photoStrip(d.completionPhotoUrls, empty: ''),
        ],
        const SizedBox(height: 16),
        _MaintenanceActionPanel(
          ticket: t,
          propertyId: propertyId,
          onChanged: () => _refresh(ref),
        ),
        const SectionHeader(title: 'Status history'),
        historyAsync.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text('$e', style: TextStyle(color: AppColors.danger)),
          data: (entries) {
            if (entries.isEmpty) {
              return Text(
                'No status changes logged yet.',
                style: TextStyle(color: AppColors.muted),
              );
            }
            return Column(
              children: entries
                  .map(
                    (e) => GlowCard(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [
                              if (e.previousStatus != null)
                                ticketStatusToDb(e.previousStatus!)
                                    .replaceAll('_', ' '),
                              ticketStatusToDb(e.newStatus)
                                  .replaceAll('_', ' '),
                            ].join(' → '),
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${e.changedByName ?? 'System'} · '
                            '${e.createdAt.toLocal().toString().substring(0, 16)}',
                            style: TextStyle(
                                color: AppColors.muted, fontSize: 12),
                          ),
                          if ((e.notes ?? '').isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(e.notes!),
                          ],
                        ],
                      ),
                    ),
                  )
                  .toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _photoStrip(List<String> urls, {required String empty}) {
    if (urls.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(empty, style: TextStyle(color: AppColors.muted)),
      );
    }
    return SizedBox(
      height: 160,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: urls.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) => ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: urls[i].startsWith('data:')
              ? Image.memory(
                  base64Decode(urls[i].split(',').last),
                  width: 200,
                  height: 160,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 200,
                    height: 160,
                    color: AppColors.surfaceHigh,
                    child: Icon(Icons.broken_image_outlined,
                        color: AppColors.muted),
                  ),
                )
              : Image.network(
                  urls[i],
                  width: 200,
                  height: 160,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 200,
                    height: 160,
                    color: AppColors.surfaceHigh,
                    child: Icon(Icons.broken_image_outlined,
                        color: AppColors.muted),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(k, style: TextStyle(color: AppColors.muted)),
          ),
          Expanded(
            child: Text(v, style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _MaintenanceActionPanel extends ConsumerWidget {
  const _MaintenanceActionPanel({
    required this.ticket,
    required this.propertyId,
    required this.onChanged,
  });

  final MaintenanceTicket ticket;
  final String propertyId;
  final VoidCallback onChanged;

  Future<void> _after(BuildContext context, bool ok, String msg) async {
    if (!context.mounted) return;
    if (ok) {
      onChanged();
      showAppSnack(context, msg);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ticket;
    switch (t.status) {
      case TicketStatus.open:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton.icon(
              onPressed: () async {
                final ok = await showAssignContractorDialog(
                  context: context,
                  ref: ref,
                  ticket: t,
                );
                if (!context.mounted) return;
                await _after(context, ok, 'Contractor assigned');
              },
              icon: const Icon(Icons.engineering_outlined),
              label: const Text('Assign Contractor'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await showCancelTicketDialog(
                  context: context,
                  ref: ref,
                  ticketId: t.id,
                );
                if (!context.mounted) return;
                await _after(context, ok, 'Ticket cancelled');
              },
              icon: const Icon(Icons.cancel_outlined),
              label: const Text('Cancel Ticket'),
            ),
          ],
        );
      case TicketStatus.assigned:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton.icon(
              onPressed: () async {
                final ok = await showStartWorkDialog(
                  context: context,
                  ref: ref,
                  ticketId: t.id,
                );
                if (!context.mounted) return;
                await _after(context, ok, 'Work started');
              },
              icon: const Icon(Icons.play_arrow_outlined),
              label: const Text('Mark Work as Started'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await showAssignContractorDialog(
                  context: context,
                  ref: ref,
                  ticket: t,
                  reassign: true,
                );
                if (!context.mounted) return;
                await _after(context, ok, 'Contractor reassigned');
              },
              icon: const Icon(Icons.swap_horiz),
              label: const Text('Reassign Contractor'),
            ),
          ],
        );
      case TicketStatus.inProgress:
        return ElevatedButton.icon(
          onPressed: () async {
            final ok = await showCompleteWorkDialog(
              context: context,
              ref: ref,
              ticket: t,
            );
            if (!context.mounted) return;
            await _after(context, ok, 'Work logged as done');
          },
          icon: const Icon(Icons.task_alt),
          label: const Text('Log Completed Work'),
        );
      case TicketStatus.done:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton.icon(
              onPressed: () async {
                final ok = await showVerifyTicketDialog(
                  context: context,
                  ref: ref,
                  ticketId: t.id,
                );
                if (!context.mounted) return;
                await _after(context, ok, 'Ticket verified and closed');
              },
              icon: const Icon(Icons.verified_outlined),
              label: const Text('Verify & Close Ticket'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await showRejectWorkDialog(
                  context: context,
                  ref: ref,
                  ticketId: t.id,
                );
                if (!context.mounted) return;
                await _after(context, ok, 'Sent back for fixes');
              },
              icon: const Icon(Icons.replay),
              label: const Text('Reject Work / Request Fix'),
            ),
          ],
        );
      case TicketStatus.verified:
      case TicketStatus.cancelled:
        return Text(
          t.status == TicketStatus.verified
              ? 'This ticket is closed and verified.'
              : 'This ticket was cancelled.',
          style: TextStyle(color: AppColors.muted),
        );
    }
  }
}
