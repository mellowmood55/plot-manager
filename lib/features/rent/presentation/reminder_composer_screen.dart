import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:property_manager/core/theme/app_theme.dart';
import 'package:property_manager/core/utils/formatters.dart';
import 'package:property_manager/features/rent/data/rent_repository.dart';
import 'package:property_manager/features/tenants/data/tenant_repository.dart';
import 'package:property_manager/shared/models/enums.dart';
import 'package:property_manager/shared/models/models.dart';
import 'package:property_manager/shared/widgets/app_widgets.dart';
import 'package:property_manager/shared/widgets/glow_card.dart';

enum _RecipientMode { all, allExcept, selected }

class ReminderComposerScreen extends ConsumerStatefulWidget {
  const ReminderComposerScreen({super.key, required this.propertyId});

  final String propertyId;

  @override
  ConsumerState<ReminderComposerScreen> createState() =>
      _ReminderComposerScreenState();
}

class _ReminderComposerScreenState
    extends ConsumerState<ReminderComposerScreen> {
  final _title = TextEditingController(text: 'Rent reminder');
  final _body = TextEditingController(
    text:
        'Habari {name}. Rent for unit {unit} — amount {amount}, balance {balance}. Please pay by {due_date} and submit your M-Pesa message.',
  );
  DateTime _dueDate = DateTime.now().add(const Duration(days: 3));
  _RecipientMode _mode = _RecipientMode.all;
  final Set<String> _pickedTenantIds = {};
  bool _sending = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  List<_RecipientRow> _buildRecipients(
    List<Tenancy> tenancies,
    List<RentInvoice> invoices,
  ) {
    final now = DateTime.now();
    final byTenancy = <String, RentInvoice>{};
    for (final inv in invoices) {
      if (inv.periodYear == now.year && inv.periodMonth == now.month) {
        byTenancy[inv.tenancyId] = inv;
      }
    }

    final rows = <_RecipientRow>[];
    for (final ty in tenancies) {
      final tenant = ty.tenant;
      final userId = tenant?.userId;
      if (tenant == null || userId == null) continue;
      final inv = byTenancy[ty.id];
      final paid = inv?.status == InvoiceStatus.paid || (inv?.isSettled ?? false);
      rows.add(
        _RecipientRow(
          tenantId: tenant.id,
          userId: userId,
          name: tenant.fullName,
          unitCode: ty.unitCode ?? '—',
          amountKes: inv?.amountKes ?? ty.rentKesSnapshot,
          balanceKes: inv?.balanceKes ?? ty.rentKesSnapshot,
          fullyPaid: paid,
        ),
      );
    }
    rows.sort((a, b) => a.name.compareTo(b.name));
    return rows;
  }

  Set<String> _selectedUserIds(List<_RecipientRow> rows) {
    switch (_mode) {
      case _RecipientMode.all:
        return rows
            .where((r) => !r.fullyPaid)
            .map((r) => r.userId)
            .toSet();
      case _RecipientMode.allExcept:
        return rows
            .where((r) => !r.fullyPaid && !_pickedTenantIds.contains(r.tenantId))
            .map((r) => r.userId)
            .toSet();
      case _RecipientMode.selected:
        return rows
            .where((r) =>
                !r.fullyPaid && _pickedTenantIds.contains(r.tenantId))
            .map((r) => r.userId)
            .toSet();
    }
  }

  String _fillTemplate(String template, _RecipientRow r) {
    final due = _dueDate.toIso8601String().split('T').first;
    return template
        .replaceAll('{name}', r.name)
        .replaceAll('{unit}', r.unitCode)
        .replaceAll('{amount}', formatKes(r.amountKes))
        .replaceAll('{balance}', formatKes(r.balanceKes))
        .replaceAll('{due_date}', due);
  }

  Future<void> _sendSmartDefaults() async {
    setState(() => _sending = true);
    try {
      final count = await ref
          .read(rentRepositoryProvider)
          .sendRentReminders(widget.propertyId);
      if (mounted) {
        showAppSnack(
          context,
          count == 0
              ? 'No new reminders (paid tenants skipped / already sent)'
              : 'Smart reminder sent to $count tenant(s)',
        );
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendCustom(List<_RecipientRow> rows) async {
    final userIds = _selectedUserIds(rows).toList();
    if (userIds.isEmpty) {
      showAppSnack(context, 'Select at least one unpaid tenant', error: true);
      return;
    }
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      showAppSnack(context, 'Title and message are required', error: true);
      return;
    }

    setState(() => _sending = true);
    try {
      // Personalize per tenant when placeholders are used.
      var sent = 0;
      final needsPersonalize = _body.text.contains('{');
      if (!needsPersonalize) {
        sent = await ref.read(rentRepositoryProvider).sendCustomRentNotices(
              propertyId: widget.propertyId,
              tenantUserIds: userIds,
              title: _title.text.trim(),
              body: _body.text.trim(),
              dueDate: _dueDate,
            );
      } else {
        for (final r in rows) {
          if (!userIds.contains(r.userId)) continue;
          final n = await ref.read(rentRepositoryProvider).sendCustomRentNotices(
                propertyId: widget.propertyId,
                tenantUserIds: [r.userId],
                title: _fillTemplate(_title.text.trim(), r),
                body: _fillTemplate(_body.text.trim(), r),
                dueDate: _dueDate,
              );
          sent += n;
        }
      }
      if (mounted) {
        showAppSnack(context, 'Sent $sent notice(s)');
        context.pop();
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tenancies = ref.watch(activeTenanciesProvider(widget.propertyId));
    final invoices = ref.watch(invoicesProvider(widget.propertyId));

    return PulseBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Compose reminder'),
          actions: [
            TextButton(
              onPressed: _sending ? null : _sendSmartDefaults,
              child: const Text('Smart send'),
            ),
          ],
        ),
        body: tenancies.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (tys) {
            final invList = invoices.asData?.value ?? [];
            final rows = _buildRecipients(tys, invList);
            final selectedCount = _selectedUserIds(rows).length;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
              children: [
                // Phone-like bubble preview
                GlowCard(
                  glowColor: AppColors.accent,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Message',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Draft offline, then send. Placeholders: {name} {unit} {amount} {balance} {due_date}',
                        style:
                            TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _title,
                        decoration:
                            const InputDecoration(labelText: 'Title'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _body,
                        minLines: 4,
                        maxLines: 8,
                        decoration:
                            const InputDecoration(labelText: 'Body'),
                      ),
                      const SizedBox(height: 12),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event),
                        title: const Text('Due date (late payments)'),
                        subtitle: Text(
                          _dueDate.toIso8601String().split('T').first,
                        ),
                        trailing: TextButton(
                          onPressed: _pickDueDate,
                          child: const Text('Change'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SectionHeader(
                  title: 'Recipients',
                  subtitle:
                      'Fully paid tenants for this month are skipped automatically',
                ),
                SegmentedButton<_RecipientMode>(
                  segments: const [
                    ButtonSegment(
                      value: _RecipientMode.all,
                      label: Text('All'),
                    ),
                    ButtonSegment(
                      value: _RecipientMode.allExcept,
                      label: Text('All except'),
                    ),
                    ButtonSegment(
                      value: _RecipientMode.selected,
                      label: Text('Selected'),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) =>
                      setState(() => _mode = s.first),
                ),
                const SizedBox(height: 12),
                if (rows.isEmpty)
                  Text(
                    'No active tenants with portal accounts yet.',
                    style: TextStyle(color: AppColors.muted),
                  )
                else
                  ...rows.map((r) {
                    final showCheck = _mode != _RecipientMode.all;
                    final checked = _pickedTenantIds.contains(r.tenantId);
                    return GlowCard(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      glowColor: r.fullyPaid
                          ? AppColors.muted
                          : AppColors.accentGreen,
                      child: Row(
                        children: [
                          if (showCheck)
                            Checkbox(
                              value: checked,
                              onChanged: r.fullyPaid
                                  ? null
                                  : (v) {
                                      setState(() {
                                        if (v == true) {
                                          _pickedTenantIds.add(r.tenantId);
                                        } else {
                                          _pickedTenantIds
                                              .remove(r.tenantId);
                                        }
                                      });
                                    },
                            ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${r.name} · ${r.unitCode}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700),
                                ),
                                Text(
                                  r.fullyPaid
                                      ? 'Paid — skipped'
                                      : 'Balance ${formatKes(r.balanceKes)} of ${formatKes(r.amountKes)}',
                                  style: TextStyle(
                                    color: r.fullyPaid
                                        ? AppColors.muted
                                        : AppColors.text,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: _sending ? null : () => _sendCustom(rows),
                  icon: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                  label: Text('Send to $selectedCount tenant(s)'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RecipientRow {
  const _RecipientRow({
    required this.tenantId,
    required this.userId,
    required this.name,
    required this.unitCode,
    required this.amountKes,
    required this.balanceKes,
    required this.fullyPaid,
  });

  final String tenantId;
  final String userId;
  final String name;
  final String unitCode;
  final double amountKes;
  final double balanceKes;
  final bool fullyPaid;
}
