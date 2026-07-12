import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/features/maintenance/data/maintenance_repository.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

class MaintenanceBoardScreen extends ConsumerStatefulWidget {
  const MaintenanceBoardScreen({
    super.key,
    required this.propertyId,
    this.embedded = false,
  });

  final String propertyId;
  final bool embedded;

  @override
  ConsumerState<MaintenanceBoardScreen> createState() =>
      _MaintenanceBoardScreenState();
}

class _MaintenanceBoardScreenState
    extends ConsumerState<MaintenanceBoardScreen> {
  TicketStatus? _filter;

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
    }
  }

  Future<void> _advance(MaintenanceTicket ticket) async {
    final next = switch (ticket.status) {
      TicketStatus.open => TicketStatus.assigned,
      TicketStatus.assigned => TicketStatus.inProgress,
      TicketStatus.inProgress => TicketStatus.done,
      TicketStatus.done => TicketStatus.verified,
      TicketStatus.verified => TicketStatus.verified,
    };
    try {
      await ref.read(maintenanceRepositoryProvider).updateStatus(ticket.id, next);
      ref.invalidate(ticketsProvider(widget.propertyId));
      ref.invalidate(unitsProvider(widget.propertyId));
      if (mounted) {
        showAppSnack(
          context,
          'Status → ${ticketStatusToDb(next).replaceAll('_', ' ')}',
        );
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tickets = ref.watch(ticketsProvider(widget.propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: widget.embedded ? null : AppBar(title: const Text('Maintenance')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => context.push(
            '/properties/${widget.propertyId}/maintenance/new',
          ),
          backgroundColor: AppColors.accent,
          foregroundColor: const Color(0xFF1A1200),
          icon: const Icon(Icons.add),
          label: const Text('Ticket'),
        ),
        body: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  FilterChip(
                    label: const Text('All'),
                    selected: _filter == null,
                    onSelected: (_) => setState(() => _filter = null),
                  ),
                  const SizedBox(width: 8),
                  ...TicketStatus.values.map(
                    (s) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(ticketStatusToDb(s).replaceAll('_', ' ')),
                        selected: _filter == s,
                        onSelected: (_) => setState(() => _filter = s),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(ticketsProvider(widget.propertyId));
                  await ref.read(ticketsProvider(widget.propertyId).future);
                },
                child: tickets.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => ListView(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text('$e'),
                      ),
                    ],
                  ),
                  data: (list) {
                    final filtered = _filter == null
                        ? list
                        : list.where((t) => t.status == _filter).toList();
                    if (filtered.isEmpty) {
                      return ListView(
                        children: const [
                          SizedBox(height: 80),
                          Center(
                            child: Text(
                              'No tickets',
                              style: TextStyle(color: AppColors.muted),
                            ),
                          ),
                        ],
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
                      itemCount: filtered.length,
                      itemBuilder: (context, i) {
                        final t = filtered[i];
                        return GlowCard(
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
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 17,
                                      ),
                                    ),
                                  ),
                                  StatusChip(
                                    label: ticketStatusToDb(t.status)
                                        .replaceAll('_', ' '),
                                    color: _colorFor(t.status),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${t.unitCode ?? t.unitId} · ${t.category} · ${t.severity.name}'
                                '${t.blocksOccupancy ? ' · blocks letting' : ''}',
                                style: const TextStyle(color: AppColors.muted),
                              ),
                              if (t.description != null &&
                                  t.description!.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(t.description!),
                              ],
                              if (t.status != TicketStatus.verified) ...[
                                const SizedBox(height: 8),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton(
                                    onPressed: () => _advance(t),
                                    child: const Text('Advance status'),
                                  ),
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
          ],
        ),
      ),
    );
  }
}
