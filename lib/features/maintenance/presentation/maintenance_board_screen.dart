import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/features/maintenance/data/maintenance_repository.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';

class MaintenanceBoardScreen extends ConsumerStatefulWidget {
  const MaintenanceBoardScreen({super.key, required this.propertyId});

  final String propertyId;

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
        showAppSnack(context, 'Status → ${ticketStatusToDb(next).replaceAll('_', ' ')}');
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    }
  }

  Future<void> _showCreateSheet(List<Unit> units) async {
    Unit? unit = units.isNotEmpty ? units.first : null;
    final title = TextEditingController();
    String category = 'plumbing';
    var blocks = false;

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: StatefulBuilder(
            builder: (context, setModal) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'New damage ticket',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<Unit>(
                    // ignore: deprecated_member_use
                    value: unit,
                    decoration: const InputDecoration(labelText: 'Unit'),
                    items: units
                        .map(
                          (u) => DropdownMenuItem(
                            value: u,
                            child: Text(u.code),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setModal(() => unit = v),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    // ignore: deprecated_member_use
                    value: category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: const [
                      'window',
                      'plumbing',
                      'electrical',
                      'door',
                      'paint',
                      'other',
                    ]
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) => setModal(() => category = v ?? category),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: title,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Blocks occupancy'),
                    value: blocks,
                    onChanged: (v) => setModal(() => blocks = v),
                  ),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Create'),
                  ),
                ],
              );
            },
          ),
        );
      },
    );

    if (created == true && unit != null && title.text.trim().isNotEmpty) {
      try {
        await ref.read(maintenanceRepositoryProvider).createTicket(
              propertyId: widget.propertyId,
              unitId: unit!.id,
              category: category,
              title: title.text,
              blocksOccupancy: blocks,
            );
        ref.invalidate(ticketsProvider(widget.propertyId));
        if (mounted) showAppSnack(context, 'Ticket created');
      } catch (e) {
        if (mounted) showAppSnack(context, e.toString(), error: true);
      }
    }
    title.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tickets = ref.watch(ticketsProvider(widget.propertyId));
    final units = ref.watch(unitsProvider(widget.propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Maintenance')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () {
            final list = units.asData?.value ?? [];
            if (list.isEmpty) {
              showAppSnack(context, 'Add units first', error: true);
              return;
            }
            _showCreateSheet(list);
          },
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
                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (context, i) {
                        final t = filtered[i];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            t.title,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text(
                            '${t.unitCode ?? t.unitId} · ${t.category}'
                            '${t.blocksOccupancy ? ' · blocks letting' : ''}',
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              StatusChip(
                                label: ticketStatusToDb(t.status)
                                    .replaceAll('_', ' '),
                                color: _colorFor(t.status),
                              ),
                              if (t.status != TicketStatus.verified)
                                TextButton(
                                  onPressed: () => _advance(t),
                                  child: const Text('Advance'),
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
          ],
        ),
      ),
    );
  }
}
