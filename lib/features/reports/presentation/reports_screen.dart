import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/maintenance/data/maintenance_repository.dart';
import 'package:property_manager/features/rent/data/rent_repository.dart';
import 'package:property_manager/features/tenants/data/tenant_repository.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({
    super.key,
    required this.propertyId,
    this.embedded = false,
  });

  final String propertyId;
  final bool embedded;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String _query = '';
  UnitStatus? _unitStatus;
  int? _floor;
  TicketSeverity? _severity;
  InvoiceStatus? _invoiceStatus;

  @override
  Widget build(BuildContext context) {
    final units = ref.watch(unitsProvider(widget.propertyId));
    final tenants = ref.watch(tenantsProvider(widget.propertyId));
    final tickets = ref.watch(ticketsProvider(widget.propertyId));
    final invoices = ref.watch(invoicesProvider(widget.propertyId));
    final tenancies = ref.watch(activeTenanciesProvider(widget.propertyId));

    final unitList = units.asData?.value ?? <Unit>[];
    final tenantList = tenants.asData?.value ?? <Tenant>[];
    final ticketList = tickets.asData?.value ?? <MaintenanceTicket>[];
    final invoiceList = invoices.asData?.value ?? <RentInvoice>[];
    final tenancyList = tenancies.asData?.value ?? <Tenancy>[];

    final occupied =
        unitList.where((u) => u.status == UnitStatus.occupied).length;
    final pct =
        unitList.isEmpty ? 0 : ((occupied / unitList.length) * 100).round();
    final openTickets = ticketList
        .where((t) =>
            t.status != TicketStatus.done && t.status != TicketStatus.verified)
        .length;
    final overdue = invoiceList
        .where((i) =>
            i.status == InvoiceStatus.overdue ||
            (i.status == InvoiceStatus.pending &&
                i.dueDate.isBefore(DateTime.now())))
        .length;

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: widget.embedded ? null : AppBar(title: const Text('Reports')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
          children: [
            TextField(
              decoration: const InputDecoration(
                labelText: 'Search tenants, units, tickets',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: Text(
                    _unitStatus == null
                        ? 'Unit status'
                        : unitStatusToDb(_unitStatus!).replaceAll('_', ' '),
                  ),
                  selected: _unitStatus != null,
                  onSelected: (_) async {
                    final next = await _pickEnum<UnitStatus>(
                      context,
                      'Unit status',
                      UnitStatus.values,
                      (s) => unitStatusToDb(s).replaceAll('_', ' '),
                    );
                    setState(() => _unitStatus = next);
                  },
                ),
                FilterChip(
                  label: Text(_floor == null ? 'Floor' : 'Floor $_floor'),
                  selected: _floor != null,
                  onSelected: (_) async {
                    final floors =
                        unitList.map((u) => u.floor).toSet().toList()..sort();
                    if (floors.isEmpty) return;
                    final picked = await showDialog<int>(
                      context: context,
                      builder: (context) => SimpleDialog(
                        title: const Text('Floor'),
                        children: [
                          SimpleDialogOption(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Any'),
                          ),
                          ...floors.map(
                            (f) => SimpleDialogOption(
                              onPressed: () => Navigator.pop(context, f),
                              child: Text('Floor $f'),
                            ),
                          ),
                        ],
                      ),
                    );
                    setState(() => _floor = picked);
                  },
                ),
                FilterChip(
                  label: Text(
                    _severity == null ? 'Ticket severity' : _severity!.name,
                  ),
                  selected: _severity != null,
                  onSelected: (_) async {
                    final next = await _pickEnum<TicketSeverity>(
                      context,
                      'Severity',
                      TicketSeverity.values,
                      (s) => s.name,
                    );
                    setState(() => _severity = next);
                  },
                ),
                FilterChip(
                  label: Text(
                    _invoiceStatus == null
                        ? 'Invoice status'
                        : _invoiceStatus!.name,
                  ),
                  selected: _invoiceStatus != null,
                  onSelected: (_) async {
                    final next = await _pickEnum<InvoiceStatus>(
                      context,
                      'Invoice',
                      InvoiceStatus.values,
                      (s) => s.name,
                    );
                    setState(() => _invoiceStatus = next);
                  },
                ),
                ActionChip(
                  label: const Text('Clear filters'),
                  onPressed: () => setState(() {
                    _query = '';
                    _unitStatus = null;
                    _floor = null;
                    _severity = null;
                    _invoiceStatus = null;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _StatGlow(
                    label: 'Occupancy',
                    value: '$pct%',
                    color: AppColors.accentGreen,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatGlow(
                    label: 'Open tickets',
                    value: '$openTickets',
                    color: AppColors.danger,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatGlow(
                    label: 'Overdue',
                    value: '$overdue',
                    color: AppColors.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const SectionHeader(title: 'Units'),
            ..._filteredUnits(unitList).map(
              (u) => GlowCard(
                child: Text(
                  '${u.code} · Floor ${u.floor} · ${unitStatusToDb(u.status)} · ${u.activeTenantName ?? 'vacant'} · ${formatKes(u.rentKes)}',
                ),
              ),
            ),
            const SectionHeader(title: 'Tenants ↔ units'),
            ..._tenantRows(tenantList, tenancyList).map(
              (row) => GlowCard(
                glowColor: AppColors.accent,
                child: Text(row),
              ),
            ),
            const SectionHeader(title: 'Tickets'),
            ..._filteredTickets(ticketList).map(
              (t) => GlowCard(
                glowColor: AppColors.danger,
                child: Text(
                  '${t.unitCode ?? t.unitId} · ${t.title} · ${t.severity.name} · ${ticketStatusToDb(t.status)}',
                ),
              ),
            ),
            const SectionHeader(title: 'Rent invoices'),
            ..._filteredInvoices(invoiceList).map(
              (i) => GlowCard(
                child: Text(
                  '${i.unitCode ?? ''} · ${i.tenantName ?? ''} · '
                  '${monthLabel(i.periodYear, i.periodMonth)} · '
                  '${formatKes(i.amountPaidKes)}/${formatKes(i.amountKes)} · ${i.status.name}',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Unit> _filteredUnits(List<Unit> units) {
    return units.where((u) {
      if (_unitStatus != null && u.status != _unitStatus) return false;
      if (_floor != null && u.floor != _floor) return false;
      if (_query.isEmpty) return true;
      final hay =
          '${u.code} ${u.activeTenantName ?? ''} ${u.unitType?.name ?? ''}'
              .toLowerCase();
      return hay.contains(_query);
    }).toList();
  }

  List<String> _tenantRows(List<Tenant> tenants, List<Tenancy> tenancies) {
    final unitByTenant = {
      for (final t in tenancies) t.tenantId: t.unitCode ?? t.unitId,
    };
    return tenants
        .where((t) {
          if (_query.isEmpty) return true;
          final hay = '${t.fullName} ${t.phone} ${t.email ?? ''}'.toLowerCase();
          return hay.contains(_query);
        })
        .map((t) {
          final unit = unitByTenant[t.id];
          return '${t.fullName} · ${t.phone}'
              '${unit != null ? ' → unit $unit' : ' → unassigned'}';
        })
        .toList();
  }

  List<MaintenanceTicket> _filteredTickets(List<MaintenanceTicket> tickets) {
    return tickets.where((t) {
      if (_severity != null && t.severity != _severity) return false;
      if (_query.isEmpty) return true;
      final hay = '${t.title} ${t.category} ${t.unitCode ?? ''}'.toLowerCase();
      return hay.contains(_query);
    }).toList();
  }

  List<RentInvoice> _filteredInvoices(List<RentInvoice> invoices) {
    return invoices.where((i) {
      if (_invoiceStatus != null && i.status != _invoiceStatus) return false;
      if (_query.isEmpty) return true;
      final hay =
          '${i.tenantName ?? ''} ${i.unitCode ?? ''} ${i.status.name}'.toLowerCase();
      return hay.contains(_query);
    }).toList();
  }

  Future<T?> _pickEnum<T>(
    BuildContext context,
    String title,
    List<T> values,
    String Function(T) label,
  ) {
    return showDialog<T>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context),
            child: const Text('Any'),
          ),
          ...values.map(
            (v) => SimpleDialogOption(
              onPressed: () => Navigator.pop(context, v),
              child: Text(label(v)),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatGlow extends StatelessWidget {
  const _StatGlow({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return GlowCard(
      glowColor: color,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 22,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
