import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/maintenance/data/maintenance_repository.dart';
import 'package:property_manager/features/properties/data/property_repository.dart';
import 'package:property_manager/features/rent/data/rent_repository.dart';
import 'package:property_manager/features/reports/data/report_export.dart';
import 'package:property_manager/features/tenants/data/tenant_repository.dart';
import 'package:property_manager/features/units/data/unit_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

enum _ReportSection { units, tenants, tickets, invoices }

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
  _ReportSection _section = _ReportSection.units;
  bool _exporting = false;

  Future<void> _export(ReportExportPayload payload, {required bool pdf}) async {
    setState(() => _exporting = true);
    try {
      if (pdf) {
        await ReportExporter.sharePdf(payload);
      } else {
        await ReportExporter.shareCsv(payload);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _showExportSheet(ReportExportPayload payload) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Export report',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('Full property snapshot (CSV or PDF)'),
            ),
            ListTile(
              leading: const Icon(Icons.table_chart_outlined),
              title: const Text('Export CSV'),
              onTap: () {
                Navigator.pop(ctx);
                _export(payload, pdf: false);
              },
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: const Text('Export PDF'),
              onTap: () {
                Navigator.pop(ctx);
                _export(payload, pdf: true);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final units = ref.watch(unitsProvider(widget.propertyId));
    final tenants = ref.watch(tenantsProvider(widget.propertyId));
    final tickets = ref.watch(ticketsProvider(widget.propertyId));
    final invoices = ref.watch(invoicesProvider(widget.propertyId));
    final tenancies = ref.watch(activeTenanciesProvider(widget.propertyId));
    final property = ref.watch(propertyProvider(widget.propertyId));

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

    final revenue = ref.watch(propertyRevenueProvider(widget.propertyId));
    final revenueValue = revenue.asData?.value ??
        const RevenueSummary(billedKes: 0, collectedKes: 0, invoiceCount: 0);
    final exportPayload = ReportExportPayload(
      propertyName: property.asData?.value.name ?? 'Property',
      units: unitList,
      tenants: tenantList,
      tickets: ticketList,
      invoices: invoiceList,
      revenue: revenueValue,
      occupancyPct: pct,
      openTickets: openTickets,
      overdueInvoices: overdue,
    );

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: widget.embedded
            ? null
            : AppBar(
                title: const Text('Reports'),
                actions: [
                  IconButton(
                    tooltip: 'Export',
                    onPressed: _exporting
                        ? null
                        : () => _showExportSheet(exportPayload),
                    icon: _exporting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.ios_share),
                  ),
                ],
              ),
        floatingActionButton: widget.embedded
            ? FloatingActionButton.extended(
                heroTag: 'fab-reports-export-${widget.propertyId}',
                onPressed:
                    _exporting ? null : () => _showExportSheet(exportPayload),
                backgroundColor: AppColors.accent,
                foregroundColor: const Color(0xFF1A1200),
                icon: const Icon(Icons.ios_share),
                label: Text(_exporting ? '…' : 'Export'),
              )
            : null,
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Column(
                children: [
                  GlowCard(
                    glowColor: AppColors.accent,
                    margin: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.account_balance_wallet_outlined,
                                color: AppColors.accent, size: 20),
                            const SizedBox(width: 8),
                            const Text('Total revenue',
                                style: TextStyle(fontWeight: FontWeight.w800)),
                            const Spacer(),
                            revenue.maybeWhen(
                              orElse: () => const SizedBox.shrink(),
                              data: (r) => Text(
                                formatKes(r.collectedKes),
                                style: TextStyle(
                                  color: AppColors.accentGreen,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                          ],
                        ),
                        revenue.maybeWhen(
                          orElse: () => const SizedBox.shrink(),
                          data: (r) => Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'Billed ${formatKes(r.billedKes)} · Outstanding ${formatKes(r.outstandingKes)}',
                              style: TextStyle(
                                  color: AppColors.muted, fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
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
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<_ReportSection>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: _ReportSection.units,
                          label: Text('Units'),
                        ),
                        ButtonSegment(
                          value: _ReportSection.tenants,
                          label: Text('Tenants'),
                        ),
                        ButtonSegment(
                          value: _ReportSection.tickets,
                          label: Text('Tickets'),
                        ),
                        ButtonSegment(
                          value: _ReportSection.invoices,
                          label: Text('Invoices'),
                        ),
                      ],
                      selected: {_section},
                      onSelectionChanged: (s) =>
                          setState(() => _section = s.first),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    decoration: InputDecoration(
                      labelText: 'Search ${_section.name}',
                      prefixIcon: const Icon(Icons.search),
                    ),
                    onChanged: (v) =>
                        setState(() => _query = v.trim().toLowerCase()),
                  ),
                  const SizedBox(height: 10),
                  _sectionFilters(unitList),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(child: _sectionList(
              unitList,
              tenantList,
              ticketList,
              invoiceList,
              tenancyList,
            )),
          ],
        ),
      ),
    );
  }

  Widget _sectionFilters(List<Unit> unitList) {
    final chips = <Widget>[];
    switch (_section) {
      case _ReportSection.units:
        chips.add(FilterChip(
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
        ));
        chips.add(FilterChip(
          label: Text(_floor == null ? 'Floor' : 'Floor $_floor'),
          selected: _floor != null,
          onSelected: (_) async {
            final floors = unitList.map((u) => u.floor).toSet().toList()
              ..sort();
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
        ));
      case _ReportSection.tickets:
        chips.add(FilterChip(
          label: Text(_severity == null ? 'Severity' : _severity!.name),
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
        ));
      case _ReportSection.invoices:
        chips.add(FilterChip(
          label: Text(
            _invoiceStatus == null ? 'Invoice status' : _invoiceStatus!.name,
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
        ));
      case _ReportSection.tenants:
        break;
    }
    chips.add(ActionChip(
      label: const Text('Clear'),
      onPressed: () => setState(() {
        _query = '';
        _unitStatus = null;
        _floor = null;
        _severity = null;
        _invoiceStatus = null;
      }),
    ));
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(spacing: 8, runSpacing: 8, children: chips),
    );
  }

  Widget _sectionList(
    List<Unit> unitList,
    List<Tenant> tenantList,
    List<MaintenanceTicket> ticketList,
    List<RentInvoice> invoiceList,
    List<Tenancy> tenancyList,
  ) {
    const padding = EdgeInsets.fromLTRB(20, 4, 20, 100);
    switch (_section) {
      case _ReportSection.units:
        final items = _filteredUnits(unitList);
        return _listOrEmpty(
          items.length,
          padding,
          (i) {
            final u = items[i];
            return GlowCard(
              child: Text(
                '${u.code} · Floor ${u.floor} · ${unitStatusToDb(u.status)} · ${u.activeTenantName ?? 'vacant'} · ${formatKes(u.rentKes)}',
              ),
            );
          },
        );
      case _ReportSection.tenants:
        final rows = _tenantRows(tenantList, tenancyList);
        return _listOrEmpty(
          rows.length,
          padding,
          (i) => GlowCard(glowColor: AppColors.accent, child: Text(rows[i])),
        );
      case _ReportSection.tickets:
        final items = _filteredTickets(ticketList);
        return _listOrEmpty(
          items.length,
          padding,
          (i) {
            final t = items[i];
            return GlowCard(
              glowColor: AppColors.danger,
              child: Text(
                '${t.locationLabel} · ${t.title} · ${t.severity.name} · ${ticketStatusToDb(t.status)}',
              ),
            );
          },
        );
      case _ReportSection.invoices:
        final items = _filteredInvoices(invoiceList);
        return _listOrEmpty(
          items.length,
          padding,
          (i) {
            final inv = items[i];
            return GlowCard(
              child: Text(
                '${inv.unitCode ?? ''} · ${inv.tenantName ?? ''} · '
                '${monthLabel(inv.periodYear, inv.periodMonth)} · '
                '${formatKes(inv.amountPaidKes)}/${formatKes(inv.amountKes)} · ${inv.status.name}',
              ),
            );
          },
        );
    }
  }

  Widget _listOrEmpty(
    int count,
    EdgeInsets padding,
    Widget Function(int) builder,
  ) {
    if (count == 0) {
      return ListView(
        padding: padding,
        children: [
          SizedBox(height: 60),
          Center(
            child: Text('Nothing matches these filters',
                style: TextStyle(color: AppColors.muted)),
          ),
        ],
      );
    }
    return ListView.builder(
      padding: padding,
      itemCount: count,
      itemBuilder: (context, i) => builder(i),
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
            style: TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
