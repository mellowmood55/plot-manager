import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/features/maintenance/data/maintenance_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';
import 'package:property_manager/shared/widgets/tab_search_field.dart';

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
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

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

  @override
  Widget build(BuildContext context) {
    final tickets = ref.watch(ticketsProvider(widget.propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: widget.embedded ? null : AppBar(title: const Text('Maintenance')),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'fab-maintenance-${widget.propertyId}',
          onPressed: () => context.push(
            '/properties/${widget.propertyId}/maintenance/new',
          ),
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.onAccent,
          icon: const Icon(Icons.add),
          label: const Text('Ticket'),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TabSearchField(
                controller: _search,
                hintText: 'Search tickets…',
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 8),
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
                    final q = _search.text.trim().toLowerCase();
                    var filtered = _filter == null
                        ? list
                        : list.where((t) => t.status == _filter).toList();
                    if (q.isNotEmpty) {
                      filtered = filtered.where((t) {
                        final hay = [
                          t.title,
                          t.category,
                          t.locationLabel,
                          t.severity.name,
                          ticketStatusToDb(t.status),
                          t.description ?? '',
                        ].join(' ').toLowerCase();
                        return hay.contains(q);
                      }).toList();
                    }
                    if (filtered.isEmpty) {
                      return ListView(
                        children: [
                          SizedBox(height: 80),
                          Center(
                            child: Text(
                              list.isEmpty
                                  ? 'No tickets'
                                  : 'No tickets match your search',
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
                          onTap: () => context.push(
                            '/properties/${widget.propertyId}/maintenance/${t.id}/detail',
                          ),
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
                                '${t.locationLabel} · ${t.category} · ${t.severity.name}'
                                '${t.blocksOccupancy ? ' · blocks letting' : ''}'
                                '${t.contractorName != null ? ' · ${t.contractorName}' : ''}',
                                style: TextStyle(color: AppColors.muted),
                              ),
                              if (t.description != null &&
                                  t.description!.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(t.description!),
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
